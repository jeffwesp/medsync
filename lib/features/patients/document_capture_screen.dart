import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:uuid/uuid.dart';
import 'dart:convert';

import 'package:medsync/core/db/app_database.dart';
import 'package:medsync/core/db/database_provider.dart';
import 'package:medsync/core/ocr/ocr_field_extractor.dart';

// ---------------------------------------------------------------------------
// Document types
// ---------------------------------------------------------------------------

enum DocumentType {
  labReport('lab_report', 'Lab Report'),
  xray('xray', 'X-Ray'),
  scan('scan', 'Scan'),
  ultrasound('ultrasound', 'Ultrasound'),
  prescriptionPhoto('prescription_photo', 'Prescription Photo');

  const DocumentType(this.value, this.label);
  final String value;
  final String label;

  static DocumentType fromValue(String v) =>
      DocumentType.values.firstWhere((e) => e.value == v);
}

// ---------------------------------------------------------------------------
// Screen state
// ---------------------------------------------------------------------------

class DocumentCaptureScreen extends ConsumerStatefulWidget {
  const DocumentCaptureScreen({super.key, required this.patientId});

  final String patientId;

  @override
  ConsumerState<DocumentCaptureScreen> createState() =>
      _DocumentCaptureScreenState();
}

class _DocumentCaptureScreenState extends ConsumerState<DocumentCaptureScreen> {
  // ── File selection
  File? _selectedFile;
  bool _isPdf = false;

  // ── OCR state
  bool _isRunningOcr = false;
  String? _ocrRawText;
  Map<String, String>? _parsedFields;

  // ── Form fields
  DocumentType _selectedType = DocumentType.labReport;
  late DateTime _capturedAt;
  final _ocrTextController = TextEditingController();
  final Map<String, TextEditingController> _fieldControllers = {};

