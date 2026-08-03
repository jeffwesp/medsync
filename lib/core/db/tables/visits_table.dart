import 'package:drift/drift.dart';
import 'package:medsync/core/db/tables/patients_table.dart';
import 'package:medsync/core/db/tables/users_table.dart';

/// Drift table definition for Visits.
/// Primary key is a client-generated UUID stored as TEXT.
/// A composite index on [patientId] + [visitDate] is declared on [AppDatabase].
class Visits extends Table {
  /// Client-generated UUID — no autoincrement.
  TextColumn get id => text()();

  /// Foreign key referencing Patients.id.
  TextColumn get patientId =>
      text().references(Patients, #id)();

  /// Date/time of the visit (required).
  DateTimeColumn get visitDate => dateTime()();

  /// Reason for the visit (nullable — quick entry allowed).
  TextColumn get reason => text().nullable()();

  /// ID of the user (clinician) who attended (nullable, references Users.id).
  TextColumn get attendedBy =>
      text().nullable().references(Users, #id)();

  /// Observed symptoms (free text, nullable).
  TextColumn get symptoms => text().nullable()();

  /// Diagnosis notes (free text, nullable).
  TextColumn get diagnosis => text().nullable()();

  /// Prescription or medication notes (free text, nullable).
  TextColumn get prescriptionNotes => text().nullable()();

  /// General clinical notes (free text, nullable).
  TextColumn get notes => text().nullable()();

  /// Recommended follow-up date (nullable).
  DateTimeColumn get followUpDate => dateTime().nullable()();

  /// Timestamp when this record was created.
  DateTimeColumn get createdAt => dateTime()();

  /// Timestamp when this record was last updated.
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}
