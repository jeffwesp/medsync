import 'package:drift/drift.dart' as drift;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:medsync/core/db/app_database.dart';
import 'package:medsync/core/db/database_provider.dart';
import 'package:uuid/uuid.dart';

class PatientNewScreen extends ConsumerStatefulWidget {
  /// When non-null, the form is in edit mode for this patient.
  const PatientNewScreen({super.key, this.existingPatient});

  final Patient? existingPatient;

  @override
  ConsumerState<PatientNewScreen> createState() => _PatientNewScreenState();
}

class _PatientNewScreenState extends ConsumerState<PatientNewScreen> {
  final _formKey = GlobalKey<FormState>();
  bool _saving = false;

  // ── Personal Details ──────────────────────────────────────────────────────
  final _nameCtrl = TextEditingController();
  final _ageCtrl = TextEditingController();
  String? _gender;
  DateTime? _dateOfBirth;
  final _phoneCtrl = TextEditingController();
  final _aadhaarCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _villageCtrl = TextEditingController();
  String? _bloodGroup;

  // ── Medical Background ────────────────────────────────────────────────────
  final _allergiesCtrl = TextEditingController();
  final _conditionsCtrl = TextEditingController();

  // ── Emergency Contact ─────────────────────────────────────────────────────
  final _emergencyNameCtrl = TextEditingController();
  final _emergencyPhoneCtrl = TextEditingController();

  // ── Other ─────────────────────────────────────────────────────────────────
  String? _pregnancyStatus;
  bool _hasDisability = false;
  final _insuranceCtrl = TextEditingController();

  bool get _isEdit => widget.existingPatient != null;

  static const _genders = ['Male', 'Female', 'Other'];
  static const _bloodGroups = [
    'A+', 'A−', 'B+', 'B−', 'AB+', 'AB−', 'O+', 'O−'
  ];
  static const _pregnancyStatuses = [
    'Not Pregnant', 'Pregnant', 'Postpartum', 'N/A'
  ];

