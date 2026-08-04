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
