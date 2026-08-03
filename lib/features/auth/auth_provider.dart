import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:medsync/core/db/app_database.dart';
import 'package:medsync/core/db/database_provider.dart';

const _kUserIdKey = 'logged_in_user_id';
const _storage = FlutterSecureStorage();

// ---------------------------------------------------------------------------
// State
// ---------------------------------------------------------------------------

/// Holds authentication state.
/// [isInitialized] is false only during the brief async restore on cold start.
class AuthState {
  const AuthState({
    this.user,
    this.isLoading = false,
    this.error,
    this.isInitialized = false,
  });

  final User? user;
  final bool isLoading;
  final String? error;

  /// True once the initial session-restore check has finished.
  final bool isInitialized;

  bool get isAuthenticated => user != null;

  AuthState copyWith({
    User? user,
    bool? isLoading,
    String? error,
    bool? isInitialized,
    bool clearUser = false,
    bool clearError = false,
  }) {
    return AuthState(
      user: clearUser ? null : (user ?? this.user),
      isLoading: isLoading ?? this.isLoading,
      error: clearError ? null : (error ?? this.error),
      isInitialized: isInitialized ?? this.isInitialized,
    );
  }
}

// ---------------------------------------------------------------------------
// Notifier  (Riverpod v3: extends Notifier)
// ---------------------------------------------------------------------------

class AuthNotifier extends Notifier<AuthState> {
  @override
  AuthState build() {
    // Kick off session restore asynchronously — does NOT block the UI.
    Future.microtask(_restoreSession);
    return const AuthState(isInitialized: false);
  }

  AppDatabase get _db => ref.read(databaseProvider);

  // ── Session restore ────────────────────────────────────────────────────────

  /// On cold start, check secure storage for a persisted user ID.
  /// If found and the user record still exists in the DB, restore the session.
  Future<void> _restoreSession() async {
    try {
      final userId = await _storage.read(key: _kUserIdKey);
      if (userId != null) {
        final user = await _db.usersDao.getUserById(userId);
        if (user != null) {
          state = AuthState(user: user, isInitialized: true);
          return;
        }
        // Stale ID in storage — clear it.
        await _storage.delete(key: _kUserIdKey);
      }
    } catch (_) {
      // If secure storage is unavailable (e.g. first run on some devices),
      // just proceed as unauthenticated.
    }
    state = const AuthState(isInitialized: true);
  }

  // ── Login / logout ─────────────────────────────────────────────────────────

  /// Attempt login. Hashes [password] locally and compares against stored hash.
  /// Persists the user ID to secure storage on success.
  Future<bool> login(String username, String password) async {
    state = state.copyWith(isLoading: true, clearError: true);

    try {
      final user = await _db.usersDao.getUserByUsername(username.trim());

      if (user == null) {
        state = state.copyWith(
          isLoading: false,
          error: 'Invalid username or password.',
          isInitialized: true,
        );
        return false;
      }

      final hash = AppDatabase.hashPassword(password);
      if (hash != user.passwordHash) {
        state = state.copyWith(
          isLoading: false,
          error: 'Invalid username or password.',
          isInitialized: true,
        );
        return false;
      }

      // Persist session across app restarts.
      await _storage.write(key: _kUserIdKey, value: user.id);

      state = AuthState(user: user, isInitialized: true);
      return true;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: 'An unexpected error occurred.',
        isInitialized: true,
      );
      return false;
    }
  }

  /// Log out the current user and clear the persisted session.
  Future<void> logout() async {
    await _storage.delete(key: _kUserIdKey);
    state = const AuthState(isInitialized: true);
  }
}

// ---------------------------------------------------------------------------
// Providers
// ---------------------------------------------------------------------------

final authProvider = NotifierProvider<AuthNotifier, AuthState>(AuthNotifier.new);

/// Convenience provider: the logged-in [User].
/// Only read this when you know [AuthState.isAuthenticated] is true.
final currentUserProvider = Provider<User>((ref) {
  final authState = ref.watch(authProvider);
  if (authState.user == null) throw StateError('No user logged in');
  return authState.user!;
});

// ---------------------------------------------------------------------------
// ChangeNotifier wrapper so GoRouter refreshes on auth changes
// ---------------------------------------------------------------------------

class AuthChangeNotifier extends ChangeNotifier {
  AuthChangeNotifier(Ref ref) {
    ref.listen(authProvider, (prev, next) => notifyListeners());
  }
}

final authChangeNotifierProvider = Provider<AuthChangeNotifier>((ref) {
  return AuthChangeNotifier(ref);
});
