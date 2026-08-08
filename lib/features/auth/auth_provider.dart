import 'package:firebase_auth/firebase_auth.dart' as fb_auth;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:medsync/core/db/app_database.dart';
import 'package:medsync/core/db/database_provider.dart';
import 'package:medsync/core/db/tables/users_table.dart';
import 'package:medsync/core/sync/sync_worker.dart';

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
// Notifier
// ---------------------------------------------------------------------------

class AuthNotifier extends Notifier<AuthState> {
  @override
  AuthState build() {
    Future.microtask(_restoreSession);
    return const AuthState(isInitialized: false);
  }

  AppDatabase get _db => ref.read(databaseProvider);
  fb_auth.FirebaseAuth get _firebaseAuth => fb_auth.FirebaseAuth.instance;

  // ── Session restore ────────────────────────────────────────────────────────

  /// On cold start, check if Firebase has a cached current user (persists
  /// between app launches without a network call).  If found, upsert the
  /// local Users row and restore the session.
  Future<void> _restoreSession() async {
    try {
      final fbUser = _firebaseAuth.currentUser;
      if (fbUser != null) {
        final localUser = await _upsertLocalUser(fbUser);
        state = AuthState(user: localUser, isInitialized: true);
        // Restore any remote data that may be missing from local DB.
        _triggerRestore();
        return;
      }
    } catch (e) {
      debugPrint('[Auth] session restore error: $e');
    }
    state = const AuthState(isInitialized: true);
  }

  /// Runs [SyncWorker.restoreFromFirestore] in the background.
  /// The local SQLite stream providers will automatically reflect the
  /// newly-inserted rows — no manual refresh needed.
  void _triggerRestore() {
    final db = _db;
    final worker = SyncWorker(db: db);
    worker.restoreFromFirestore().then((count) {
      debugPrint('[Auth] Restored $count patient(s) from Firestore.');
    }).catchError((e) {
      debugPrint('[Auth] restoreFromFirestore error: $e');
    });
  }

  // ── Login ──────────────────────────────────────────────────────────────────

  /// Sign in with Firebase email + password.
  ///
  /// Offline behaviour: if there is no network, FirebaseAuth throws a network
  /// exception but [FirebaseAuth.currentUser] is still non-null if the user
  /// has previously signed in.  In that case we silently fall back to the
  /// cached session rather than showing an error.
  Future<bool> login(String email, String password) async {
    state = state.copyWith(isLoading: true, clearError: true);

    try {
      // ── Online path ──────────────────────────────────────────────────────
      final credential = await _firebaseAuth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );

      final fbUser = credential.user;
      if (fbUser == null) {
        state = state.copyWith(
          isLoading: false,
          error: 'Sign-in failed. Please try again.',
          isInitialized: true,
        );
        return false;
      }

      final localUser = await _upsertLocalUser(fbUser);
      state = AuthState(user: localUser, isInitialized: true);
      // Pull any cloud data not yet on this device (e.g. after fresh install).
      _triggerRestore();
      return true;
    } on fb_auth.FirebaseAuthException catch (e) {
      // ── Offline / network error fallback ─────────────────────────────────
      if (_isNetworkError(e.code)) {
        final cached = _firebaseAuth.currentUser;
        if (cached != null) {
          // Try to load the locally cached user row.
          final localUser = await _db.usersDao.getUserById(cached.uid);
          if (localUser != null) {
            state = AuthState(user: localUser, isInitialized: true);
            return true;
          }
        }
      }

      state = state.copyWith(
        isLoading: false,
        error: _friendlyError(e.code),
        isInitialized: true,
      );
      return false;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: 'An unexpected error occurred.',
        isInitialized: true,
      );
      return false;
    }
  }

  /// Log out the current user from Firebase and clear local state.
  Future<void> logout() async {
    await _firebaseAuth.signOut();
    state = const AuthState(isInitialized: true);
  }

  // ── Helpers ────────────────────────────────────────────────────────────────

  /// Upsert a local [Users] row from a Firebase user, preserving the role if
  /// we already know it.  Falls back to [UserRole.ashaWorker] for new users.
  Future<User> _upsertLocalUser(fb_auth.User fbUser) async {
    // Try to read the existing local row first (preserves the role field).
    final existing = await _db.usersDao.getUserById(fbUser.uid);
    final role = existing?.role ?? UserRole.ashaWorker.value;

    final companion = UsersCompanion.insert(
      id: fbUser.uid,
      name: fbUser.displayName ?? fbUser.email ?? 'User',
      role: role,
      username: fbUser.email ?? '',
      passwordHash: '',
      createdAt: existing?.createdAt ?? DateTime.now(),
    );

    await _db.usersDao.upsertUser(companion);

    // Return the freshly-upserted row.
    return (await _db.usersDao.getUserById(fbUser.uid))!;
  }

  bool _isNetworkError(String code) =>
      code == 'network-request-failed' ||
      code == 'too-many-requests' ||
      code == 'internal-error';

  String _friendlyError(String code) => switch (code) {
        'user-not-found' ||
        'wrong-password' ||
        'invalid-credential' =>
          'Invalid email or password.',
        'user-disabled' => 'This account has been disabled.',
        'invalid-email' => 'Please enter a valid email address.',
        'network-request-failed' =>
          'No internet connection. Please try again.',
        _ => 'Sign-in failed ($code). Please try again.',
      };
}

// ---------------------------------------------------------------------------
// Providers
// ---------------------------------------------------------------------------

final authProvider =
    NotifierProvider<AuthNotifier, AuthState>(AuthNotifier.new);

/// Convenience provider: the logged-in [User].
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