  @override
  void initState() {
    super.initState();
    final p = widget.existingPatient;
    if (p != null) {
      _nameCtrl.text = p.name;
      _ageCtrl.text = p.age?.toString() ?? '';
      _gender = p.gender;
      _dateOfBirth = p.dateOfBirth;
      _phoneCtrl.text = p.phone ?? '';
      _aadhaarCtrl.text = p.aadhaar ?? '';
      _addressCtrl.text = p.address ?? '';
      _villageCtrl.text = p.village ?? '';
      _bloodGroup = p.bloodGroup;
      _allergiesCtrl.text = p.allergies ?? '';
      _conditionsCtrl.text = p.existingConditions ?? '';
      _emergencyNameCtrl.text = p.emergencyContactName ?? '';
      _emergencyPhoneCtrl.text = p.emergencyContactPhone ?? '';
      _pregnancyStatus = p.pregnancyStatus;
      _hasDisability = p.hasDisability;
      _insuranceCtrl.text = p.insuranceInfo ?? '';
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _ageCtrl.dispose();
    _phoneCtrl.dispose();
    _aadhaarCtrl.dispose();
    _addressCtrl.dispose();
    _villageCtrl.dispose();
    _allergiesCtrl.dispose();
    _conditionsCtrl.dispose();
    _emergencyNameCtrl.dispose();
    _emergencyPhoneCtrl.dispose();
    _insuranceCtrl.dispose();
    super.dispose();
  }

  /// Auto-calculates age from a given DOB relative to today.
  int _calcAge(DateTime dob) {
    final now = DateTime.now();
    int age = now.year - dob.year;
    if (now.month < dob.month ||
        (now.month == dob.month && now.day < dob.day)) {
      age--;
    }
    return age < 0 ? 0 : age;
  }

  Future<void> _pickDOB() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dateOfBirth ?? DateTime(1990),
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      setState(() {
        _dateOfBirth = picked;
        _ageCtrl.text = _calcAge(picked).toString();
      });
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    final db = ref.read(databaseProvider);
    final now = DateTime.now();
    final id = _isEdit ? widget.existingPatient!.id : const Uuid().v4();

    final companion = PatientsCompanion(
      id: drift.Value(id),
      name: drift.Value(_nameCtrl.text.trim()),
      age: drift.Value(
          _ageCtrl.text.trim().isEmpty ? null : int.parse(_ageCtrl.text.trim())),
      gender: drift.Value(_gender),
      dateOfBirth: drift.Value(_dateOfBirth),
      phone: drift.Value(
          _phoneCtrl.text.trim().isEmpty ? null : _phoneCtrl.text.trim()),
      aadhaar: drift.Value(
          _aadhaarCtrl.text.trim().isEmpty ? null : _aadhaarCtrl.text.trim()),
      address: drift.Value(
          _addressCtrl.text.trim().isEmpty ? null : _addressCtrl.text.trim()),
      village: drift.Value(
          _villageCtrl.text.trim().isEmpty ? null : _villageCtrl.text.trim()),
      bloodGroup: drift.Value(_bloodGroup),
      allergies: drift.Value(
          _allergiesCtrl.text.trim().isEmpty
              ? null
              : _allergiesCtrl.text.trim()),
      existingConditions: drift.Value(
          _conditionsCtrl.text.trim().isEmpty
              ? null
              : _conditionsCtrl.text.trim()),
      emergencyContactName: drift.Value(
          _emergencyNameCtrl.text.trim().isEmpty
              ? null
              : _emergencyNameCtrl.text.trim()),
      emergencyContactPhone: drift.Value(
          _emergencyPhoneCtrl.text.trim().isEmpty
              ? null
              : _emergencyPhoneCtrl.text.trim()),
      pregnancyStatus: drift.Value(_pregnancyStatus),
      hasDisability: drift.Value(_hasDisability),
      insuranceInfo: drift.Value(
          _insuranceCtrl.text.trim().isEmpty
              ? null
              : _insuranceCtrl.text.trim()),
      photoPath: const drift.Value(null),
      qrCode: const drift.Value(null),
      createdAt:
          drift.Value(_isEdit ? widget.existingPatient!.createdAt : now),
      updatedAt: drift.Value(now),
    );

    try {
      if (_isEdit) {
        await db.patientsDao.updatePatient(companion);
      } else {
        await db.patientsDao.insertPatient(companion);
      }

      if (mounted) {
        // Show snackbar first so it appears on the list screen after pop.
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_isEdit
                ? 'Patient updated successfully.'
                : 'Patient registered successfully.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
        if (context.canPop()) {
          context.pop();
        } else {
          context.go('/patients');
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error saving patient: $e'),
            backgroundColor: Theme.of(context).colorScheme.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'Edit Patient' : 'Register New Patient'),
        centerTitle: false,
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // ── Personal Details ────────────────────────────────────────────
            _SectionHeader(title: 'Personal Details', icon: Icons.person_outline),
            const SizedBox(height: 12),

            // Name (required)
            TextFormField(
              key: const Key('patient_name_field'),
              controller: _nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Full Name *',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.badge_outlined),
              ),
              textCapitalization: TextCapitalization.words,
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Name is required' : null,
            ),
            const SizedBox(height: 14),

            // Date of Birth (pick first → age auto-fills)
            InkWell(
              key: const Key('patient_dob_field'),
              onTap: _pickDOB,
              child: InputDecorator(
                decoration: InputDecoration(
                  labelText: 'Date of Birth',
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.calendar_today_outlined),
                  suffixIcon: _dateOfBirth != null
                      ? IconButton(
                          icon: const Icon(Icons.clear, size: 18),
                          tooltip: 'Clear date',
                          onPressed: () => setState(() {
                            _dateOfBirth = null;
                            _ageCtrl.clear();
                          }),
                        )
                      : null,
                ),
                child: Text(
                  _dateOfBirth == null
                      ? 'Tap to select'
                      : '${_dateOfBirth!.day.toString().padLeft(2, '0')}'
                          '/${_dateOfBirth!.month.toString().padLeft(2, '0')}'
                          '/${_dateOfBirth!.year}',
                  style: _dateOfBirth == null
                      ? TextStyle(color: theme.colorScheme.onSurfaceVariant)
                      : null,
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Age (auto-filled from DOB; can also be typed manually)
            TextFormField(
              key: const Key('patient_age_field'),
              controller: _ageCtrl,
              decoration: InputDecoration(
                labelText: 'Age',
                border: const OutlineInputBorder(),
                prefixIcon: const Icon(Icons.cake_outlined),
                helperText: _dateOfBirth != null
                    ? 'Calculated from date of birth'
                    : 'Or pick a date of birth above',
              ),
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: (_) {
                // Typing age manually → clear linked DOB
                if (_dateOfBirth != null) setState(() => _dateOfBirth = null);
              },
              validator: (v) {
                if (v == null || v.isEmpty) return null;
                final n = int.tryParse(v);
                if (n == null || n <= 0) return 'Enter a positive age';
                return null;
              },
            ),
            const SizedBox(height: 14),

            // Gender dropdown
            DropdownButtonFormField<String>(
              key: const Key('patient_gender_field'),
              // ignore: deprecated_member_use
              value: _gender,
              decoration: const InputDecoration(
                labelText: 'Gender',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.wc_outlined),
              ),
              items: _genders
                  .map((g) => DropdownMenuItem(value: g, child: Text(g)))
                  .toList(),
              onChanged: (v) => setState(() => _gender = v),
            ),
            const SizedBox(height: 14),

            // Phone
            TextFormField(
              key: const Key('patient_phone_field'),
              controller: _phoneCtrl,
              decoration: const InputDecoration(
                labelText: 'Phone Number',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.phone_outlined),
                hintText: '10-digit mobile number',
              ),
              keyboardType: TextInputType.phone,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              validator: (v) {
                if (v == null || v.isEmpty) return null;
                if (v.length != 10) return 'Phone must be exactly 10 digits';
                return null;
              },
            ),
            const SizedBox(height: 14),

            // Aadhaar
            TextFormField(
              key: const Key('patient_aadhaar_field'),
              controller: _aadhaarCtrl,
              decoration: const InputDecoration(
                labelText: 'Aadhaar Number',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.credit_card_outlined),
              ),
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            ),
            const SizedBox(height: 14),

            // Address
            TextFormField(
              key: const Key('patient_address_field'),
              controller: _addressCtrl,
              decoration: const InputDecoration(
                labelText: 'Address',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.home_outlined),
              ),
              maxLines: 2,
              textCapitalization: TextCapitalization.sentences,
            ),
            const SizedBox(height: 14),

