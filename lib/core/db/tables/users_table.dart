import 'package:drift/drift.dart';

/// Drift table definition for Users (app login accounts).
/// Roles are stored as plain text strings mapped from [UserRole].
class Users extends Table {
  /// Client-generated UUID primary key.
  TextColumn get id => text()();

  /// Display name of the user.
  TextColumn get name => text()();

  /// Role: one of "asha_worker", "nurse", "doctor", "admin".
  TextColumn get role => text()();

  /// Login username (must be unique).
  TextColumn get username => text().unique()();

  /// SHA-256 hex hash of the password.
  TextColumn get passwordHash => text()();

  /// Timestamp when the account was created.
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Enum mapping for user roles — kept in sync with the TEXT stored in [Users.role].
enum UserRole {
  ashaWorker('asha_worker'),
  nurse('nurse'),
  doctor('doctor'),
  admin('admin');

  const UserRole(this.value);
  final String value;

  static UserRole fromString(String s) =>
      UserRole.values.firstWhere((r) => r.value == s,
          orElse: () => UserRole.ashaWorker);
}
