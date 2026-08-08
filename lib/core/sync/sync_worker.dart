import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:medsync/core/db/app_database.dart';
import 'package:medsync/core/db/tables/conflict_log_table.dart';
import 'package:drift/drift.dart' as drift;
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

/// Maximum retry attempts before an entry is permanently shelved.
const _kMaxRetries = 5;

/// Drains the local [SyncQueue] and pushes each change to Firebase.
///
/// Design
/// ──────
/// • Call [run] on app resume, periodically, or manually ("Sync Now").
/// • Per-entry exceptions are caught individually — one failure does NOT
///   abort the rest of the batch.
/// • Entries with retryCount ≥ [_kMaxRetries] are skipped; the home screen
///   surfaces them as "Sync Issues".
/// • Last-write-wins conflict detection is applied before every "update"
///   write and logged to the local [ConflictLog] table.
class SyncWorker {
  SyncWorker({required this.db});

  final AppDatabase db;

  final _firestore = FirebaseFirestore.instance;
  final _storage = FirebaseStorage.instance;

  // ---------------------------------------------------------------------------
  // Public entry point
  // ---------------------------------------------------------------------------

  /// Process all pending queue entries. Returns the number of entries that
  /// were successfully synced in this pass.
  Future<int> run() async {
    final entries = await db.syncQueueDao.getPendingSyncEntries();
    int successCount = 0;

    for (final entry in entries) {
      // Skip permanently-failed entries — surfaced in UI instead.
      if (entry.retryCount >= _kMaxRetries) continue;

      try {
        await _processEntry(entry);
        await db.syncQueueDao.markSyncEntrySynced(entry.id);
        successCount++;
      } catch (_) {
        await db.syncQueueDao.markSyncEntryFailed(entry.id);
      }
    }

    return successCount;
  }

  /// Pull all patient records from Firestore and upsert them into the local
  /// SQLite database.  This is the "restore" step that runs after a fresh
  /// install or when the local DB is empty.
  ///
  /// Uses `insertOnConflictUpdate` so existing local rows are refreshed if the
  /// remote copy is newer, and new remote rows are inserted.  Safe to call
  /// repeatedly — it is idempotent.
  Future<int> restoreFromFirestore() async {
    int restored = 0;
    try {
      // Collect all record IDs that are locally pending a delete so we don't
      // re-insert them from Firestore — they were intentionally removed offline
      // and the delete hasn't been synced to the server yet.
      final pendingDeletes = await _getPendingDeleteIds();

      final snapshot =
          await _firestore.collection('patients').get();

      for (final doc in snapshot.docs) {
        // Skip records that are awaiting a local delete sync.
        if (pendingDeletes.contains(doc.id)) {
          debugPrint('[Restore] skipped pending-delete doc ${doc.id}');
          continue;
        }

        try {
          final data = doc.data();
          final companion = _firestoreDocToPatient(data);
          if (companion != null) {
            await db.into(db.patients).insertOnConflictUpdate(companion);
            restored++;
          }
        } catch (e) {
          // Skip individual malformed docs — don't abort the whole restore.
          debugPrint('[Restore] skipped doc ${doc.id}: $e');
        }
      }
    } catch (e) {
      debugPrint('[Restore] restoreFromFirestore error: $e');
    }
    return restored;
  }

  /// Returns the set of record IDs that have a pending "delete" operation in
  /// the local sync queue.  Used by [restoreFromFirestore] to avoid
  /// re-inserting records that the user deleted while offline.
  Future<Set<String>> _getPendingDeleteIds() async {
    final entries = await db.syncQueueDao.getPendingSyncEntries();
    return entries
        .where((e) => e.operation == 'delete')
        .map((e) => e.recordId)
        .toSet();
  }

  // ---------------------------------------------------------------------------
  // Per-entry dispatch
  // ---------------------------------------------------------------------------

  Future<void> _processEntry(SyncQueueData entry) async {
    final collection = _collectionFor(entry.targetTable);
    final docRef = _firestore.collection(collection).doc(entry.recordId);

    switch (entry.operation) {
      case 'create':
        await _writeDocument(
          docRef: docRef,
          entry: entry,
          isCreate: true,
        );

      case 'update':
        await _writeDocument(
          docRef: docRef,
          entry: entry,
          isCreate: false,
        );

      case 'delete':
        await docRef.delete();
    }
  }

  // ---------------------------------------------------------------------------
  // Document write with last-write-wins conflict detection
  // ---------------------------------------------------------------------------

  Future<void> _writeDocument({
    required DocumentReference<Map<String, dynamic>> docRef,
    required SyncQueueData entry,
    required bool isCreate,
  }) async {
    final data = _parsePayload(entry.payload, entry.targetTable);

    // ── Conflict detection for "update" operations ────────────────────────
    if (!isCreate) {
      final remoteSnap = await docRef.get();

      if (remoteSnap.exists) {
        final remoteTs = remoteSnap.data()?['updatedAt'];
        final localUpdatedAtStr =
            (data['updatedAt'] is Timestamp)
                ? (data['updatedAt'] as Timestamp)
                    .toDate()
                    .toIso8601String()
                : data['updatedAt']?.toString();

        if (remoteTs is Timestamp && localUpdatedAtStr != null) {
          final remoteDate = remoteTs.toDate();
          final localDate = DateTime.tryParse(localUpdatedAtStr);

          if (localDate != null && remoteDate.isAfter(localDate)) {
            // Remote is newer → skip write, log remote_wins.
            await _logConflict(
              entry: entry,
              localUpdatedAt: localUpdatedAtStr,
              remoteUpdatedAt: remoteDate.toIso8601String(),
              resolution: 'remote_wins',
            );
            return;
          } else {
            // Local is newer or equal → proceed, log local_wins.
            await _logConflict(
              entry: entry,
              localUpdatedAt: localUpdatedAtStr,
              remoteUpdatedAt: remoteTs.toDate().toIso8601String(),
              resolution: 'local_wins',
            );
          }
        }
      }
    }

    // ── Documents: upload file to Storage before writing Firestore doc ────
    if (entry.targetTable == 'Documents') {
      final rawMap = jsonDecode(entry.payload) as Map<String, dynamic>;
      final localPath = rawMap['localFilePath'] as String?;
      final patientId = rawMap['patientId'] as String? ?? 'unknown';

      if (localPath != null && localPath.isNotEmpty) {
        final downloadUrl = await _uploadToStorage(
          localFilePath: localPath,
          patientId: patientId,
          documentId: entry.recordId,
        );
        if (downloadUrl != null) {
          data['storageUrl'] = downloadUrl;
          // Persist the URL back to local DB so the document detail screen
          // can show the cloud link immediately after sync.
          await db.documentsDao.updateStorageUrl(entry.recordId, downloadUrl);
        }
      }
    }

    await docRef.set(data, SetOptions(merge: !isCreate));
  }