            // Village
            TextFormField(
              key: const Key('patient_village_field'),
              controller: _villageCtrl,
              decoration: const InputDecoration(
                labelText: 'Village',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.location_city_outlined),
              ),
              textCapitalization: TextCapitalization.words,
            ),
            const SizedBox(height: 14),

            // Blood Group dropdown
            DropdownButtonFormField<String>(
              key: const Key('patient_blood_group_field'),
              // ignore: deprecated_member_use
              value: _bloodGroup,
              decoration: const InputDecoration(
                labelText: 'Blood Group',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.bloodtype_outlined),
              ),
              items: _bloodGroups
                  .map((b) => DropdownMenuItem(value: b, child: Text(b)))
                  .toList(),
              onChanged: (v) => setState(() => _bloodGroup = v),
            ),

            const SizedBox(height: 24),

            // ── Medical Background ───────────────────────────────────────────
            _SectionHeader(
                title: 'Medical Background',
                icon: Icons.medical_information_outlined),
            const SizedBox(height: 12),

            TextFormField(
              key: const Key('patient_allergies_field'),
              controller: _allergiesCtrl,
              decoration: const InputDecoration(
                labelText: 'Known Allergies',
                border: OutlineInputBorder(),
                hintText: 'e.g. Penicillin, Peanuts',
                prefixIcon: Icon(Icons.warning_amber_outlined),
              ),
              maxLines: 2,
            ),
            const SizedBox(height: 14),

            TextFormField(
              key: const Key('patient_conditions_field'),
              controller: _conditionsCtrl,
              decoration: const InputDecoration(
                labelText: 'Existing Conditions',
                border: OutlineInputBorder(),
                hintText: 'e.g. Hypertension, Diabetes',
                prefixIcon: Icon(Icons.health_and_safety_outlined),
              ),
              maxLines: 3,
            ),

            const SizedBox(height: 24),

            // ── Emergency Contact ────────────────────────────────────────────
            _SectionHeader(
                title: 'Emergency Contact',
                icon: Icons.contact_phone_outlined),
            const SizedBox(height: 12),

            TextFormField(
              key: const Key('patient_emergency_name_field'),
              controller: _emergencyNameCtrl,
              decoration: const InputDecoration(
                labelText: 'Contact Name',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.person_outline),
              ),
              textCapitalization: TextCapitalization.words,
            ),
            const SizedBox(height: 14),

            TextFormField(
              key: const Key('patient_emergency_phone_field'),
              controller: _emergencyPhoneCtrl,
              decoration: const InputDecoration(
                labelText: 'Contact Phone',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.phone_outlined),
              ),
              keyboardType: TextInputType.phone,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            ),

            const SizedBox(height: 24),

            // ── Pregnancy Status ─────────────────────────────────────────────
            _SectionHeader(
                title: 'Pregnancy Status',
                icon: Icons.pregnant_woman_outlined),
            const SizedBox(height: 12),

            DropdownButtonFormField<String>(
              key: const Key('patient_pregnancy_status_field'),
              // ignore: deprecated_member_use
              value: _pregnancyStatus,
              decoration: const InputDecoration(
                labelText: 'Pregnancy Status',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.pregnant_woman_outlined),
              ),
              items: _pregnancyStatuses
                  .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                  .toList(),
              onChanged: (v) => setState(() => _pregnancyStatus = v),
            ),

            const SizedBox(height: 24),

            // ── Disability ───────────────────────────────────────────────────
            _SectionHeader(
                title: 'Disability', icon: Icons.accessible_outlined),
            const SizedBox(height: 12),

            SwitchListTile(
              key: const Key('patient_disability_switch'),
              title: const Text('Has a disability'),
              subtitle: const Text('Check if the patient has a recognised disability'),
              value: _hasDisability,
              onChanged: (v) => setState(() => _hasDisability = v),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                  side: BorderSide(color: theme.colorScheme.outlineVariant)),
            ),

            const SizedBox(height: 24),

            // ── Insurance ────────────────────────────────────────────────────
            _SectionHeader(
                title: 'Insurance', icon: Icons.verified_user_outlined),
            const SizedBox(height: 12),

            TextFormField(
              key: const Key('patient_insurance_field'),
              controller: _insuranceCtrl,
              decoration: const InputDecoration(
                labelText: 'Insurance Information',
                border: OutlineInputBorder(),
                hintText: 'Policy number, provider, etc.',
                prefixIcon: Icon(Icons.policy_outlined),
              ),
              maxLines: 2,
            ),

            const SizedBox(height: 32),

            // ── Submit ───────────────────────────────────────────────────────
            FilledButton.icon(
              key: const Key('patient_submit_btn'),
              onPressed: _saving ? null : _submit,
              icon: _saving
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.save_outlined),
              label: Text(_isEdit ? 'Update Patient' : 'Register Patient'),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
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
// Section header widget
// ---------------------------------------------------------------------------

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.icon});

  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Icon(icon, size: 18, color: colorScheme.primary),
        const SizedBox(width: 8),
        Text(
          title,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: colorScheme.primary,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.4,
              ),
        ),
        const SizedBox(width: 8),
        Expanded(child: Divider(color: colorScheme.outlineVariant)),
      ],
    );
  }
}
