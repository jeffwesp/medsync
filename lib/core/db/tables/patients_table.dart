import 'package:drift/drift.dart';

/// Drift table definition for Patients.
/// Primary key is a client-generated UUID stored as TEXT.
/// Indexes on [name], [phone], and [village] are declared on [AppDatabase].
class Patients extends Table {
  /// Client-generated UUID — no autoincrement.
  TextColumn get id => text()();

  /// Full name of the patient (required).
  TextColumn get name => text()();

  /// Age in years (nullable).
  IntColumn get age => integer().nullable()();

  /// Gender string e.g. "male", "female", "other" (nullable).
  TextColumn get gender => text().nullable()();

  /// Date of birth stored as a DATE (nullable).
  DateTimeColumn get dateOfBirth => dateTime().nullable()();

  /// Primary phone number (nullable, 10 digits).
  TextColumn get phone => text().nullable()();

  /// Aadhaar number (nullable).
  TextColumn get aadhaar => text().nullable()();

  /// Full address (nullable).
  TextColumn get address => text().nullable()();

  /// Village name (nullable, indexed for search).
  TextColumn get village => text().nullable()();

  /// Blood group e.g. "A+", "O-" (nullable).
  TextColumn get bloodGroup => text().nullable()();

  /// Known allergies (free text, nullable).
  TextColumn get allergies => text().nullable()();

  /// Pre-existing medical conditions (free text, nullable).
  TextColumn get existingConditions => text().nullable()();

  /// Emergency contact full name (nullable).
  TextColumn get emergencyContactName => text().nullable()();

  /// Emergency contact phone number (nullable).
  TextColumn get emergencyContactPhone => text().nullable()();

  /// Pregnancy status e.g. "not_pregnant", "pregnant", "postpartum" (nullable).
  TextColumn get pregnancyStatus => text().nullable()();

  /// Whether the patient has a disability (defaults to false).
  BoolColumn get hasDisability => boolean().withDefault(const Constant(false))();

  /// Insurance information (free text, nullable).
  TextColumn get insuranceInfo => text().nullable()();

  /// Local file path to patient photo (nullable, populated later).
  TextColumn get photoPath => text().nullable()();

  /// QR code data string (nullable, populated later).
  TextColumn get qrCode => text().nullable()();

  /// Timestamp when record was created.
  DateTimeColumn get createdAt => dateTime()();

  /// Timestamp when record was last updated.
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}
