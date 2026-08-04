import 'package:drift/drift.dart';

/// Drift table definition for the offline SyncQueue.
///
/// Every CRUD operation on Patients, Visits, Vitals, and Documents
/// writes a corresponding entry here so Day 4 can drain the queue
/// to Firebase once connectivity is available.
class SyncQueue extends Table {
  /// Client-generated UUID — no autoincrement.
  TextColumn get id => text()();

  /// Name of the table affected: "Patients", "Visits", "Vitals", "Documents".
  /// Named 'targetTable' to avoid collision with Drift's reserved getter.
  /// The underlying SQLite column is 'table_name'.
  TextColumn get targetTable => text().named('table_name')();

  /// UUID of the affected row in the target table.
  TextColumn get recordId => text()();

  /// Operation type: "create", "update", or "delete".
  TextColumn get operation => text()();

  /// Full JSON snapshot of the record's field values at the time of the
  /// operation. For "delete" this is a minimal object with just the id.
  TextColumn get payload => text()();

  /// Queue status: "pending", "synced", or "failed".
  /// Defaults to "pending" so new entries are immediately ready to drain.
  TextColumn get status =>
      text().withDefault(const Constant('pending'))();

  /// When this entry was enqueued.
  DateTimeColumn get createdAt => dateTime()();

  /// When the last sync attempt was made (nullable — null if never tried).
  DateTimeColumn get lastAttemptAt => dateTime().nullable()();

  /// How many times a sync attempt has been made for this entry.
  IntColumn get retryCount => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}
