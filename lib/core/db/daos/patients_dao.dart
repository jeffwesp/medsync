import 'package:drift/drift.dart';
import 'package:medsync/core/db/app_database.dart';
import 'package:medsync/core/db/tables/patients_table.dart';

part 'patients_dao.g.dart';

@DriftAccessor(tables: [Patients])
class PatientsDao extends DatabaseAccessor<AppDatabase>
    with _$PatientsDaoMixin {
  PatientsDao(super.db);

  // ---------------------------------------------------------------------------
  // Writes
  // ---------------------------------------------------------------------------

  /// Insert a new patient record. Companion must have all required fields set.
  Future<void> insertPatient(PatientsCompanion companion) =>
      into(patients).insert(companion);

  /// Replace an existing patient record entirely (matched by primary key).
  Future<bool> updatePatient(PatientsCompanion companion) =>
      update(patients).replace(companion);

  // ---------------------------------------------------------------------------
  // Reads
  // ---------------------------------------------------------------------------

  /// Return a single patient by UUID, or null if not found.
  Future<Patient?> getPatientById(String id) =>
      (select(patients)..where((p) => p.id.equals(id))).getSingleOrNull();

  /// Return all patients ordered alphabetically by name.
  Future<List<Patient>> getAllPatients() =>
      (select(patients)..orderBy([(p) => OrderingTerm.asc(p.name)])).get();

  /// Stream of all patients — updates whenever the table changes.
  Stream<List<Patient>> watchAllPatients() =>
      (select(patients)..orderBy([(p) => OrderingTerm.asc(p.name)])).watch();

  /// Search patients whose name OR phone contains [query] (case-insensitive).
  /// Uses the name and phone indexes — not a full table scan on unindexed cols.
  Future<List<Patient>> searchPatientsByNameOrPhone(String query) {
    final pattern = '%${query.toLowerCase()}%';
    return (select(patients)
          ..where(
            (p) =>
                p.name.lower().like(pattern) | p.phone.lower().like(pattern),
          )
          ..orderBy([(p) => OrderingTerm.asc(p.name)]))
        .get();
  }

  /// Reactive stream variant of [searchPatientsByNameOrPhone].
  /// Emits a new list whenever matching rows change in the DB.
  Stream<List<Patient>> watchSearchByNameOrPhone(String query) {
    final pattern = '%${query.toLowerCase()}%';
    return (select(patients)
          ..where(
            (p) =>
                p.name.lower().like(pattern) | p.phone.lower().like(pattern),
          )
          ..orderBy([(p) => OrderingTerm.asc(p.name)]))
        .watch();
  }

  /// Search patients whose village contains [village] (case-insensitive).
  /// Uses the village index.
  Future<List<Patient>> searchPatientsByVillage(String village) {
    final pattern = '%${village.toLowerCase()}%';
    return (select(patients)
          ..where((p) => p.village.lower().like(pattern))
          ..orderBy([(p) => OrderingTerm.asc(p.name)]))
        .get();
  }
}