  // ---------------------------------------------------------------------------
  // Firebase Storage upload
  // ---------------------------------------------------------------------------

  Future<String?> _uploadToStorage({
    required String localFilePath,
    required String patientId,
    required String documentId,
  }) async {
    final file = File(localFilePath);
    if (!file.existsSync()) return null;

    final ext = p.extension(localFilePath).replaceFirst('.', '');
    final storagePath =
        'documents/$patientId/$documentId${ext.isNotEmpty ? '.$ext' : ''}';

    final ref = _storage.ref().child(storagePath);
    final snapshot = await ref.putFile(file);
    return await snapshot.ref.getDownloadURL();
  }

  // ---------------------------------------------------------------------------
  // Conflict logging
  // ---------------------------------------------------------------------------

  Future<void> _logConflict({
    required SyncQueueData entry,
    required String localUpdatedAt,
    required String remoteUpdatedAt,
    required String resolution,
  }) async {
    await db.conflictLogDao.insertConflict(
      ConflictLogCompanion.insert(
        id: const Uuid().v4(),
        targetTable: entry.targetTable,
        recordId: entry.recordId,
        localUpdatedAt: localUpdatedAt,
        remoteUpdatedAt: remoteUpdatedAt,
        resolvedAt: DateTime.now(),
        resolution: resolution,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  String _collectionFor(String tableName) => switch (tableName) {
        'Patients' => 'patients',
        'Visits' => 'visits',
        'Vitals' => 'vitals',
        'Documents' => 'documents',
        _ => tableName.toLowerCase(),
      };

  /// Parse the raw JSON payload stored in the sync queue into a
  /// Firestore-compatible map, converting ISO-8601 date strings in known
  /// datetime fields into Firestore [Timestamp] objects.
  Map<String, dynamic> _parsePayload(String rawPayload, String tableName) {
    final raw = jsonDecode(rawPayload) as Map<String, dynamic>;

    for (final field in _timestampFields(tableName)) {
      final val = raw[field];
      if (val is String && val.isNotEmpty) {
        final dt = DateTime.tryParse(val);
        if (dt != null) raw[field] = Timestamp.fromDate(dt);
      }
    }

    return raw;
  }

  List<String> _timestampFields(String tableName) => switch (tableName) {
        'Patients' => ['dateOfBirth', 'createdAt', 'updatedAt'],
        'Visits' => ['visitDate', 'followUpDate', 'createdAt', 'updatedAt'],
        'Vitals' => ['recordedAt', 'createdAt'],
        'Documents' => ['capturedAt', 'createdAt'],
        _ => [],
      };

  /// Converts a Firestore document map into a [PatientsCompanion] for local
  /// upsert.  Returns null if required fields (id, name) are missing.
  PatientsCompanion? _firestoreDocToPatient(Map<String, dynamic> data) {
    final id = data['id'] as String?;
    final name = data['name'] as String?;
    if (id == null || id.isEmpty || name == null || name.isEmpty) return null;

    DateTime? tsToDateTime(dynamic v) {
      if (v is Timestamp) return v.toDate();
      if (v is String) return DateTime.tryParse(v);
      return null;
    }

    return PatientsCompanion(
      id: drift.Value(id),
      name: drift.Value(name),
      age: drift.Value(data['age'] as int?),
      gender: drift.Value(data['gender'] as String?),
      dateOfBirth: drift.Value(tsToDateTime(data['dateOfBirth'])),
      phone: drift.Value(data['phone'] as String?),
      aadhaar: drift.Value(data['aadhaar'] as String?),
      address: drift.Value(data['address'] as String?),
      village: drift.Value(data['village'] as String?),
      bloodGroup: drift.Value(data['bloodGroup'] as String?),
      allergies: drift.Value(data['allergies'] as String?),
      existingConditions: drift.Value(data['existingConditions'] as String?),
      emergencyContactName:
          drift.Value(data['emergencyContactName'] as String?),
      emergencyContactPhone:
          drift.Value(data['emergencyContactPhone'] as String?),
      pregnancyStatus: drift.Value(data['pregnancyStatus'] as String?),
      hasDisability:
          drift.Value((data['hasDisability'] as bool?) ?? false),
      insuranceInfo: drift.Value(data['insuranceInfo'] as String?),
      photoPath: const drift.Value(null),
      qrCode: const drift.Value(null),
      createdAt: drift.Value(
          tsToDateTime(data['createdAt']) ?? DateTime.now()),
      updatedAt: drift.Value(
          tsToDateTime(data['updatedAt']) ?? DateTime.now()),
    );
  }
}
