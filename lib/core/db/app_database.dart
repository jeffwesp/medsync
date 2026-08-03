import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:medsync/core/db/daos/patients_dao.dart';
import 'package:medsync/core/db/daos/users_dao.dart';
import 'package:medsync/core/db/tables/patients_table.dart';
import 'package:medsync/core/db/tables/users_table.dart';
import 'package:uuid/uuid.dart';
import 'package:crypto/crypto.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [Patients, Users],
  daos: [PatientsDao, UsersDao],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  /// Expose DAOs as named getters for convenience.
  @override
  PatientsDao get patientsDao => PatientsDao(this);
  @override
  UsersDao get usersDao => UsersDao(this);

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();

          // Indexes for search performance.
          await customStatement(
            'CREATE INDEX IF NOT EXISTS idx_patients_name '
            'ON patients(name COLLATE NOCASE)',
          );
          await customStatement(
            'CREATE INDEX IF NOT EXISTS idx_patients_phone '
            'ON patients(phone)',
          );
          await customStatement(
            'CREATE INDEX IF NOT EXISTS idx_patients_village '
            'ON patients(village COLLATE NOCASE)',
          );

          // Seed the demo user on first run.
          await _seedDemoUser();
        },
      );

  /// Inserts the demo ASHA worker if no users exist yet.
  Future<void> _seedDemoUser() async {
    final count = await usersDao.countUsers();
    if (count > 0) return;

    final passwordHash = _hashPassword('demo123');
    await usersDao.insertUser(
      UsersCompanion.insert(
        id: const Uuid().v4(),
        name: 'Asha Worker Demo',
        role: UserRole.ashaWorker.value,
        username: 'asha1',
        passwordHash: passwordHash,
        createdAt: DateTime.now(),
      ),
    );
  }

  /// SHA-256 hash of the password, returned as a hex string.
  static String _hashPassword(String password) {
    final bytes = utf8.encode(password);
    return sha256.convert(bytes).toString();
  }

  /// Public helper so the auth layer can hash passwords consistently.
  static String hashPassword(String password) => _hashPassword(password);
}

QueryExecutor _openConnection() {
  return driftDatabase(name: 'medsync_db');
}
