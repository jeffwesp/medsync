import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:medsync/core/db/app_database.dart';
import 'package:medsync/core/db/tables/patients_table.dart';
import 'package:medsync/core/db/tables/sync_queue_table.dart';
import 'package:uuid/uuid.dart';

part 'patients_dao.g.dart';

@DriftAccessor(tables: [Patients, SyncQueue])
class PatientsDao extends DatabaseAccessor<AppDatabase>
    with _$PatientsDaoMixin {
  PatientsDao(super.db);

  // ---------------------------------------------------------------------------
  // Writes (each wrapped in a transaction that also enqueues a sync entry)
  // ---------------------------------------------------------------------------

  /// Insert a new patient record. The DB write and sync-queue entry succeed
  /// or fail together inside a single SQLite transaction.
  Future<void> insertPatient(PatientsCompanion companion) async {
    await db.transaction(() async {
      await into(patients).insert(companion);
      await into(syncQueue).insert(
        SyncQueueCompanion.insert(
          id: const Uuid().v4(),
          targetTable: 'Patients',
          recordId: companion.id.value,
          operation: 'create',
          payload: jsonEncode(_companionToMap(companion)),
          createdAt: DateTime.now(),
        ),
      );
    });
  }

  /// Replace an existing patient record. The DB write and sync-queue entry
  /// succeed or fail together.
  Future<bool> updatePatient(PatientsCompanion companion) async {
    late bool result;
    await db.transaction(() async {
      result = await update(patients).replace(companion);
      await into(syncQueue).insert(
        SyncQueueCompanion.insert(
          id: const Uuid().v4(),
          targetTable: 'Patients',
          recordId: companion.id.value,
          operation: 'update',
          payload: jsonEncode(_companionToMap(companion)),
          createdAt: DateTime.now(),
        ),
      );
    });
    return result;
  }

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

  // ---------------------------------------------------------------------------
  // Internal helpers
  // ---------------------------------------------------------------------------

  /// Converts a PatientsCompanion to a plain Map for JSON serialisation.
  Map<String, dynamic> _companionToMap(PatientsCompanion c) {
    return {
      'id': c.id.value,
      'name': c.name.value,
      'age': c.age.present ? c.age.value : null,
      'gender': c.gender.present ? c.gender.value : null,
      'dateOfBirth': c.dateOfBirth.present
          ? c.dateOfBirth.value?.toIso8601String()
          : null,
      'phone': c.phone.present ? c.phone.value : null,
      'aadhaar': c.aadhaar.present ? c.aadhaar.value : null,
      'address': c.address.present ? c.address.value : null,
      'village': c.village.present ? c.village.value : null,
      'bloodGroup': c.bloodGroup.present ? c.bloodGroup.value : null,
      'allergies': c.allergies.present ? c.allergies.value : null,
      'existingConditions':
          c.existingConditions.present ? c.existingConditions.value : null,
      'emergencyContactName': c.emergencyContactName.present
          ? c.emergencyContactName.value
          : null,
      'emergencyContactPhone': c.emergencyContactPhone.present
          ? c.emergencyContactPhone.value
          : null,
      'pregnancyStatus':
          c.pregnancyStatus.present ? c.pregnancyStatus.value : null,
      'hasDisability':
          c.hasDisability.present ? c.hasDisability.value : null,
      'insuranceInfo':
          c.insuranceInfo.present ? c.insuranceInfo.value : null,
      'createdAt': c.createdAt.present
          ? c.createdAt.value.toIso8601String()
          : null,
      'updatedAt': c.updatedAt.present
          ? c.updatedAt.value.toIso8601String()
          : null,
    };
  }
}
