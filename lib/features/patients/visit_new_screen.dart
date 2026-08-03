import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:medsync/core/db/app_database.dart';
import 'package:medsync/core/db/database_provider.dart';
import 'package:uuid/uuid.dart';

// ---------------------------------------------------------------------------
// Screen
// ---------------------------------------------------------------------------

class VisitNewScreen extends ConsumerStatefulWidget {
  const VisitNewScreen({super.key, required this.patientId});

  final String patientId;

  @override
  ConsumerState<VisitNewScreen> createState() => _VisitNewScreenState();
}

class _VisitNewScreenState extends ConsumerState<VisitNewScreen> {
  final _formKey = GlobalKey<FormState>();

  // Controllers
  late DateTime _visitDate;
  DateTime? _followUpDate;
  final _reasonCtrl = TextEditingController();
  final _symptomsCtrl = TextEditingController();
  final _diagnosisCtrl = TextEditingController();
  final _prescriptionCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _visitDate = DateTime.now();
  }

  @override
  void dispose() {
    _reasonCtrl.dispose();
    _symptomsCtrl.dispose();
    _diagnosisCtrl.dispose();
    _prescriptionCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Date pickers
  // ---------------------------------------------------------------------------

  Future<void> _pickVisitDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _visitDate,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 30)),
    );
    if (picked == null) return;
    // Keep time component from current _visitDate, replace date portion.
    setState(() {
      _visitDate = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _visitDate.hour,
        _visitDate.minute,
      );
    });
  }

  Future<void> _pickFollowUpDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _followUpDate ?? DateTime.now().add(const Duration(days: 7)),
      firstDate: DateTime.now(),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    setState(() => _followUpDate = picked);
  }

  // ---------------------------------------------------------------------------
  // Submit
  // ---------------------------------------------------------------------------

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _saving = true);
    final db = ref.read(databaseProvider);
    final now = DateTime.now();

    try {
      await db.visitsDao.insertVisit(
        VisitsCompanion.insert(
          id: const Uuid().v4(),
          patientId: widget.patientId,
          visitDate: _visitDate,
          reason: Value(_reasonCtrl.text.trim().isEmpty
              ? null
              : _reasonCtrl.text.trim()),
          symptoms: Value(_symptomsCtrl.text.trim().isEmpty
              ? null
              : _symptomsCtrl.text.trim()),
          diagnosis: Value(_diagnosisCtrl.text.trim().isEmpty
              ? null
              : _diagnosisCtrl.text.trim()),
          prescriptionNotes: Value(_prescriptionCtrl.text.trim().isEmpty
              ? null
              : _prescriptionCtrl.text.trim()),
          notes: Value(
              _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim()),
          followUpDate: Value(_followUpDate),
          createdAt: now,
          updatedAt: now,
        ),
      );

      if (mounted) {
        context.pop();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Visit recorded successfully'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error saving visit: $e'),
            backgroundColor: Theme.of(context).colorScheme.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('New Visit'),
        centerTitle: false,
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // ── Visit date ─────────────────────────────────────────────────
            _SectionHeader(label: 'Visit Date', icon: Icons.event_outlined),
            const SizedBox(height: 8),
            _DateTile(
              label: _formatDate(_visitDate),
              onTap: _pickVisitDate,
              required: true,
            ),
            const SizedBox(height: 20),

            // ── Reason ─────────────────────────────────────────────────────
            _SectionHeader(label: 'Reason for Visit', icon: Icons.help_outline),
            const SizedBox(height: 8),
            TextFormField(
              key: const Key('visit_reason_field'),
              controller: _reasonCtrl,
              decoration: const InputDecoration(
                hintText: 'e.g. Fever, Routine check-up',
                border: OutlineInputBorder(),
              ),
              textCapitalization: TextCapitalization.sentences,
            ),
            const SizedBox(height: 20),

            // ── Symptoms ───────────────────────────────────────────────────
            _SectionHeader(label: 'Symptoms', icon: Icons.sick_outlined),
            const SizedBox(height: 8),
            TextFormField(
              key: const Key('visit_symptoms_field'),
              controller: _symptomsCtrl,
              decoration: const InputDecoration(
                hintText: 'Describe observed symptoms',
                border: OutlineInputBorder(),
                alignLabelWithHint: true,
              ),
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
            ),
            const SizedBox(height: 20),

            // ── Diagnosis ──────────────────────────────────────────────────
            _SectionHeader(label: 'Diagnosis', icon: Icons.medical_services_outlined),
            const SizedBox(height: 8),
            TextFormField(
              key: const Key('visit_diagnosis_field'),
              controller: _diagnosisCtrl,
              decoration: const InputDecoration(
                hintText: 'Clinical diagnosis',
                border: OutlineInputBorder(),
                alignLabelWithHint: true,
              ),
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
            ),
            const SizedBox(height: 20),

            // ── Prescription ───────────────────────────────────────────────
            _SectionHeader(
                label: 'Prescription Notes',
                icon: Icons.medication_outlined),
            const SizedBox(height: 8),
            TextFormField(
              key: const Key('visit_prescription_field'),
              controller: _prescriptionCtrl,
              decoration: const InputDecoration(
                hintText: 'Medications, dosages, instructions',
                border: OutlineInputBorder(),
                alignLabelWithHint: true,
              ),
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
            ),
            const SizedBox(height: 20),

            // ── Notes ──────────────────────────────────────────────────────
            _SectionHeader(
                label: 'General Notes', icon: Icons.notes_outlined),
            const SizedBox(height: 8),
            TextFormField(
              key: const Key('visit_notes_field'),
              controller: _notesCtrl,
              decoration: const InputDecoration(
                hintText: 'Any additional observations',
                border: OutlineInputBorder(),
                alignLabelWithHint: true,
              ),
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
            ),
            const SizedBox(height: 20),

            // ── Follow-up date ─────────────────────────────────────────────
            _SectionHeader(
                label: 'Follow-up Date (Optional)',
                icon: Icons.event_repeat_outlined),
            const SizedBox(height: 8),
            _DateTile(
              label: _followUpDate != null
                  ? _formatDate(_followUpDate!)
                  : 'No follow-up scheduled',
              onTap: _pickFollowUpDate,
              required: false,
              trailing: _followUpDate != null
                  ? IconButton(
                      icon: const Icon(Icons.clear),
                      tooltip: 'Clear follow-up date',
                      onPressed: () => setState(() => _followUpDate = null),
                    )
                  : null,
            ),
            const SizedBox(height: 32),

            // ── Submit ─────────────────────────────────────────────────────
            FilledButton.icon(
              key: const Key('visit_submit_btn'),
              onPressed: _saving ? null : _submit,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined),
              label: Text(_saving ? 'Saving…' : 'Save Visit'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                backgroundColor: cs.primary,
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  String _formatDate(DateTime dt) =>
      '${_pad(dt.day)}/${_pad(dt.month)}/${dt.year}';

  String _pad(int v) => v.toString().padLeft(2, '0');
}

// ---------------------------------------------------------------------------
// Reusable sub-widgets
// ---------------------------------------------------------------------------

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.label, required this.icon});
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(icon, size: 16, color: theme.colorScheme.primary),
        const SizedBox(width: 6),
        Text(
          label,
          style: theme.textTheme.labelLarge?.copyWith(
            color: theme.colorScheme.primary,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _DateTile extends StatelessWidget {
  const _DateTile({
    required this.label,
    required this.onTap,
    required this.required,
    this.trailing,
  });

  final String label;
  final VoidCallback onTap;
  final bool required;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        decoration: BoxDecoration(
          border: Border.all(color: theme.colorScheme.outline),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Icon(Icons.calendar_today_outlined,
                size: 18, color: theme.colorScheme.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(label, style: theme.textTheme.bodyMedium),
            ),
            if (trailing != null)
              trailing!
            else
              Icon(Icons.chevron_right,
                  color: theme.colorScheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}
