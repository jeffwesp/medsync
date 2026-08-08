import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:medsync/core/db/app_database.dart';
import 'package:medsync/core/db/tables/patients_table.dart';
import 'package:medsync/core/db/tables/sync_queue_table.dart';
import 'package:medsync/core/db/tables/vitals_table.dart';
import 'package:uuid/uuid.dart';

part 'patients_dao.g.dart';

@DriftAccessor(tables: [Patients, SyncQueue, Vitals])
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

  /// Delete a patient by UUID. The DB delete and sync-queue entry succeed or
  /// fail together inside a single SQLite transaction.
  Future<void> deletePatient(String patientId) async {
    await db.transaction(() async {
      await (delete(patients)..where((p) => p.id.equals(patientId))).go();
      await into(syncQueue).insert(
        SyncQueueCompanion.insert(
          id: const Uuid().v4(),
          targetTable: 'Patients',
          recordId: patientId,
          operation: 'delete',
          payload: '{"id":"$patientId"}',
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

  /// Insert a patient row directly without adding a sync-queue entry.
  /// Used only by seed / demo scripts that bulk-insert data.
  Future<void> insertPatientRaw(PatientsCompanion companion) =>
      into(patients).insert(companion, mode: InsertMode.insertOrIgnore);

  // ---------------------------------------------------------------------------
  // Reads — basic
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
  Future<List<Patient>> searchPatientsByVillage(String village) {
    final pattern = '%${village.toLowerCase()}%';
    return (select(patients)
          ..where((p) => p.village.lower().like(pattern))
          ..orderBy([(p) => OrderingTerm.asc(p.name)]))
        .get();
  }

  // ---------------------------------------------------------------------------
  // Reads — smart search (NLP-lite patterns from Prompt 9)
  // ---------------------------------------------------------------------------

  /// Filter patients whose existingConditions contains [condition]
  /// (case-insensitive LIKE match).
  Future<List<Patient>> searchByCondition(String condition) {
    final pattern = '%${condition.toLowerCase()}%';
    return (select(patients)
          ..where((p) => p.existingConditions.lower().like(pattern))
          ..orderBy([(p) => OrderingTerm.asc(p.name)]))
        .get();
  }

  /// Filter patients whose existingConditions contains "diabetes" AND whose
  /// most-recent Vitals row has bloodPressureSystolic > [threshold].
  ///
  /// Because Drift doesn't natively support a correlated subquery for "most
  /// recent per patient", we implement this in two Dart steps:
  ///   1. Fetch diabetic patients.
  ///   2. For each, check their most-recent BP reading against the threshold.
  Future<List<Patient>> searchDiabeticWithBpAbove(int threshold) async {
    // Step 1 – diabetic patients
    final diabeticPatients = await searchByCondition('diabetes');

    // Step 2 – filter by most-recent BP reading
    final result = <Patient>[];
    for (final p in diabeticPatients) {
      final latestBpVitals = await (select(vitals)
            ..where(
              (v) =>
                  v.patientId.equals(p.id) &
                  v.bloodPressureSystolic.isNotNull(),
            )
            ..orderBy([(v) => OrderingTerm.desc(v.recordedAt)])
            ..limit(1))
          .getSingleOrNull();

      if (latestBpVitals != null &&
          (latestBpVitals.bloodPressureSystolic ?? 0) > threshold) {
        result.add(p);
      }
    }
    return result;
  }

  /// Filter hypertensive patients: existingConditions contains "hypertension"
  /// OR most-recent BP systolic >= 140.
  Future<List<Patient>> searchHypertensive() async {
    // Patients with hypertension in their conditions.
    final conditionMatch = await searchByCondition('hypertension');
    final conditionIds = conditionMatch.map((p) => p.id).toSet();

    // All patients.
    final allPatients = await getAllPatients();

    final result = <Patient>[];
    for (final p in allPatients) {
      if (conditionIds.contains(p.id)) {
        result.add(p);
        continue;
      }

      // Check most-recent BP reading.
      final latestBp = await (select(vitals)
            ..where(
              (v) =>
                  v.patientId.equals(p.id) &
                  v.bloodPressureSystolic.isNotNull(),
            )
            ..orderBy([(v) => OrderingTerm.desc(v.recordedAt)])
            ..limit(1))
          .getSingleOrNull();

      if (latestBp != null && (latestBp.bloodPressureSystolic ?? 0) >= 140) {
        result.add(p);
      }
    }

    // Sort alphabetically.
    result.sort((a, b) => a.name.compareTo(b.name));
    return result;
  }

  // ---------------------------------------------------------------------------
  // Internal helpers
  // ---------------------------------------------------------------------------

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
