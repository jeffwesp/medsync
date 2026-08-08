import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:medsync/core/db/app_database.dart';
import 'package:medsync/core/db/tables/documents_table.dart';
import 'package:medsync/core/db/tables/sync_queue_table.dart';
import 'package:uuid/uuid.dart';

part 'documents_dao.g.dart';

@DriftAccessor(tables: [Documents, SyncQueue])
class DocumentsDao extends DatabaseAccessor<AppDatabase>
    with _$DocumentsDaoMixin {
  DocumentsDao(super.db);

  // ---------------------------------------------------------------------------
  // Writes (each wrapped in a transaction that also enqueues a sync entry)
  // ---------------------------------------------------------------------------

  /// Insert a new document record.
  Future<void> insertDocument(DocumentsCompanion companion) async {
    await db.transaction(() async {
      await into(documents).insert(companion);
      await into(syncQueue).insert(
        SyncQueueCompanion.insert(
          id: const Uuid().v4(),
          targetTable: 'Documents',
          recordId: companion.id.value,
          operation: 'create',
          payload: jsonEncode(_companionToMap(companion)),
          createdAt: DateTime.now(),
        ),
      );
    });
  }

  /// Replace an existing document record (matched by primary key).
  Future<bool> updateDocument(DocumentsCompanion companion) async {
    late bool result;
    await db.transaction(() async {
      result = await update(documents).replace(companion);
      await into(syncQueue).insert(
        SyncQueueCompanion.insert(
          id: const Uuid().v4(),
          targetTable: 'Documents',
          recordId: companion.id.value,
          operation: 'update',
          payload: jsonEncode(_companionToMap(companion)),
          createdAt: DateTime.now(),
        ),
      );
    });
    return result;
  }

  // ---------------------------------------------------------------------------
  // Reads
  // ---------------------------------------------------------------------------

  /// Return all documents for a patient, sorted by capturedAt descending.
  Future<List<Document>> getDocumentsForPatient(String patientId) =>
      (select(documents)
            ..where((d) => d.patientId.equals(patientId))
            ..orderBy([(d) => OrderingTerm.desc(d.capturedAt)]))
          .get();

  /// Stream of documents for a patient — updates live.
  Stream<List<Document>> watchDocumentsForPatient(String patientId) =>
      (select(documents)
            ..where((d) => d.patientId.equals(patientId))
            ..orderBy([(d) => OrderingTerm.desc(d.capturedAt)]))
          .watch();

  /// Return a single document by UUID, or null if not found.
  Future<Document?> getDocumentById(String id) =>
      (select(documents)..where((d) => d.id.equals(id))).getSingleOrNull();

  // ---------------------------------------------------------------------------
  // Additional writes
  // ---------------------------------------------------------------------------

  /// Persist the Firebase Storage download URL back into the local document
  /// row after the sync worker uploads the file. Does not enqueue a new sync
  /// entry — this is a local-only annotation.
  Future<void> updateStorageUrl(String documentId, String storageUrl) =>
      (update(documents)..where((d) => d.id.equals(documentId))).write(
        DocumentsCompanion(storageUrl: Value(storageUrl)),
      );

  /// Insert a document row directly without adding a sync-queue entry.
  /// Used only by seed / demo scripts that bulk-insert data.
  Future<void> insertDocumentRaw(DocumentsCompanion companion) =>
      into(documents).insert(companion, mode: InsertMode.insertOrIgnore);

  // ---------------------------------------------------------------------------
  // Internal helpers
  // ---------------------------------------------------------------------------

  Map<String, dynamic> _companionToMap(DocumentsCompanion c) {
    return {
      'id': c.id.value,
      'patientId': c.patientId.value,
      'visitId': c.visitId.present ? c.visitId.value : null,
      'documentType': c.documentType.value,
      'localFilePath': c.localFilePath.value,
      'ocrRawText': c.ocrRawText.present ? c.ocrRawText.value : null,
      'ocrExtractedFields':
          c.ocrExtractedFields.present ? c.ocrExtractedFields.value : null,
      'capturedAt':
          c.capturedAt.present ? c.capturedAt.value.toIso8601String() : null,
      'createdAt':
          c.createdAt.present ? c.createdAt.value.toIso8601String() : null,
    };
  }
}
