import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:medsync/core/db/app_database.dart';
import 'package:medsync/core/db/tables/sync_queue_table.dart';
import 'package:medsync/core/db/tables/visits_table.dart';
import 'package:uuid/uuid.dart';

part 'visits_dao.g.dart';

@DriftAccessor(tables: [Visits, SyncQueue])
class VisitsDao extends DatabaseAccessor<AppDatabase> with _$VisitsDaoMixin {
  VisitsDao(super.db);

  // ---------------------------------------------------------------------------
  // Writes (each wrapped in a transaction that also enqueues a sync entry)
  // ---------------------------------------------------------------------------

  /// Insert a new visit record.
  Future<void> insertVisit(VisitsCompanion companion) async {
    await db.transaction(() async {
      await into(visits).insert(companion);
      await into(syncQueue).insert(
        SyncQueueCompanion.insert(
          id: const Uuid().v4(),
          targetTable: 'Visits',
          recordId: companion.id.value,
          operation: 'create',
          payload: jsonEncode(_companionToMap(companion)),
          createdAt: DateTime.now(),
        ),
      );
    });
  }

  /// Replace an existing visit record (matched by primary key).
  Future<bool> updateVisit(VisitsCompanion companion) async {
    late bool result;
    await db.transaction(() async {
      result = await update(visits).replace(companion);
      await into(syncQueue).insert(
        SyncQueueCompanion.insert(
          id: const Uuid().v4(),
          targetTable: 'Visits',
          recordId: companion.id.value,
          operation: 'update',
          payload: jsonEncode(_companionToMap(companion)),
          createdAt: DateTime.now(),
        ),
      );
    });
    return result;
  }

  /// Delete a visit by its UUID.
  Future<int> deleteVisit(String id) async {
    late int result;
    await db.transaction(() async {
      result = await (delete(visits)..where((v) => v.id.equals(id))).go();
      await into(syncQueue).insert(
        SyncQueueCompanion.insert(
          id: const Uuid().v4(),
          targetTable: 'Visits',
          recordId: id,
          operation: 'delete',
          payload: jsonEncode({'id': id}),
          createdAt: DateTime.now(),
        ),
      );
    });
    return result;
  }

  // ---------------------------------------------------------------------------
  // Reads
  // ---------------------------------------------------------------------------

  /// Return all visits for a patient, sorted by visitDate descending.
  Future<List<Visit>> getVisitsForPatient(String patientId) =>
      (select(visits)
            ..where((v) => v.patientId.equals(patientId))
            ..orderBy([(v) => OrderingTerm.desc(v.visitDate)]))
          .get();

  /// Stream of all visits for a patient — updates live when visits are added.
  Stream<List<Visit>> watchVisitsForPatient(String patientId) =>
      (select(visits)
            ..where((v) => v.patientId.equals(patientId))
            ..orderBy([(v) => OrderingTerm.desc(v.visitDate)]))
          .watch();

  /// Return a single visit by UUID, or null if not found.
  Future<Visit?> getVisitById(String id) =>
      (select(visits)..where((v) => v.id.equals(id))).getSingleOrNull();

  /// Stream count of visits whose visitDate falls within today (local time).
  Stream<int> watchTodayVisitsCount() {
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final tomorrowStart = todayStart.add(const Duration(days: 1));
    return (select(visits)
          ..where(
            (v) =>
                v.visitDate.isBiggerOrEqualValue(todayStart) &
                v.visitDate.isSmallerThanValue(tomorrowStart),
          ))
        .watch()
        .map((list) => list.length);
  }

  /// Insert a visit row directly without adding a sync-queue entry.
  /// Used only by seed / demo scripts that bulk-insert data.
  Future<void> insertVisitRaw(VisitsCompanion companion) =>
      into(visits).insert(companion, mode: InsertMode.insertOrIgnore);

  // ---------------------------------------------------------------------------
  // Internal helpers
  // ---------------------------------------------------------------------------

  Map<String, dynamic> _companionToMap(VisitsCompanion c) {
    return {
      'id': c.id.value,
      'patientId': c.patientId.value,
      'visitDate':
          c.visitDate.present ? c.visitDate.value.toIso8601String() : null,
      'reason': c.reason.present ? c.reason.value : null,
      'attendedBy': c.attendedBy.present ? c.attendedBy.value : null,
      'symptoms': c.symptoms.present ? c.symptoms.value : null,
      'diagnosis': c.diagnosis.present ? c.diagnosis.value : null,
      'prescriptionNotes':
          c.prescriptionNotes.present ? c.prescriptionNotes.value : null,
      'notes': c.notes.present ? c.notes.value : null,
      'followUpDate': c.followUpDate.present
          ? c.followUpDate.value?.toIso8601String()
          : null,
      'createdAt':
          c.createdAt.present ? c.createdAt.value.toIso8601String() : null,
      'updatedAt':
          c.updatedAt.present ? c.updatedAt.value.toIso8601String() : null,
    };
  }
}
