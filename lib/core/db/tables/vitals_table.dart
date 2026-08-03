import 'package:drift/drift.dart';
import 'package:medsync/core/db/tables/patients_table.dart';
import 'package:medsync/core/db/tables/visits_table.dart';

/// Drift table definition for Vitals readings.
/// Primary key is a client-generated UUID stored as TEXT.
/// A composite index on [patientId] + [recordedAt] is declared on [AppDatabase].
class Vitals extends Table {
  /// Client-generated UUID — no autoincrement.
  TextColumn get id => text()();

  /// Foreign key referencing Patients.id.
  TextColumn get patientId =>
      text().references(Patients, #id)();

  /// Optional FK to Visits.id — a reading can be tied to a specific visit.
  TextColumn get visitId =>
      text().nullable().references(Visits, #id)();

  /// When the reading was taken (required).
  DateTimeColumn get recordedAt => dateTime()();

  /// Body temperature in °C (nullable).
  RealColumn get temperature => real().nullable()();

  /// Pulse / heart rate in bpm (nullable).
  IntColumn get pulse => integer().nullable()();

  /// Respiration rate in breaths/min (nullable).
  IntColumn get respirationRate => integer().nullable()();

  /// Systolic blood pressure in mmHg (nullable).
  IntColumn get bloodPressureSystolic => integer().nullable()();

  /// Diastolic blood pressure in mmHg (nullable).
  IntColumn get bloodPressureDiastolic => integer().nullable()();

  /// Oxygen saturation SpO2 in % (nullable).
  IntColumn get oxygenSaturation => integer().nullable()();

  /// Height in centimetres (nullable).
  RealColumn get heightCm => real().nullable()();

  /// Weight in kilograms (nullable).
  RealColumn get weightKg => real().nullable()();

  /// BMI — computed from height/weight and stored at insertion time (nullable).
  RealColumn get bmi => real().nullable()();

  /// Blood sugar in mg/dL (nullable).
  RealColumn get bloodSugar => real().nullable()();

  /// Timestamp when this record was created.
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}
