import 'package:drift/drift.dart';
import 'package:medsync/core/db/tables/patients_table.dart';
import 'package:medsync/core/db/tables/visits_table.dart';

/// Drift table definition for Documents.
///
/// Stores metadata about captured files (photos, PDFs).
/// Binary data is NEVER stored here — only the local file path.
/// OCR output is stored as nullable text columns.
/// An index on [patientId] is declared on [AppDatabase].
class Documents extends Table {
  /// Client-generated UUID — no autoincrement.
  TextColumn get id => text()();

  /// Foreign key referencing Patients.id.
  TextColumn get patientId => text().references(Patients, #id)();

  /// Optional FK to Visits.id — can be attached to a specific visit.
  TextColumn get visitId => text().nullable().references(Visits, #id)();

  /// Document type: "lab_report", "xray", "scan", "ultrasound",
  /// "prescription_photo".
  TextColumn get documentType => text()();

  /// Absolute path to the stored file on the device's local filesystem.
  /// Do NOT store binary data in the DB row — only the path.
  TextColumn get localFilePath => text()();

  /// Firebase Storage download URL — populated after the sync worker uploads
  /// the local file. Null until the document has been synced online.
  TextColumn get storageUrl => text().nullable()();

  /// Raw text extracted by on-device OCR (nullable — not set for PDFs or
  /// when OCR has not been run yet).
  TextColumn get ocrRawText => text().nullable()();

  /// JSON-encoded `Map<String, String>` of recognised lab field → value pairs
  /// (nullable — only set when the OCR extractor finds matching patterns).
  TextColumn get ocrExtractedFields => text().nullable()();

  /// When the image/PDF was actually captured or dated by the worker.
  DateTimeColumn get capturedAt => dateTime()();

  /// Timestamp when this record was created in the DB.
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}
