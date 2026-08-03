import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:medsync/core/db/app_database.dart';
import 'package:medsync/core/db/database_provider.dart';
import 'package:uuid/uuid.dart';

// ---------------------------------------------------------------------------
// Screen
// ---------------------------------------------------------------------------

class VitalsNewScreen extends ConsumerStatefulWidget {
  const VitalsNewScreen({
    super.key,
    required this.patientId,
    this.visitId,
  });

  final String patientId;
  final String? visitId;

  @override
  ConsumerState<VitalsNewScreen> createState() => _VitalsNewScreenState();
}

class _VitalsNewScreenState extends ConsumerState<VitalsNewScreen> {
  final _formKey = GlobalKey<FormState>();
  bool _saving = false;

  // Individual controllers
  final _tempCtrl = TextEditingController();
  final _pulseCtrl = TextEditingController();
  final _respCtrl = TextEditingController();
  final _systolicCtrl = TextEditingController();
  final _diastolicCtrl = TextEditingController();
  final _spo2Ctrl = TextEditingController();
  final _heightCtrl = TextEditingController();
  final _weightCtrl = TextEditingController();
  final _bloodSugarCtrl = TextEditingController();

  // Computed live
  double? _bmi;

  @override
  void initState() {
    super.initState();
    _heightCtrl.addListener(_recomputeBmi);
    _weightCtrl.addListener(_recomputeBmi);
  }

  @override
  void dispose() {
    _tempCtrl.dispose();
    _pulseCtrl.dispose();
    _respCtrl.dispose();
    _systolicCtrl.dispose();
    _diastolicCtrl.dispose();
    _spo2Ctrl.dispose();
    _heightCtrl.dispose();
    _weightCtrl.dispose();
    _bloodSugarCtrl.dispose();
    super.dispose();
  }

  void _recomputeBmi() {
    final h = double.tryParse(_heightCtrl.text);
    final w = double.tryParse(_weightCtrl.text);
    if (h != null && h > 0 && w != null && w > 0) {
      final hm = h / 100.0;
      setState(() => _bmi = w / (hm * hm));
    } else {
      setState(() => _bmi = null);
    }
  }

  // ---------------------------------------------------------------------------
  // Validators
  // ---------------------------------------------------------------------------

  String? _rangeValidator(
    String? val, {
    required double min,
    required double max,
    required String label,
    bool required = false,
  }) {
    if (val == null || val.trim().isEmpty) {
      return required ? '$label is required' : null;
    }
    final n = double.tryParse(val.trim());
    if (n == null) return 'Enter a valid number';
    if (n < min || n > max) return '$label must be $min–$max';
    return null;
  }

