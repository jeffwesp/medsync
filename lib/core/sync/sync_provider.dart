import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:medsync/core/db/database_provider.dart';
import 'package:medsync/core/sync/sync_worker.dart';

// ---------------------------------------------------------------------------
// Sync state
// ---------------------------------------------------------------------------

class SyncState {
  const SyncState({
    this.isSyncing = false,
    this.lastSyncedAt,
    this.lastError,
    this.pendingCount = 0,
  });

  final bool isSyncing;
  final DateTime? lastSyncedAt;
  final String? lastError;
  final int pendingCount;

  SyncState copyWith({
    bool? isSyncing,
    DateTime? lastSyncedAt,
    String? lastError,
    int? pendingCount,
    bool clearError = false,
  }) {
    return SyncState(
      isSyncing: isSyncing ?? this.isSyncing,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      lastError: clearError ? null : (lastError ?? this.lastError),
      pendingCount: pendingCount ?? this.pendingCount,
    );
  }
}

// ---------------------------------------------------------------------------
// Sync notifier
// ---------------------------------------------------------------------------

class SyncNotifier extends Notifier<SyncState> {
  StreamSubscription? _connectivitySubscription;
  bool _wasOffline = false;

  @override
  SyncState build() {
    _connectivitySubscription = Connectivity()
        .onConnectivityChanged
        .listen(_handleConnectivityChange);

    ref.onDispose(() => _connectivitySubscription?.cancel());

    return const SyncState();
  }

  void _handleConnectivityChange(List<ConnectivityResult> results) {
    final isOnline = !results.contains(ConnectivityResult.none);
    if (!isOnline) {
      // Device went offline — remember so we can auto-sync on reconnect.
      _wasOffline = true;
    } else if (_wasOffline) {
      // Back online after being offline — drain the pending queue.
      _wasOffline = false;
      sync();
    }
  }

  /// Check if the device is currently online.
  Future<bool> _isOnline() async {
    final result = await Connectivity().checkConnectivity();
    return !result.contains(ConnectivityResult.none);
  }

  /// Trigger a sync pass. Returns true if sync ran, false if offline or
  /// already syncing.
  Future<bool> sync() async {
    if (state.isSyncing) return false;
    if (!await _isOnline()) return false;

    state = state.copyWith(isSyncing: true, clearError: true);
    try {
      final db = ref.read(databaseProvider);
      final worker = SyncWorker(db: db);
      await worker.run();
      state = state.copyWith(
        isSyncing: false, 
        lastSyncedAt: DateTime.now(),
        pendingCount: 0,
      );
      return true;
    } catch (e) {
      state = state.copyWith(
        isSyncing: false,
        lastError: e.toString(),
      );
      return false;
    }
  }

  void incrementPending() {
    state = state.copyWith(pendingCount: state.pendingCount + 1);
  }
}

// ---------------------------------------------------------------------------
// Providers
// ---------------------------------------------------------------------------

final syncProvider = NotifierProvider<SyncNotifier, SyncState>(
  SyncNotifier.new,
);

/// Emits [true] when the device has at least one non-none connectivity result.
final connectivityStreamProvider = StreamProvider<bool>((ref) {
  return Connectivity()
      .onConnectivityChanged
      .map((results) => !results.contains(ConnectivityResult.none));
});

/// Synchronous snapshot of the current online state.
final isOnlineProvider = Provider<bool>((ref) {
  return ref.watch(connectivityStreamProvider).maybeWhen(
        data: (online) => online,
        orElse: () => true, // assume online until first event arrives
      );
});

/// Global stream of pending sync count — used by the banner & dialog.
final pendingSyncCountProvider = StreamProvider<int>((ref) {
  final db = ref.watch(databaseProvider);
  return db.syncQueueDao.watchPendingCount();
});

/// How long ago the last sync happened as a human-readable string.
String syncAgoLabel(DateTime? lastSyncedAt) {
  if (lastSyncedAt == null) return 'Never synced';
  final diff = DateTime.now().difference(lastSyncedAt);
  if (diff.inSeconds < 60) return 'Just now';
  if (diff.inMinutes < 60) {
    final m = diff.inMinutes;
    return '$m minute${m == 1 ? '' : 's'} ago';
  }
  final h = diff.inHours;
  return '$h hour${h == 1 ? '' : 's'} ago';
}
