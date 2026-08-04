import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:medsync/core/db/daos/documents_dao.dart';
import 'package:medsync/core/db/daos/patients_dao.dart';
import 'package:medsync/core/db/daos/sync_queue_dao.dart';
import 'package:medsync/core/db/daos/users_dao.dart';
import 'package:medsync/core/db/daos/visits_dao.dart';
import 'package:medsync/core/db/daos/vitals_dao.dart';
import 'package:medsync/core/db/tables/documents_table.dart';
import 'package:medsync/core/db/tables/patients_table.dart';
import 'package:medsync/core/db/tables/sync_queue_table.dart';
import 'package:medsync/core/db/tables/users_table.dart';
import 'package:medsync/core/db/tables/visits_table.dart';
import 'package:medsync/core/db/tables/vitals_table.dart';
import 'package:uuid/uuid.dart';
import 'package:crypto/crypto.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [Patients, Users, Visits, Vitals, Documents, SyncQueue],
  daos: [PatientsDao, UsersDao, VisitsDao, VitalsDao, DocumentsDao, SyncQueueDao],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  /// Expose DAOs as named getters for convenience.
  @override
  PatientsDao get patientsDao => PatientsDao(this);
  @override
  UsersDao get usersDao => UsersDao(this);
  @override
  VisitsDao get visitsDao => VisitsDao(this);
  @override
  VitalsDao get vitalsDao => VitalsDao(this);
  @override
  DocumentsDao get documentsDao => DocumentsDao(this);
  @override
  SyncQueueDao get syncQueueDao => SyncQueueDao(this);

  @override
  int get schemaVersion => 4;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await _createIndexes();
          // Seed the demo user on first run.
          await _seedDemoUser();
        },
        onUpgrade: (m, from, to) async {
          // Dev-only: drop all tables and recreate for clean schema.
          // In production, replace this with proper ALTER TABLE migrations.
          for (final table in allTables) {
            await m.deleteTable(table.actualTableName);
          }
          await m.createAll();
          await _createIndexes();
          await _seedDemoUser();
        },
      );

  Future<void> _createIndexes() async {
    // Patients search indexes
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

    // Composite index: all visits for a patient sorted by date
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_visits_patient_date '
      'ON visits(patient_id, visit_date DESC)',
    );

    // Composite index: all vitals for a patient sorted by time
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_vitals_patient_recorded '
      'ON vitals(patient_id, recorded_at DESC)',
    );

    // Index: all documents for a patient sorted by capturedAt
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_documents_patient_id '
      'ON documents(patient_id)',
    );

    // Index: pending sync entries by createdAt for drain ordering
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_sync_queue_status '
      'ON sync_queue(status, created_at)',
    );
  }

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
