import 'package:drift/drift.dart';
import 'package:medsync/core/db/app_database.dart';
import 'package:medsync/core/db/tables/users_table.dart';

part 'users_dao.g.dart';

@DriftAccessor(tables: [Users])
class UsersDao extends DatabaseAccessor<AppDatabase> with _$UsersDaoMixin {
  UsersDao(super.db);

  /// Insert a new user record.
  Future<void> insertUser(UsersCompanion companion) =>
      into(users).insert(companion);

  /// Upsert a user by primary key — used after Firebase login to cache
  /// the Firebase profile locally.  On conflict (same id), the row is
  /// replaced with the new values.
  Future<void> upsertUser(UsersCompanion companion) =>
      into(users).insertOnConflictUpdate(companion);

  /// Look up a user by username — kept for legacy compatibility.
  Future<User?> getUserByUsername(String username) =>
      (select(users)..where((u) => u.username.equals(username)))
          .getSingleOrNull();

  /// Look up a user by primary key — used to restore a persisted session.
  Future<User?> getUserById(String id) =>
      (select(users)..where((u) => u.id.equals(id))).getSingleOrNull();

  /// Return the total number of users.
  Future<int> countUsers() async {
    final count = users.id.count();
    final query = selectOnly(users)..addColumns([count]);
    final row = await query.getSingle();
    return row.read(count) ?? 0;
  }
}
