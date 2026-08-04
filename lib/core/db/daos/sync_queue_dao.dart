import 'package:drift/drift.dart';
import 'package:medsync/core/db/app_database.dart';
import 'package:medsync/core/db/tables/sync_queue_table.dart';

part 'sync_queue_dao.g.dart';

@DriftAccessor(tables: [SyncQueue])
class SyncQueueDao extends DatabaseAccessor<AppDatabase>
    with _$SyncQueueDaoMixin {
  SyncQueueDao(super.db);

  // ---------------------------------------------------------------------------
  // Writes
  // ---------------------------------------------------------------------------

  /// Add a new entry to the sync queue.
  Future<void> enqueueSync(SyncQueueCompanion companion) =>
      into(syncQueue).insert(companion);

  /// Mark a queue entry as successfully synced.
  Future<int> markSyncEntrySynced(String id) =>
      (update(syncQueue)..where((e) => e.id.equals(id))).write(
        SyncQueueCompanion(
          status: const Value('synced'),
          lastAttemptAt: Value(DateTime.now()),
        ),
      );

  /// Mark a queue entry as failed and increment its retry counter.
  Future<int> markSyncEntryFailed(String id) async {
    final entry = await (select(syncQueue)..where((e) => e.id.equals(id)))
        .getSingleOrNull();
    if (entry == null) return 0;
    return (update(syncQueue)..where((e) => e.id.equals(id))).write(
      SyncQueueCompanion(
        status: const Value('failed'),
        lastAttemptAt: Value(DateTime.now()),
        retryCount: Value(entry.retryCount + 1),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Reads
  // ---------------------------------------------------------------------------

  /// Return all entries with status "pending", oldest first.
  Future<List<SyncQueueData>> getPendingSyncEntries() =>
      (select(syncQueue)
            ..where((e) => e.status.equals('pending'))
            ..orderBy([(e) => OrderingTerm.asc(e.createdAt)]))
          .get();

  /// Reactive stream of all pending entries — used by the home screen badge.
  Stream<List<SyncQueueData>> watchPendingSyncEntries() =>
      (select(syncQueue)
            ..where((e) => e.status.equals('pending'))
            ..orderBy([(e) => OrderingTerm.asc(e.createdAt)]))
          .watch();

  /// Stream of the count of pending entries — lightweight badge feed.
  Stream<int> watchPendingCount() =>
      watchPendingSyncEntries().map((list) => list.length);

  /// Return all pending entry IDs for a specific record — used to show
  /// the pending-sync icon next to individual rows in lists.
  Future<bool> hasEntryForRecord(String recordId) async {
    final result = await (select(syncQueue)
          ..where(
            (e) => e.recordId.equals(recordId) & e.status.equals('pending'),
          )
          ..limit(1))
        .getSingleOrNull();
    return result != null;
  }
}
