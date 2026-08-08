import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:medsync/core/db/app_database.dart';
import 'package:medsync/core/db/tables/sync_queue_table.dart';
import 'package:medsync/core/db/tables/vitals_table.dart';
import 'package:uuid/uuid.dart';

part 'vitals_dao.g.dart';

@DriftAccessor(tables: [Vitals, SyncQueue])
class VitalsDao extends DatabaseAccessor<AppDatabase> with _$VitalsDaoMixin {
  VitalsDao(super.db);

  // ---------------------------------------------------------------------------
  // Writes (wrapped in a transaction that also enqueues a sync entry)
  // ---------------------------------------------------------------------------

  /// Insert a new vitals reading.
  Future<void> insertVitals(VitalsCompanion companion) async {
    await db.transaction(() async {
      await into(vitals).insert(companion);
      await into(syncQueue).insert(
        SyncQueueCompanion.insert(
          id: const Uuid().v4(),
          targetTable: 'Vitals',
          recordId: companion.id.value,
          operation: 'create',
          payload: jsonEncode(_companionToMap(companion)),
          createdAt: DateTime.now(),
        ),
      );
    });
  }

  // ---------------------------------------------------------------------------
  // Reads
  // ---------------------------------------------------------------------------

  /// Return all vitals for a patient, sorted by recordedAt descending.
  Future<List<Vital>> getVitalsForPatient(String patientId) =>
      (select(vitals)
            ..where((v) => v.patientId.equals(patientId))
            ..orderBy([(v) => OrderingTerm.desc(v.recordedAt)]))
          .get();

  /// Stream of all vitals for a patient — updates live when new readings are
  /// recorded. Sorted descending so the newest appears at the top of a list.
  Stream<List<Vital>> watchVitalsForPatient(String patientId) =>
      (select(vitals)
            ..where((v) => v.patientId.equals(patientId))
            ..orderBy([(v) => OrderingTerm.desc(v.recordedAt)]))
          .watch();

  /// Return vitals for a patient filtered to only rows where a specific
  /// field is non-null — used by the chart view. [fieldName] is matched
  /// against a known set of vital column names. Rows are sorted ascending
  /// by [recordedAt] for correct chart rendering (oldest → newest).
  ///
  /// Supported fieldNames: 'bloodPressure', 'bloodSugar', 'weight'
  Future<List<Vital>> getVitalsForPatientByType(
    String patientId,
    String fieldName,
  ) {
    final query = select(vitals)
      ..where((v) => v.patientId.equals(patientId))
      ..orderBy([(v) => OrderingTerm.asc(v.recordedAt)]);

    switch (fieldName) {
      case 'bloodPressure':
        query.where(
          (v) =>
              v.bloodPressureSystolic.isNotNull() |
              v.bloodPressureDiastolic.isNotNull(),
        );
      case 'bloodSugar':
        query.where((v) => v.bloodSugar.isNotNull());
      case 'weight':
        query.where((v) => v.weightKg.isNotNull());
      default:
        break;
    }

    return query.get();
  }

  /// Stream variant of [getVitalsForPatientByType] — used by the chart provider
  /// so charts update automatically when a new vitals reading is recorded.
  Stream<List<Vital>> watchVitalsForPatientByType(
    String patientId,
    String fieldName,
  ) {
    final query = select(vitals)
      ..where((v) => v.patientId.equals(patientId))
      ..orderBy([(v) => OrderingTerm.asc(v.recordedAt)]);

    switch (fieldName) {
      case 'bloodPressure':
        query.where(
          (v) =>
              v.bloodPressureSystolic.isNotNull() |
              v.bloodPressureDiastolic.isNotNull(),
        );
      case 'bloodSugar':
        query.where((v) => v.bloodSugar.isNotNull());
      case 'weight':
        query.where((v) => v.weightKg.isNotNull());
      default:
        break;
    }

    return query.watch();
  }

  /// Stream of count of distinct patients whose **most-recent** vitals reading
  /// meets the high-risk threshold:
  ///   • systolic BP ≥ 180, OR
  ///   • diastolic BP ≥ 120, OR
  ///   • blood sugar ≥ 250.
  ///
  /// Uses a raw SQL correlated subquery so we only look at the latest row per
  /// patient (the composite index `idx_vitals_patient_recorded` covers this).
  Stream<int> watchHighRiskPatientCount() {
    // We watch the vitals table for any change and recompute the count.
    return customSelect(
      '''
      SELECT COUNT(DISTINCT patient_id) AS cnt
      FROM vitals v
      WHERE v.recorded_at = (
        SELECT MAX(v2.recorded_at)
        FROM vitals v2
        WHERE v2.patient_id = v.patient_id
      )
      AND (
        (v.blood_pressure_systolic  IS NOT NULL AND v.blood_pressure_systolic  >= 180) OR
        (v.blood_pressure_diastolic IS NOT NULL AND v.blood_pressure_diastolic >= 120) OR
        (v.blood_sugar              IS NOT NULL AND v.blood_sugar              >= 250)
      )
      ''',
      readsFrom: {vitals},
    ).watchSingle().map((row) => row.read<int>('cnt'));
  }

  /// Insert a vitals row directly without adding a sync-queue entry.
  /// Used only by seed / demo scripts that bulk-insert data.
  Future<void> insertVitalsRaw(VitalsCompanion companion) =>
      into(vitals).insert(companion, mode: InsertMode.insertOrIgnore);

  // ---------------------------------------------------------------------------
  // Internal helpers
  // ---------------------------------------------------------------------------

  Map<String, dynamic> _companionToMap(VitalsCompanion c) {
    return {
      'id': c.id.value,
      'patientId': c.patientId.value,
      'visitId': c.visitId.present ? c.visitId.value : null,
      'recordedAt':
          c.recordedAt.present ? c.recordedAt.value.toIso8601String() : null,
      'temperature': c.temperature.present ? c.temperature.value : null,
      'pulse': c.pulse.present ? c.pulse.value : null,
      'respirationRate':
          c.respirationRate.present ? c.respirationRate.value : null,
      'bloodPressureSystolic': c.bloodPressureSystolic.present
          ? c.bloodPressureSystolic.value
          : null,
      'bloodPressureDiastolic': c.bloodPressureDiastolic.present
          ? c.bloodPressureDiastolic.value
          : null,
      'oxygenSaturation':
          c.oxygenSaturation.present ? c.oxygenSaturation.value : null,
      'heightCm': c.heightCm.present ? c.heightCm.value : null,
      'weightKg': c.weightKg.present ? c.weightKg.value : null,
      'bmi': c.bmi.present ? c.bmi.value : null,
      'bloodSugar': c.bloodSugar.present ? c.bloodSugar.value : null,
      'createdAt':
          c.createdAt.present ? c.createdAt.value.toIso8601String() : null,
    };
  }
}
