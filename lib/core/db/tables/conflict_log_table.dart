import 'package:drift/drift.dart';

/// Drift table for tracking sync conflict resolutions.
///
/// Every time the sync worker encounters a conflict between a local
/// "update" payload and an existing Firestore document, a row is
/// written here so there is always a traceable audit trail.
///
/// Resolution is always either "remote_wins" (Firestore timestamp was
/// newer so the local write was skipped) or "local_wins" (local
/// timestamp was newer or equal so the Firestore document was
/// overwritten).
class ConflictLog extends Table {
  /// Client-generated UUID.
  TextColumn get id => text()();

  /// Name of the collection / local table: "Patients", "Visits", "Vitals", "Documents".
  /// Named 'targetTable' to avoid collision with Drift's reserved getter.
  /// The underlying SQLite column is 'table_name'.
  TextColumn get targetTable => text().named('table_name')();

  /// UUID of the record that caused the conflict.
  TextColumn get recordId => text()();

  /// The updatedAt value from the local sync-queue payload (ISO-8601).
  TextColumn get localUpdatedAt => text()();

  /// The updatedAt Timestamp read back from Firestore (ISO-8601).
  TextColumn get remoteUpdatedAt => text()();

  /// When the conflict was detected and a resolution was logged.
  DateTimeColumn get resolvedAt => dateTime()();

  /// Always "remote_wins" or "local_wins".
  TextColumn get resolution => text()();

  @override
  Set<Column> get primaryKey => {id};
}
