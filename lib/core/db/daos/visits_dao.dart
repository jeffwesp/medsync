import 'package:drift/drift.dart';
import 'package:medsync/core/db/app_database.dart';
import 'package:medsync/core/db/tables/visits_table.dart';

part 'visits_dao.g.dart';

@DriftAccessor(tables: [Visits])
class VisitsDao extends DatabaseAccessor<AppDatabase> with _$VisitsDaoMixin {
  VisitsDao(super.db);

  // ---------------------------------------------------------------------------
  // Writes
  // ---------------------------------------------------------------------------

  /// Insert a new visit record.
  Future<void> insertVisit(VisitsCompanion companion) =>
      into(visits).insert(companion);

  /// Replace an existing visit record (matched by primary key).
  Future<bool> updateVisit(VisitsCompanion companion) =>
      update(visits).replace(companion);

  /// Delete a visit by its UUID.
  Future<int> deleteVisit(String id) =>
      (delete(visits)..where((v) => v.id.equals(id))).go();

  // ---------------------------------------------------------------------------
  // Reads
  // ---------------------------------------------------------------------------

  /// Return all visits for a patient, sorted by visitDate descending.
  Future<List<Visit>> getVisitsForPatient(String patientId) =>
      (select(visits)
            ..where((v) => v.patientId.equals(patientId))
            ..orderBy([(v) => OrderingTerm.desc(v.visitDate)]))
          .get();

  /// Return a single visit by UUID, or null if not found.
  Future<Visit?> getVisitById(String id) =>
      (select(visits)..where((v) => v.id.equals(id))).getSingleOrNull();
}
