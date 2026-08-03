import 'package:drift/drift.dart';
import 'package:medsync/core/db/app_database.dart';
import 'package:medsync/core/db/tables/vitals_table.dart';

part 'vitals_dao.g.dart';

@DriftAccessor(tables: [Vitals])
class VitalsDao extends DatabaseAccessor<AppDatabase> with _$VitalsDaoMixin {
  VitalsDao(super.db);

  // ---------------------------------------------------------------------------
  // Writes
  // ---------------------------------------------------------------------------

  /// Insert a new vitals reading.
  Future<void> insertVitals(VitalsCompanion companion) =>
      into(vitals).insert(companion);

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
}