  // ── Saving
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _capturedAt = DateTime.now();
  }

  @override
  void dispose() {
    _ocrTextController.dispose();
    for (final c in _fieldControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  // ── Pick / capture --------------------------------------------------------

  Future<void> _pickFromCamera() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.camera,
      imageQuality: 85,
    );
    if (picked == null) return;
    await _processImage(File(picked.path));
  }

  Future<void> _pickFromGallery() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );
    if (picked == null) return;
    await _processImage(File(picked.path));
  }

  Future<void> _pickPdf() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (result == null || result.files.isEmpty) return;
    final path = result.files.single.path;
    if (path == null) return;
    final copied = await _copyToDocumentsDir(File(path));
    setState(() {
      _selectedFile = copied;
      _isPdf = true;
      _ocrRawText = null;
      _parsedFields = null;
      _ocrTextController.clear();
      _fieldControllers.clear();
    });
  }

  /// Copies a picked file into the app's permanent documents/ subfolder so
  /// the path is stable (not a temp/cache path that gets cleared).
  Future<File> _copyToDocumentsDir(File source) async {
    final dir = await getApplicationDocumentsDirectory();
    final docsDir = Directory(p.join(dir.path, 'documents'));
    await docsDir.create(recursive: true);
    final ext = p.extension(source.path);
    final dest = File(p.join(docsDir.path, '${const Uuid().v4()}$ext'));
    return source.copy(dest.path);
  }

  Future<void> _processImage(File raw) async {
    final copied = await _copyToDocumentsDir(raw);
    setState(() {
      _selectedFile = copied;
      _isPdf = false;
      _isRunningOcr = true;
      _ocrRawText = null;
      _parsedFields = null;
      _ocrTextController.clear();
      _fieldControllers.clear();
    });

    try {
      final inputImage = InputImage.fromFile(copied);
      final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
      final recognised = await recognizer.processImage(inputImage);
      await recognizer.close();

      final raw = recognised.text;
      final parsed = extractLabFields(raw);

      setState(() {
        _ocrRawText = raw;
        _parsedFields = parsed;
        _ocrTextController.text = raw;

        // Build controllers for each parsed field so the user can edit them.
        _fieldControllers.clear();
        if (parsed != null) {
          for (final entry in parsed.entries) {
            _fieldControllers[entry.key] = TextEditingController(
              text: entry.value,
            );
          }
        }
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('OCR failed: $e'),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isRunningOcr = false);
    }
  }

  // ── Save -----------------------------------------------------------------

  Future<void> _save() async {
    if (_selectedFile == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a file first.')),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      final db = ref.read(databaseProvider);
      final id = const Uuid().v4();

      // Collect (possibly corrected) OCR text from the text field.
      final correctedRaw = _isPdf
          ? null
          : _ocrTextController.text.trim().isEmpty
          ? null
          : _ocrTextController.text.trim();

      // Build (possibly corrected) extracted fields from the chip controllers.
      Map<String, String>? correctedFields;
      if (_fieldControllers.isNotEmpty) {
        correctedFields = {
          for (final e in _fieldControllers.entries)
            if (e.value.text.trim().isNotEmpty) e.key: e.value.text.trim(),
        };
        if (correctedFields.isEmpty) correctedFields = null;
      }

      await db.documentsDao.insertDocument(
        DocumentsCompanion.insert(
          id: id,
          patientId: widget.patientId,
          documentType: _selectedType.value,
          localFilePath: _selectedFile!.path,
          ocrRawText: Value(correctedRaw),
          ocrExtractedFields: Value(
            correctedFields != null ? jsonEncode(correctedFields) : null,
          ),
          capturedAt: _capturedAt,
          createdAt: DateTime.now(),
        ),
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Document saved successfully'),
            behavior: SnackBarBehavior.floating,
          ),
        );
        context.pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error saving document: $e'),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  // ── UI -------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Add Report'),
        centerTitle: false,
        actions: [
          if (_isSaving)
            const Padding(
              padding: EdgeInsets.only(right: 16),
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else
            TextButton.icon(
              key: const Key('doc_save_btn'),
              onPressed: _selectedFile != null ? _save : null,
              icon: const Icon(Icons.save_outlined),
              label: const Text('Save'),
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── File source picker ─────────────────────────────────────────
            Text(
              'Select Source',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _SourceButton(
                  key: const Key('doc_camera_btn'),
                  icon: Icons.camera_alt_rounded,
                  label: 'Camera',
                  color: cs.primary,
                  onTap: _pickFromCamera,
                ),
                const SizedBox(width: 10),
                _SourceButton(
                  key: const Key('doc_gallery_btn'),
                  icon: Icons.photo_library_rounded,
                  label: 'Gallery',
                  color: cs.secondary,
                  onTap: _pickFromGallery,
                ),
                const SizedBox(width: 10),
                _SourceButton(
                  key: const Key('doc_pdf_btn'),
                  icon: Icons.picture_as_pdf_rounded,
                  label: 'PDF',
                  color: cs.tertiary,
                  onTap: _pickPdf,
                ),
              ],
            ),
            const SizedBox(height: 20),

            // ── Preview ────────────────────────────────────────────────────
            if (_selectedFile != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: _isPdf
                    ? Container(
                        height: 140,
                        color: cs.surfaceContainerHighest,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.picture_as_pdf_rounded,
                              size: 56,
                              color: cs.tertiary,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              p.basename(_selectedFile!.path),
                              style: theme.textTheme.bodySmall,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      )
                    : Image.file(
                        _selectedFile!,
                        height: 220,
                        width: double.infinity,
                        fit: BoxFit.cover,
                      ),
              ),
              const SizedBox(height: 20),
            ],

            // ── OCR running indicator ──────────────────────────────────────
            if (_isRunningOcr) ...[
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: cs.primaryContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      'Running OCR… (offline, no network needed)',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: cs.onPrimaryContainer,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
            ],

            // ── Parsed fields chips ────────────────────────────────────────
            if (_parsedFields != null && _parsedFields!.isNotEmpty) ...[
              Row(
                children: [
                  Icon(Icons.auto_awesome, size: 18, color: cs.primary),
                  const SizedBox(width: 6),
                  Text(
                    'Extracted Fields — please verify',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: cs.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: cs.primaryContainer.withAlpha(80),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: cs.primary.withAlpha(60)),
                ),
                child: Column(
                  children: [
                    for (final entry in _fieldControllers.entries) ...[
                      Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: Text(
                              entry.key,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: cs.onSurface,
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 3,
                            child: TextField(
                              controller: entry.value,
                              decoration: InputDecoration(
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(8),
                                  borderSide: BorderSide(color: cs.outline),
                                ),
                              ),
                              style: theme.textTheme.bodyMedium,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 20),
            ],

            // ── Raw OCR text review ────────────────────────────────────────
            if (_ocrRawText != null) ...[
              Row(
                children: [
                  Icon(
                    Icons.text_snippet_outlined,
                    size: 18,
                    color: cs.secondary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'OCR Raw Text — review & correct',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: cs.secondary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _ocrTextController,
                maxLines: 10,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFamily: 'monospace',
                ),
                decoration: InputDecoration(
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  hintText: 'OCR text appears here for review…',
                ),
              ),
              const SizedBox(height: 20),
            ],

            // ── Document type ──────────────────────────────────────────────
            Text(
              'Document Type',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<DocumentType>(
              key: const Key('doc_type_dropdown'),
              initialValue: _selectedType,
              decoration: InputDecoration(
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 14,
                ),
              ),
              items: DocumentType.values
                  .map((t) => DropdownMenuItem(value: t, child: Text(t.label)))
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => _selectedType = v);
              },
            ),
            const SizedBox(height: 20),

            // ── Captured at date ───────────────────────────────────────────
            Text(
              'Document Date',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            ListTile(
              key: const Key('doc_captured_at_tile'),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 2,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: cs.outline),
              ),
              leading: Icon(Icons.calendar_today_outlined, color: cs.primary),
              title: Text(
                '${_capturedAt.day}/${_capturedAt.month}/${_capturedAt.year}',
              ),
              subtitle: const Text('Tap to change'),
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _capturedAt,
                  firstDate: DateTime(2000),
                  lastDate: DateTime.now(),
                );
                if (picked != null) setState(() => _capturedAt = picked);
              },
            ),
            const SizedBox(height: 32),

            // ── Save button ────────────────────────────────────────────────
            FilledButton.icon(
              key: const Key('doc_save_bottom_btn'),
              onPressed: (_selectedFile != null && !_isSaving) ? _save : null,
              icon: const Icon(Icons.save_outlined),
              label: const Text('Save Document'),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Source picker button
// ---------------------------------------------------------------------------

class _SourceButton extends StatelessWidget {
  const _SourceButton({
    super.key,
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Material(
        color: color.withAlpha(25),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Column(
              children: [
                Icon(icon, color: color, size: 28),
                const SizedBox(height: 6),
                Text(
                  label,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
