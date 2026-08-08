import 'package:drift/drift.dart';
import 'package:medsync/core/db/app_database.dart';
import 'package:medsync/core/db/tables/conflict_log_table.dart';

part 'conflict_log_dao.g.dart';

@DriftAccessor(tables: [ConflictLog])
class ConflictLogDao extends DatabaseAccessor<AppDatabase>
    with _$ConflictLogDaoMixin {
  ConflictLogDao(super.db);

  /// Insert a new conflict-resolution log entry.
  Future<void> insertConflict(ConflictLogCompanion companion) =>
      into(conflictLog).insert(companion);

  /// Return all conflict log entries, newest first.
  Future<List<ConflictLogData>> getAllConflicts() =>
      (select(conflictLog)
            ..orderBy([(c) => OrderingTerm.desc(c.resolvedAt)]))
          .get();

  /// Stream all conflict entries — used by a future conflicts UI.
  Stream<List<ConflictLogData>> watchAllConflicts() =>
      (select(conflictLog)
            ..orderBy([(c) => OrderingTerm.desc(c.resolvedAt)]))
          .watch();
}
