import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:medsync/core/db/app_database.dart';
import 'package:medsync/core/db/database_provider.dart';
import 'package:medsync/features/patients/document_capture_screen.dart';

// ---------------------------------------------------------------------------
// Provider
// ---------------------------------------------------------------------------

final _documentDetailProvider =
    FutureProvider.autoDispose.family<Document?, String>((ref, id) {
  final db = ref.watch(databaseProvider);
  return db.documentsDao.getDocumentById(id);
});

// ---------------------------------------------------------------------------
// Screen
// ---------------------------------------------------------------------------

class DocumentDetailScreen extends ConsumerWidget {
  const DocumentDetailScreen({
    super.key,
    required this.documentId,
  });

  final String documentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final docAsync = ref.watch(_documentDetailProvider(documentId));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Document Details'),
        centerTitle: false,
      ),
      body: docAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (doc) {
          if (doc == null) {
            return const Center(child: Text('Document not found.'));
          }
          return _DocumentBody(doc: doc);
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Body
// ---------------------------------------------------------------------------

class _DocumentBody extends StatelessWidget {
  const _DocumentBody({required this.doc});

  final Document doc;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isPdf = doc.localFilePath.toLowerCase().endsWith('.pdf');
    final file = File(doc.localFilePath);
    final fileExists = file.existsSync();

    // Parse stored JSON fields back into a map.
    Map<String, String>? fields;
    if (doc.ocrExtractedFields != null) {
      try {
        final decoded = jsonDecode(doc.ocrExtractedFields!) as Map;
        fields = decoded.map((k, v) => MapEntry(k.toString(), v.toString()));
      } catch (_) {}
    }

    final typeLabel = DocumentType.values
        .where((e) => e.value == doc.documentType)
        .map((e) => e.label)
        .firstOrNull ?? doc.documentType;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        // ── File preview ───────────────────────────────────────────────────
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: !fileExists
              ? Container(
                  height: 140,
                  color: cs.surfaceContainerHighest,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.broken_image_outlined,
                          size: 48, color: cs.outline),
                      const SizedBox(height: 8),
                      Text('File not found', style: theme.textTheme.bodySmall),
                    ],
                  ),
                )
              : isPdf
                  ? Container(
                      height: 160,
                      color: cs.surfaceContainerHighest,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.picture_as_pdf_rounded,
                              size: 64, color: cs.tertiary),
                          const SizedBox(height: 8),
                          Text(
                            'PDF Document',
                            style: theme.textTheme.bodyMedium,
                          ),
                        ],
                      ),
                    )
                  : Image.file(
                      file,
                      width: double.infinity,
                      fit: BoxFit.contain,
                    ),
        ),
        const SizedBox(height: 20),

        // ── Metadata row ───────────────────────────────────────────────────
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              _MetaBadge(
                icon: Icons.description_outlined,
                label: typeLabel,
                color: cs.primary,
              ),
              const SizedBox(width: 12),
              _MetaBadge(
                icon: Icons.calendar_today_outlined,
                label:
                    '${doc.capturedAt.day}/${doc.capturedAt.month}/${doc.capturedAt.year}',
                color: cs.secondary,
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // ── Structured fields ──────────────────────────────────────────────
        if (fields != null && fields.isNotEmpty) ...[
          _SectionHeader(
            icon: Icons.auto_awesome,
            title: 'Extracted Lab Values',
            color: cs.primary,
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cs.primaryContainer.withAlpha(80),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: cs.primary.withAlpha(60)),
            ),
            child: Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final entry in fields.entries)
                  Chip(
                    label: Text(
                      '${entry.key}: ${entry.value}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    backgroundColor: cs.primaryContainer,
                    side: BorderSide(color: cs.primary.withAlpha(80)),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),
        ],

        // ── Raw OCR text ───────────────────────────────────────────────────
        if (doc.ocrRawText != null && doc.ocrRawText!.isNotEmpty) ...[
          _SectionHeader(
            icon: Icons.text_snippet_outlined,
            title: 'OCR Text',
            color: cs.secondary,
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: SelectableText(
              doc.ocrRawText!,
              style: theme.textTheme.bodySmall
                  ?.copyWith(fontFamily: 'monospace', height: 1.6),
            ),
          ),
          const SizedBox(height: 20),
        ],

        if (doc.ocrRawText == null && !isPdf)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline, color: cs.outline),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'No OCR text available for this document.',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.icon,
    required this.title,
    required this.color,
  });

  final IconData icon;
  final String title;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 6),
        Text(
          title,
          style: Theme.of(context)
              .textTheme
              .titleSmall
              ?.copyWith(fontWeight: FontWeight.w600, color: color),
        ),
      ],
    );
  }
}

class _MetaBadge extends StatelessWidget {
  const _MetaBadge({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 4),
        Text(
          label,
          style: Theme.of(context)
              .textTheme
              .bodySmall
              ?.copyWith(fontWeight: FontWeight.w600, color: color),
        ),
      ],
    );
  }
}
