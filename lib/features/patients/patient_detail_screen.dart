import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:medsync/core/db/app_database.dart';
import 'package:medsync/core/db/database_provider.dart';

// ---------------------------------------------------------------------------
// Provider: fetch patient by id
// ---------------------------------------------------------------------------

final _patientDetailProvider =
    FutureProvider.autoDispose.family<Patient?, String>((ref, id) {
  final db = ref.watch(databaseProvider);
  return db.patientsDao.getPatientById(id);
});

// ---------------------------------------------------------------------------
// Screen
// ---------------------------------------------------------------------------

class PatientDetailScreen extends ConsumerWidget {
  const PatientDetailScreen({super.key, required this.patientId});

  final String patientId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final patientAsync = ref.watch(_patientDetailProvider(patientId));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Patient Profile'),
        centerTitle: false,
        actions: [
          patientAsync.whenOrNull(
            data: (p) => p == null
                ? null
                : IconButton(
                    key: const Key('patient_edit_btn'),
                    tooltip: 'Edit patient',
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: () => context.push('/patients/new', extra: p)
                        .then((_) => ref.invalidate(_patientDetailProvider(patientId))),
                  ),
          ) ?? const SizedBox.shrink(),
        ],
      ),
      body: patientAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (patient) {
          if (patient == null) {
            return const Center(child: Text('Patient not found.'));
          }
          return _PatientProfile(patient: patient);
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Profile body
// ---------------------------------------------------------------------------

class _PatientProfile extends StatelessWidget {
  const _PatientProfile({required this.patient});

  final Patient patient;

  @override
  Widget build(BuildContext context) {
    final dob = patient.dateOfBirth;
    final dobText = dob != null
        ? '${dob.day}/${dob.month}/${dob.year}'
        : null;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // ── Avatar / name banner ─────────────────────────────────────────────
        _NameBanner(patient: patient),
        const SizedBox(height: 20),

        // ── Personal Details ─────────────────────────────────────────────────
        _DetailSection(
          title: 'Personal Details',
          icon: Icons.person_outline,
          rows: [
            _DetailRow('Age', patient.age?.toString()),
            _DetailRow('Gender', patient.gender),
            _DetailRow('Date of Birth', dobText),
            _DetailRow('Phone', patient.phone),
            _DetailRow('Aadhaar', patient.aadhaar),
            _DetailRow('Address', patient.address),
            _DetailRow('Village', patient.village),
            _DetailRow('Blood Group', patient.bloodGroup),
          ],
        ),
        const SizedBox(height: 16),

        // ── Medical Background ───────────────────────────────────────────────
        _DetailSection(
          title: 'Medical Background',
          icon: Icons.medical_information_outlined,
          rows: [
            _DetailRow('Allergies', patient.allergies),
            _DetailRow('Existing Conditions', patient.existingConditions),
          ],
        ),
        const SizedBox(height: 16),

        // ── Emergency Contact ────────────────────────────────────────────────
        _DetailSection(
          title: 'Emergency Contact',
          icon: Icons.contact_phone_outlined,
          rows: [
            _DetailRow('Name', patient.emergencyContactName),
            _DetailRow('Phone', patient.emergencyContactPhone),
          ],
        ),
        const SizedBox(height: 16),

        // ── Other ────────────────────────────────────────────────────────────
        _DetailSection(
          title: 'Other',
          icon: Icons.info_outline,
          rows: [
            _DetailRow('Pregnancy Status', patient.pregnancyStatus),
            _DetailRow(
                'Has Disability', patient.hasDisability ? 'Yes' : 'No'),
            _DetailRow('Insurance', patient.insuranceInfo),
          ],
        ),
        const SizedBox(height: 16),

        // ── Medical Timeline (placeholder — Day 2) ───────────────────────────
        _PlaceholderSection(
          title: 'Medical Timeline',
          icon: Icons.timeline_rounded,
          message: 'Visit history and clinical notes will appear here.\n'
              'This section will be built out on Day 2.',
        ),
        const SizedBox(height: 32),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Widgets
// ---------------------------------------------------------------------------

class _NameBanner extends StatelessWidget {
  const _NameBanner({required this.patient});

  final Patient patient;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 32,
            backgroundColor: theme.colorScheme.primary,
            child: Text(
              patient.name.isNotEmpty ? patient.name[0].toUpperCase() : '?',
              style: theme.textTheme.headlineSmall?.copyWith(
                color: theme.colorScheme.onPrimary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  patient.name,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (patient.village != null && patient.village!.isNotEmpty)
                  Text(
                    patient.village!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                if (patient.phone != null && patient.phone!.isNotEmpty)
                  Text(
                    patient.phone!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailSection extends StatelessWidget {
  const _DetailSection({
    required this.title,
    required this.icon,
    required this.rows,
  });

  final String title;
  final IconData icon;
  final List<_DetailRow> rows;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final visibleRows = rows.where((r) => r.value != null && r.value!.isNotEmpty).toList();

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Row(
              children: [
                Icon(icon, size: 16, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          if (visibleRows.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'No data recorded.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            )
          else
            ...visibleRows.map(
              (row) => _DetailRowTile(label: row.label, value: row.value!),
            ),
        ],
      ),
    );
  }
}

class _DetailRow {
  const _DetailRow(this.label, this.value);

  final String label;
  final String? value;
}

class _DetailRowTile extends StatelessWidget {
  const _DetailRowTile({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}

class _PlaceholderSection extends StatelessWidget {
  const _PlaceholderSection({
    required this.title,
    required this.icon,
    required this.message,
  });

  final String title;
  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        border: Border.all(
          color: theme.colorScheme.outlineVariant,
          style: BorderStyle.solid,
        ),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Row(
              children: [
                Icon(icon, size: 16, color: theme.colorScheme.onSurfaceVariant),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.tertiaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'Coming Day 2',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.tertiary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                Icon(
                  Icons.construction_outlined,
                  color: theme.colorScheme.onSurfaceVariant.withAlpha(120),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    message,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