  // ---------------------------------------------------------------------------
  // Submit
  // ---------------------------------------------------------------------------

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _saving = true);
    final db = ref.read(databaseProvider);
    final now = DateTime.now();

    double? parseNullable(TextEditingController c) =>
        c.text.trim().isEmpty ? null : double.tryParse(c.text.trim());

    int? parseIntNullable(TextEditingController c) =>
        c.text.trim().isEmpty ? null : int.tryParse(c.text.trim());

    try {
      await db.vitalsDao.insertVitals(
        VitalsCompanion.insert(
          id: const Uuid().v4(),
          patientId: widget.patientId,
          visitId: Value(widget.visitId),
          recordedAt: now,
          temperature: Value(parseNullable(_tempCtrl)),
          pulse: Value(parseIntNullable(_pulseCtrl)),
          respirationRate: Value(parseIntNullable(_respCtrl)),
          bloodPressureSystolic: Value(parseIntNullable(_systolicCtrl)),
          bloodPressureDiastolic: Value(parseIntNullable(_diastolicCtrl)),
          oxygenSaturation: Value(parseIntNullable(_spo2Ctrl)),
          heightCm: Value(parseNullable(_heightCtrl)),
          weightKg: Value(parseNullable(_weightCtrl)),
          bmi: Value(_bmi),
          bloodSugar: Value(parseNullable(_bloodSugarCtrl)),
          createdAt: now,
        ),
      );

      if (mounted) {
        context.pop();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Vitals recorded successfully'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error saving vitals: $e'),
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
        title: const Text('Record Vitals'),
        centerTitle: false,
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (widget.visitId != null) ...[
              _InfoChip(label: 'Linked to current visit'),
              const SizedBox(height: 16),
            ],

            // ── Temperature ────────────────────────────────────────────────
            _VitalField(
              key: const Key('vital_temp_field'),
              controller: _tempCtrl,
              label: 'Temperature (°C)',
              hint: '36.5',
              icon: Icons.thermostat_outlined,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              validator: (v) => _rangeValidator(v,
                  min: 30, max: 45, label: 'Temperature'),
            ),
            const SizedBox(height: 16),

            // ── Pulse ──────────────────────────────────────────────────────
            _VitalField(
              key: const Key('vital_pulse_field'),
              controller: _pulseCtrl,
              label: 'Pulse (bpm)',
              hint: '72',
              icon: Icons.favorite_outline,
              keyboardType: TextInputType.number,
              validator: (v) =>
                  _rangeValidator(v, min: 30, max: 220, label: 'Pulse'),
            ),
            const SizedBox(height: 16),

            // ── Respiration ────────────────────────────────────────────────
            _VitalField(
              key: const Key('vital_resp_field'),
              controller: _respCtrl,
              label: 'Respiration Rate (breaths/min)',
              hint: '16',
              icon: Icons.air_outlined,
              keyboardType: TextInputType.number,
              validator: (v) => _rangeValidator(v,
                  min: 5, max: 60, label: 'Respiration rate'),
            ),
            const SizedBox(height: 16),

            // ── Blood Pressure ─────────────────────────────────────────────
            _SectionLabel(
                label: 'Blood Pressure (mmHg)',
                icon: Icons.monitor_heart_outlined),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _VitalField(
                    key: const Key('vital_systolic_field'),
                    controller: _systolicCtrl,
                    label: 'Systolic',
                    hint: '120',
                    icon: null,
                    keyboardType: TextInputType.number,
                    validator: (v) => _rangeValidator(v,
                        min: 60, max: 250, label: 'Systolic'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _VitalField(
                    key: const Key('vital_diastolic_field'),
                    controller: _diastolicCtrl,
                    label: 'Diastolic',
                    hint: '80',
                    icon: null,
                    keyboardType: TextInputType.number,
                    validator: (v) => _rangeValidator(v,
                        min: 40, max: 150, label: 'Diastolic'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // ── SpO2 ───────────────────────────────────────────────────────
            _VitalField(
              key: const Key('vital_spo2_field'),
              controller: _spo2Ctrl,
              label: 'Oxygen Saturation SpO₂ (%)',
              hint: '98',
              icon: Icons.bubble_chart_outlined,
              keyboardType: TextInputType.number,
              validator: (v) =>
                  _rangeValidator(v, min: 0, max: 100, label: 'SpO₂'),
            ),
            const SizedBox(height: 16),

            // ── Height ─────────────────────────────────────────────────────
            _VitalField(
              key: const Key('vital_height_field'),
              controller: _heightCtrl,
              label: 'Height (cm)',
              hint: '165',
              icon: Icons.height_outlined,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              validator: (v) =>
                  _rangeValidator(v, min: 30, max: 250, label: 'Height'),
            ),
            const SizedBox(height: 16),

            // ── Weight ─────────────────────────────────────────────────────
            _VitalField(
              key: const Key('vital_weight_field'),
              controller: _weightCtrl,
              label: 'Weight (kg)',
              hint: '60',
              icon: Icons.scale_outlined,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              validator: (v) =>
                  _rangeValidator(v, min: 1, max: 500, label: 'Weight'),
            ),
            const SizedBox(height: 12),

            // ── Live BMI display ───────────────────────────────────────────
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: _bmi != null
                  ? _BmiChip(bmi: _bmi!)
                  : const SizedBox.shrink(),
            ),
            const SizedBox(height: 16),

            // ── Blood Sugar ────────────────────────────────────────────────
            _VitalField(
              key: const Key('vital_blood_sugar_field'),
              controller: _bloodSugarCtrl,
              label: 'Blood Sugar (mg/dL)',
              hint: '95',
              icon: Icons.water_drop_outlined,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              validator: (v) =>
                  _rangeValidator(v, min: 20, max: 600, label: 'Blood sugar'),
            ),
            const SizedBox(height: 32),

            // ── Submit ─────────────────────────────────────────────────────
            FilledButton.icon(
              key: const Key('vitals_submit_btn'),
              onPressed: _saving ? null : _submit,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined),
              label: Text(_saving ? 'Saving…' : 'Save Vitals'),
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
}

// ---------------------------------------------------------------------------
// Reusable sub-widgets
// ---------------------------------------------------------------------------

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.label, required this.icon});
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

class _VitalField extends StatelessWidget {
  const _VitalField({
    super.key,
    required this.controller,
    required this.label,
    required this.hint,
    required this.icon,
    required this.keyboardType,
    required this.validator,
  });

  final TextEditingController controller;
  final String label;
  final String hint;
  final IconData? icon;
  final TextInputType keyboardType;
  final FormFieldValidator<String> validator;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
      ],
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        border: const OutlineInputBorder(),
        prefixIcon: icon != null ? Icon(icon) : null,
      ),
      validator: validator,
    );
  }
}

class _BmiChip extends StatelessWidget {
  const _BmiChip({required this.bmi});
  final double bmi;

  Color _bmiColor(double bmi) {
    if (bmi < 18.5) return Colors.blue;
    if (bmi < 25) return Colors.green;
    if (bmi < 30) return Colors.orange;
    return Colors.red;
  }

  String _bmiLabel(double bmi) {
    if (bmi < 18.5) return 'Underweight';
    if (bmi < 25) return 'Normal';
    if (bmi < 30) return 'Overweight';
    return 'Obese';
  }

  @override
  Widget build(BuildContext context) {
    final color = _bmiColor(bmi);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: color.withAlpha(30),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withAlpha(100)),
      ),
      child: Row(
        children: [
          Icon(Icons.calculate_outlined, color: color, size: 18),
          const SizedBox(width: 8),
          Text(
            'BMI: ${bmi.toStringAsFixed(1)}',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '(${_bmiLabel(bmi)})',
            style: TextStyle(color: color.withAlpha(200)),
          ),
        ],
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  const _InfoChip({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: cs.secondaryContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(Icons.link, size: 16, color: cs.secondary),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: cs.secondary,
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
