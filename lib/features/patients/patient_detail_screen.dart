import 'dart:io';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:medsync/core/ai/patient_summary.dart';
import 'package:medsync/core/db/app_database.dart';
import 'package:medsync/core/db/database_provider.dart';
import 'package:medsync/core/db/seed_test_data.dart';
import 'package:medsync/features/patients/document_capture_screen.dart';
import 'package:medsync/shared/widgets/error_snackbar.dart';

// ---------------------------------------------------------------------------
// Providers
// ---------------------------------------------------------------------------

final _patientDetailProvider =
    FutureProvider.autoDispose.family<Patient?, String>((ref, id) {
  final db = ref.watch(databaseProvider);
  return db.patientsDao.getPatientById(id);
});

// StreamProvider so timeline auto-refreshes when sync writes new records.
final _visitsProvider =
    StreamProvider.autoDispose.family<List<Visit>, String>((ref, patientId) {
  final db = ref.watch(databaseProvider);
  return db.visitsDao.watchVisitsForPatient(patientId);
});

final _vitalsProvider =
    StreamProvider.autoDispose.family<List<Vital>, String>((ref, patientId) {
  final db = ref.watch(databaseProvider);
  return db.vitalsDao
      .watchVitalsForPatient(patientId);
});

final _docsProvider =
    StreamProvider.autoDispose.family<List<Document>, String>((ref, patientId) {
  final db = ref.watch(databaseProvider);
  return db.documentsDao.watchDocumentsForPatient(patientId);
});

final _vitalsChartProvider = StreamProvider.autoDispose
    .family<List<Vital>, ({String patientId, String fieldName})>(
        (ref, args) {
  final db = ref.watch(databaseProvider);
  return db.vitalsDao
      .watchVitalsForPatientByType(args.patientId, args.fieldName);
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
                    onPressed: () => context
                        .push('/patients/new', extra: p)
                        .then((_) =>
                            ref.invalidate(_patientDetailProvider(patientId))),
                  ),
          ) ??
              const SizedBox.shrink(),
          patientAsync.whenOrNull(
            data: (p) => p == null
                ? null
                : _DeleteButton(patient: p),
          ) ??
              const SizedBox.shrink(),
          // Debug: seed test visits+vitals
          IconButton(
            key: const Key('seed_test_data_btn'),
            tooltip: 'Seed test data (dev)',
            icon: const Text('🌱', style: TextStyle(fontSize: 18)),
            onPressed: () async {
              final db = ref.read(databaseProvider);
              try {
                await seedTestVisitsAndVitals(db, patientId);
                // Stream providers auto-update — no invalidate needed.
                if (context.mounted) {
                  AppSnackbar.showSuccess(
                    context,
                    '✅ Test data seeded (3 visits + 4 vitals)',
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  AppSnackbar.showError(context, 'Seed failed: $e');
                }
              }
            },
          ),
        ],
      ),
      // FABs for Add Visit / Add Vitals
      floatingActionButton: patientAsync.whenOrNull(
        data: (p) => p == null
            ? null
            : _ActionButtons(patientId: patientId, ref: ref),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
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
// FAB row for Add Visit / Add Vitals
// ---------------------------------------------------------------------------

class _ActionButtons extends StatelessWidget {
  const _ActionButtons({required this.patientId, required this.ref});

  final String patientId;
  final WidgetRef ref;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        FloatingActionButton.extended(
          key: const Key('add_vitals_fab'),
          heroTag: 'add_vitals',
          icon: const Icon(Icons.monitor_heart_outlined),
          label: const Text('Add Vitals'),
          onPressed: () => context
              .push('/patients/$patientId/vitals/new')
              .then((_) => _invalidateAll(ref, patientId)),
        ),
        const SizedBox(height: 10),
        FloatingActionButton.extended(
          key: const Key('add_visit_fab'),
          heroTag: 'add_visit',
          icon: const Icon(Icons.add_circle_outline),
          label: const Text('Add Visit'),
          onPressed: () => context
              .push('/patients/$patientId/visits/new')
              .then((_) => _invalidateAll(ref, patientId)),
        ),
        const SizedBox(height: 10),
        FloatingActionButton.extended(
          key: const Key('add_report_fab'),
          heroTag: 'add_report',
          icon: const Icon(Icons.document_scanner_outlined),
          label: const Text('Add Report'),
          backgroundColor: Theme.of(context).colorScheme.tertiary,
          foregroundColor: Theme.of(context).colorScheme.onTertiary,
          onPressed: () => context
              .push('/patients/$patientId/documents/new')
              .then((_) => _invalidateAll(ref, patientId)),
        ),
      ],
    );
  }

  // Stream providers react to DB changes automatically — no need to invalidate
  // on pop. Keep this for any future non-stream providers.
  void _invalidateAll(WidgetRef ref, String patientId) {}
}

// ---------------------------------------------------------------------------
// Delete button with loading state and error handling
// ---------------------------------------------------------------------------

class _DeleteButton extends ConsumerStatefulWidget {
  const _DeleteButton({required this.patient});
  final Patient patient;
  @override
  ConsumerState<_DeleteButton> createState() => _DeleteButtonState();
}

class _DeleteButtonState extends ConsumerState<_DeleteButton> {
  bool _deleting = false;

  @override
  Widget build(BuildContext context) {
    if (_deleting) {
      return const Padding(
        padding: EdgeInsets.symmetric(horizontal: 16),
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    return IconButton(
      key: const Key('patient_delete_btn'),
      tooltip: 'Delete patient',
      icon: Icon(Icons.delete_outline,
          color: Theme.of(context).colorScheme.error),
      onPressed: () async {
        // Capture BuildContext-derived values before any async gap.
        final messenger = ScaffoldMessenger.of(context);
        final router = GoRouter.of(context);
        final errorColor = Theme.of(context).colorScheme.error;
        final patientName = widget.patient.name;

        final confirm = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Delete Patient?'),
            content: Text(
              'This will permanently delete "$patientName" and all '
              'associated data. This action cannot be undone.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(ctx).colorScheme.error,
                  foregroundColor: Theme.of(ctx).colorScheme.onError,
                ),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Delete'),
              ),
            ],
          ),
        );
        if (confirm == true && mounted) {
          setState(() => _deleting = true);
          try {
            final db = ref.read(databaseProvider);
            await db.patientsDao.deletePatient(widget.patient.id);
            if (mounted) {
              messenger.hideCurrentSnackBar();
              messenger.showSnackBar(SnackBar(
                content: Row(children: [
                  const Icon(Icons.check_circle_outline,
                      color: Colors.white, size: 18),
                  const SizedBox(width: 8),
                  Expanded(child: Text('$patientName has been deleted.')),
                ]),
                behavior: SnackBarBehavior.floating,
                duration: const Duration(seconds: 3),
              ));
              router.go('/patients');
            }
          } catch (e) {
            if (mounted) {
              setState(() => _deleting = false);
              messenger.hideCurrentSnackBar();
              messenger.showSnackBar(SnackBar(
                content: Row(children: [
                  const Icon(Icons.error_outline, color: Colors.white, size: 18),
                  const SizedBox(width: 8),
                  Expanded(child: Text('Failed to delete patient: $e')),
                ]),
                backgroundColor: errorColor,
                behavior: SnackBarBehavior.floating,
                duration: const Duration(seconds: 4),
              ));
            }
          }
        }
      },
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
    final dobText =
        dob != null ? '${dob.day}/${dob.month}/${dob.year}' : null;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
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
            _DetailRow('Has Disability', patient.hasDisability ? 'Yes' : 'No'),
            _DetailRow('Insurance', patient.insuranceInfo),
          ],
        ),
        const SizedBox(height: 16),

        // ── Vitals Trends chart ──────────────────────────────────────────────
        _VitalsTrendsSection(patientId: patient.id),
        const SizedBox(height: 16),

        // ── Medical Timeline ─────────────────────────────────────────────────
        _TimelineSection(patientId: patient.id),
        const SizedBox(height: 16),

        // ── Reports & Documents ──────────────────────────────────────────────
        _DocumentsSection(patientId: patient.id),
        const SizedBox(height: 16),

        // ── AI Assistant ────────────────────────────────────────────────────
        _AiAssistantSection(patientId: patient.id),
        const SizedBox(height: 32),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Vitals Trends Section
// ---------------------------------------------------------------------------

class _VitalsTrendsSection extends ConsumerStatefulWidget {
  const _VitalsTrendsSection({required this.patientId});
  final String patientId;

  @override
  ConsumerState<_VitalsTrendsSection> createState() =>
      _VitalsTrendsSectionState();
}

class _VitalsTrendsSectionState extends ConsumerState<_VitalsTrendsSection> {
  String _selected = 'bloodPressure';

  static const _options = {
    'bloodPressure': 'Blood Pressure',
    'bloodSugar': 'Blood Sugar',
    'weight': 'Weight',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    final chartAsync = ref.watch(_vitalsChartProvider(
        (patientId: widget.patientId, fieldName: _selected)));

    return Container(
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Row(
              children: [
                Icon(Icons.show_chart_rounded,
                    size: 16, color: cs.primary),
                const SizedBox(width: 8),
                Text(
                  'Vitals Trends',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: cs.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // Dropdown
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: InputDecorator(
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                isDense: true,
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _selected,
                  isDense: true,
                  isExpanded: true,
                  items: _options.entries
                      .map((e) => DropdownMenuItem(
                          value: e.key, child: Text(e.value)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _selected = v);
                  },
                ),
              ),
            ),
          ),

          // Chart
          Padding(
            padding:
                const EdgeInsets.only(left: 8, right: 16, bottom: 16),
            child: SizedBox(
              height: 200,
              child: chartAsync.when(
                loading: () =>
                    const Center(child: CircularProgressIndicator()),
                error: (e, _) =>
                    Center(child: Text('Chart error: $e')),
                data: (vitals) => _VitalsLineChart(
                  vitals: vitals,
                  fieldName: _selected,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Line chart widget
// ---------------------------------------------------------------------------

class _VitalsLineChart extends StatelessWidget {
  const _VitalsLineChart({
    required this.vitals,
    required this.fieldName,
  });

  final List<Vital> vitals;
  final String fieldName;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    if (vitals.length < 2) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.bar_chart_outlined,
                color: cs.onSurfaceVariant.withAlpha(100), size: 40),
            const SizedBox(height: 8),
            Text(
              'Not enough data yet',
              style: TextStyle(
                color: cs.onSurfaceVariant,
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
        ),
      );
    }

    // Build spot lists
    List<FlSpot> buildSpots(double? Function(Vital) extractor) {
      final result = <FlSpot>[];
      for (var i = 0; i < vitals.length; i++) {
        final v = extractor(vitals[i]);
        if (v != null) result.add(FlSpot(i.toDouble(), v));
      }
      return result;
    }

    List<LineChartBarData> lineBars;

    switch (fieldName) {
      case 'bloodPressure':
        final systolicSpots =
            buildSpots((v) => v.bloodPressureSystolic?.toDouble());
        final diastolicSpots =
            buildSpots((v) => v.bloodPressureDiastolic?.toDouble());
        lineBars = [
          _lineBar(systolicSpots, color: cs.primary),
          _lineBar(diastolicSpots, color: cs.tertiary),
        ];
      case 'bloodSugar':
        lineBars = [
          _lineBar(buildSpots((v) => v.bloodSugar), color: cs.secondary),
        ];
      case 'weight':
        lineBars = [
          _lineBar(buildSpots((v) => v.weightKg), color: Colors.teal),
        ];
      default:
        lineBars = [];
    }

    // Date labels on x axis
    String xLabel(double x) {
      final idx = x.toInt();
      if (idx < 0 || idx >= vitals.length) return '';
      final dt = vitals[idx].recordedAt;
      return '${_monthShort(dt.month)}${dt.year.toString().substring(2)}';
    }

    return LineChart(
      LineChartData(
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          getDrawingHorizontalLine: (v) => FlLine(
            color: cs.outlineVariant.withAlpha(80),
            strokeWidth: 1,
          ),
        ),
        titlesData: FlTitlesData(
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 36,
              getTitlesWidget: (v, meta) => Text(
                v.toStringAsFixed(0),
                style: const TextStyle(fontSize: 10),
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              interval: 1,
              getTitlesWidget: (v, meta) => Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  xLabel(v),
                  style: const TextStyle(fontSize: 9),
                ),
              ),
            ),
          ),
          rightTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false)),
          topTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false)),
        ),
        borderData: FlBorderData(show: false),
        lineBarsData: lineBars,
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => cs.surfaceContainerHighest,
            getTooltipItems: (spots) => spots
                .map((s) => LineTooltipItem(
                      s.y.toStringAsFixed(1),
                      TextStyle(
                        color: cs.onSurface,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ))
                .toList(),
          ),
        ),
      ),
    );
  }

  LineChartBarData _lineBar(List<FlSpot> spots, {required Color color}) {
    return LineChartBarData(
      spots: spots,
      isCurved: true,
      color: color,
      barWidth: 2.5,
      dotData: FlDotData(
        show: true,
        getDotPainter: (spot, percent, bar, index) => FlDotCirclePainter(
          radius: 4,
          color: color,
          strokeWidth: 2,
          strokeColor: Colors.white,
        ),
      ),
      belowBarData: BarAreaData(
        show: true,
        color: color.withAlpha(25),
      ),
    );
  }

  String _monthShort(int m) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return months[m - 1];
  }
}

// ---------------------------------------------------------------------------
// Timeline Section
// ---------------------------------------------------------------------------

/// A unified timeline entry that can be either a Visit or a Vital.
sealed class _TimelineEntry {
  DateTime get date;
}

class _VisitEntry extends _TimelineEntry {
  _VisitEntry(this.visit);
  final Visit visit;
  @override
  DateTime get date => visit.visitDate;
}

class _VitalEntry extends _TimelineEntry {
  _VitalEntry(this.vital);
  final Vital vital;
  @override
  DateTime get date => vital.recordedAt;
}

class _TimelineSection extends ConsumerWidget {
  const _TimelineSection({required this.patientId});
  final String patientId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    final visitsAsync = ref.watch(_visitsProvider(patientId));
    final vitalsAsync = ref.watch(_vitalsProvider(patientId));

    return Container(
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Row(
              children: [
                Icon(Icons.timeline_rounded, size: 16, color: cs.primary),
                const SizedBox(width: 8),
                Text(
                  'Medical Timeline',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: cs.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // Body
          if (visitsAsync.isLoading || vitalsAsync.isLoading)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (visitsAsync.hasError || vitalsAsync.hasError)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Could not load timeline.',
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: cs.error),
              ),
            )
          else
            _TimelineBody(
              visits: visitsAsync.value ?? [],
              vitals: vitalsAsync.value ?? [],
            ),
        ],
      ),
    );
  }
}

class _TimelineBody extends StatelessWidget {
  const _TimelineBody({required this.visits, required this.vitals});

  final List<Visit> visits;
  final List<Vital> vitals;

  @override
  Widget build(BuildContext context) {
    // Merge into unified list
    final List<_TimelineEntry> entries = [
      ...visits.map(_VisitEntry.new),
      ...vitals.map(_VitalEntry.new),
    ]..sort((a, b) => b.date.compareTo(a.date));

    if (entries.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Text(
          'No visits or vitals recorded yet.\nTap "Add Visit" or "Add Vitals" to get started.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontStyle: FontStyle.italic,
              ),
        ),
      );
    }

    // Group by month-year
    final grouped = <String, List<_TimelineEntry>>{};
    for (final e in entries) {
      final key = _monthYearKey(e.date);
      grouped.putIfAbsent(key, () => []).add(e);
    }

    final sections = grouped.entries.toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final section in sections) ...[
          _MonthHeader(label: section.key),
          for (final entry in section.value) _TimelineTile(entry: entry),
        ],
      ],
    );
  }

  String _monthYearKey(DateTime dt) {
    const months = [
      'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December',
    ];
    return '${months[dt.month - 1]} ${dt.year}';
  }
}

class _MonthHeader extends StatelessWidget {
  const _MonthHeader({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: cs.surfaceContainerHigh,
      child: Text(
        label,
        style: theme.textTheme.labelMedium?.copyWith(
          fontWeight: FontWeight.w700,
          color: cs.onSurfaceVariant,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

class _TimelineTile extends StatelessWidget {
  const _TimelineTile({required this.entry});
  final _TimelineEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    final (icon, title, subtitle, color) = switch (entry) {
      _VisitEntry(:final visit) => (
          Icons.local_hospital_outlined,
          visit.reason ?? 'Visit',
          _visitSubtitle(visit),
          cs.primary,
        ),
      _VitalEntry(:final vital) => (
          Icons.monitor_heart_outlined,
          _vitalTitle(vital),
          _vitalSubtitle(vital),
          cs.tertiary,
        ),
    };

    return InkWell(
      onTap: () => _showDetail(context, entry),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Left: icon + date column
            Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: color.withAlpha(25),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 18, color: color),
                ),
                Container(width: 1.5, height: 32, color: cs.outlineVariant),
              ],
            ),
            const SizedBox(width: 12),
            // Right: content
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _formatDate(entry.date),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
            const Icon(Icons.chevron_right, size: 16),
          ],
        ),
      ),
    );
  }

  String _visitSubtitle(Visit v) {
    final parts = <String>[];
    if (v.diagnosis != null && v.diagnosis!.isNotEmpty) {
      parts.add('Dx: ${v.diagnosis}');
    }
    if (v.prescriptionNotes != null && v.prescriptionNotes!.isNotEmpty) {
      parts.add('Rx: ${v.prescriptionNotes}');
    }
    return parts.join(' · ');
  }

  String _vitalTitle(Vital v) {
    if (v.bloodPressureSystolic != null && v.bloodPressureDiastolic != null) {
      return 'BP ${v.bloodPressureSystolic}/${v.bloodPressureDiastolic} mmHg';
    }
    if (v.weightKg != null) return 'Weight ${v.weightKg} kg';
    if (v.temperature != null) return 'Temp ${v.temperature}°C';
    if (v.bloodSugar != null) return 'Blood Sugar ${v.bloodSugar} mg/dL';
    return 'Vitals Reading';
  }

  String _vitalSubtitle(Vital v) {
    final parts = <String>[];
    if (v.pulse != null) parts.add('Pulse: ${v.pulse} bpm');
    if (v.oxygenSaturation != null) parts.add('SpO₂: ${v.oxygenSaturation}%');
    if (v.bmi != null) parts.add('BMI: ${v.bmi!.toStringAsFixed(1)}');
    return parts.join(' · ');
  }

  void _showDetail(BuildContext context, _TimelineEntry entry) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => switch (entry) {
        _VisitEntry(:final visit) => _VisitDetailSheet(visit: visit),
        _VitalEntry(:final vital) => _VitalDetailSheet(vital: vital),
      },
    );
  }

  String _formatDate(DateTime dt) =>
      '${_pad(dt.day)}/${_pad(dt.month)}/${dt.year}';

  String _pad(int v) => v.toString().padLeft(2, '0');
}

// ---------------------------------------------------------------------------
// Detail bottom sheets
// ---------------------------------------------------------------------------

class _VisitDetailSheet extends StatelessWidget {
  const _VisitDetailSheet({required this.visit});
  final Visit visit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return DraggableScrollableSheet(
      initialChildSize: 0.6,
      minChildSize: 0.3,
      maxChildSize: 0.92,
      builder: (_, controller) => Container(
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: ListView(
          controller: controller,
          padding: const EdgeInsets.all(20),
          children: [
            // Handle
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: cs.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Row(
              children: [
                Icon(Icons.local_hospital_outlined, color: cs.primary),
                const SizedBox(width: 10),
                Text(
                  'Visit Details',
                  style: theme.textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _SheetRow('Date', _fmtDateTime(visit.visitDate)),
            if (visit.reason != null && visit.reason!.isNotEmpty)
              _SheetRow('Reason', visit.reason!),
            if (visit.symptoms != null && visit.symptoms!.isNotEmpty)
              _SheetRow('Symptoms', visit.symptoms!),
            if (visit.diagnosis != null && visit.diagnosis!.isNotEmpty)
              _SheetRow('Diagnosis', visit.diagnosis!),
            if (visit.prescriptionNotes != null &&
                visit.prescriptionNotes!.isNotEmpty)
              _SheetRow('Prescription', visit.prescriptionNotes!),
            if (visit.notes != null && visit.notes!.isNotEmpty)
              _SheetRow('Notes', visit.notes!),
            if (visit.followUpDate != null)
              _SheetRow('Follow-up', _fmtDate(visit.followUpDate!)),
          ],
        ),
      ),
    );
  }

  String _fmtDateTime(DateTime dt) =>
      '${_p(dt.day)}/${_p(dt.month)}/${dt.year}  ${_p(dt.hour)}:${_p(dt.minute)}';

  String _fmtDate(DateTime dt) => '${_p(dt.day)}/${_p(dt.month)}/${dt.year}';

  String _p(int v) => v.toString().padLeft(2, '0');
}

class _VitalDetailSheet extends StatelessWidget {
  const _VitalDetailSheet({required this.vital});
  final Vital vital;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return DraggableScrollableSheet(
      initialChildSize: 0.6,
      minChildSize: 0.3,
      maxChildSize: 0.92,
      builder: (_, controller) => Container(
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: ListView(
          controller: controller,
          padding: const EdgeInsets.all(20),
          children: [
            // Handle
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: cs.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Row(
              children: [
                Icon(Icons.monitor_heart_outlined, color: cs.tertiary),
                const SizedBox(width: 10),
                Text(
                  'Vitals Reading',
                  style: theme.textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _SheetRow('Recorded At', _fmtDateTime(vital.recordedAt)),
            if (vital.temperature != null)
              _SheetRow('Temperature', '${vital.temperature} °C'),
            if (vital.pulse != null)
              _SheetRow('Pulse', '${vital.pulse} bpm'),
            if (vital.respirationRate != null)
              _SheetRow('Respiration Rate', '${vital.respirationRate} /min'),
            if (vital.bloodPressureSystolic != null ||
                vital.bloodPressureDiastolic != null)
              _SheetRow(
                'Blood Pressure',
                '${vital.bloodPressureSystolic ?? '–'}/${vital.bloodPressureDiastolic ?? '–'} mmHg',
              ),
            if (vital.oxygenSaturation != null)
              _SheetRow('SpO₂', '${vital.oxygenSaturation}%'),
            if (vital.heightCm != null)
              _SheetRow('Height', '${vital.heightCm} cm'),
            if (vital.weightKg != null)
              _SheetRow('Weight', '${vital.weightKg} kg'),
            if (vital.bmi != null)
              _SheetRow('BMI', vital.bmi!.toStringAsFixed(1)),
            if (vital.bloodSugar != null)
              _SheetRow('Blood Sugar', '${vital.bloodSugar} mg/dL'),
          ],
        ),
      ),
    );
  }

  String _fmtDateTime(DateTime dt) =>
      '${_p(dt.day)}/${_p(dt.month)}/${dt.year}  ${_p(dt.hour)}:${_p(dt.minute)}';

  String _p(int v) => v.toString().padLeft(2, '0');
}

class _SheetRow extends StatelessWidget {
  const _SheetRow(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Text(value, style: theme.textTheme.bodySmall),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Existing reusable widgets (kept intact)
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
    final visibleRows =
        rows.where((r) => r.value != null && r.value!.isNotEmpty).toList();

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

// ---------------------------------------------------------------------------
// Reports & Documents Section
// ---------------------------------------------------------------------------

class _DocumentsSection extends ConsumerWidget {
  const _DocumentsSection({required this.patientId});

  final String patientId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final docsAsync = ref.watch(_docsProvider(patientId));
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Container(
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Row(
              children: [
                Icon(Icons.folder_copy_outlined, size: 16, color: cs.tertiary),
                const SizedBox(width: 8),
                Text(
                  'Reports & Documents',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                docsAsync.whenOrNull(
                      data: (docs) => Text(
                        '${docs.length}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ) ??
                    const SizedBox.shrink(),
              ],
            ),
          ),
          const Divider(height: 1),
          docsAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(20),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (e, _) => Padding(
              padding: const EdgeInsets.all(16),
              child: Text('Error: $e'),
            ),
            data: (docs) {
              if (docs.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.all(20),
                  child: Center(
                    child: Column(
                      children: [
                        Icon(Icons.document_scanner_outlined,
                            size: 36, color: cs.outline),
                        const SizedBox(height: 8),
                        Text(
                          'No documents yet',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }
              return ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: docs.length,
                separatorBuilder: (ctx, idx) => const Divider(height: 1),
                itemBuilder: (context, i) {
                  final doc = docs[i];
                  return _DocumentTile(doc: doc, patientId: patientId);
                },
              );
            },
          ),
        ],
      ),
    );
  }
}

class _DocumentTile extends StatelessWidget {
  const _DocumentTile({required this.doc, required this.patientId});

  final Document doc;
  final String patientId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    final isPdf = doc.localFilePath.toLowerCase().endsWith('.pdf');
    final file = File(doc.localFilePath);
    final fileExists = file.existsSync();

    final typeLabel = DocumentType.values
        .where((e) => e.value == doc.documentType)
        .map((e) => e.label)
        .firstOrNull ?? doc.documentType;

    return ListTile(
      onTap: () => context.push(
        '/patients/$patientId/documents/${doc.id}',
      ),
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          width: 48,
          height: 48,
          child: !fileExists
              ? Container(
                  color: cs.surfaceContainerHighest,
                  child: Icon(Icons.broken_image_outlined,
                      color: cs.outline, size: 24),
                )
              : isPdf
                  ? Container(
                      color: cs.tertiaryContainer,
                      child: Icon(Icons.picture_as_pdf_rounded,
                          color: cs.tertiary, size: 28),
                    )
                  : Image.file(file, fit: BoxFit.cover),
        ),
      ),
      title: Text(
        typeLabel,
        style: theme.textTheme.bodyMedium
            ?.copyWith(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        '${doc.capturedAt.day}/${doc.capturedAt.month}/${doc.capturedAt.year}',
        style: theme.textTheme.bodySmall
            ?.copyWith(color: cs.onSurfaceVariant),
      ),
      trailing: const Icon(Icons.chevron_right_rounded),
    );
  }
}

// ---------------------------------------------------------------------------
// AI Assistant Section  (Prompt 8)
// ---------------------------------------------------------------------------

/// Four quick-prompt buttons that run local Drift queries and display the
/// result in a text card.  All outputs are rule-based — no LLM, no network.
class _AiAssistantSection extends ConsumerStatefulWidget {
  const _AiAssistantSection({required this.patientId});
  final String patientId;

  @override
  ConsumerState<_AiAssistantSection> createState() =>
      _AiAssistantSectionState();
}

class _AiAssistantSectionState extends ConsumerState<_AiAssistantSection> {
  String? _output;
  bool _isLoading = false;

  Future<void> _run(Future<String> Function() action) async {
    setState(() {
      _isLoading = true;
      _output = null;
    });
    try {
      final result = await action();
      if (mounted) setState(() => _output = result);
    } catch (e) {
      if (mounted) setState(() => _output = 'Error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final db = ref.read(databaseProvider);

    return Container(
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Header ────────────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Row(
              children: [
                Icon(Icons.auto_awesome_rounded, size: 16, color: cs.primary),
                const SizedBox(width: 8),
                Text(
                  'AI Assistant',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: cs.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // ── Disclaimer caption ────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              '⚠️ Rule-based outputs only. Not AI-generated diagnoses. '
              'For clinical decision support only.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: cs.onSurfaceVariant,
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
          const SizedBox(height: 12),

          // ── Quick prompt buttons ──────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _PromptButton(
                  key: const Key('ai_summarize_btn'),
                  label: 'Summarize Patient',
                  icon: Icons.summarize_rounded,
                  onTap: () => _run(
                    () => generatePatientSummary(widget.patientId, db),
                  ),
                ),
                _PromptButton(
                  key: const Key('ai_recent_visits_btn'),
                  label: 'Recent Visits',
                  icon: Icons.calendar_month_rounded,
                  onTap: () => _run(() => _recentVisits(db)),
                ),
                _PromptButton(
                  key: const Key('ai_medications_btn'),
                  label: 'Current Medications',
                  icon: Icons.medication_rounded,
                  onTap: () => _run(() => _currentMedications(db)),
                ),
                _PromptButton(
                  key: const Key('ai_high_risk_btn'),
                  label: 'High-Risk Indicators',
                  icon: Icons.warning_amber_rounded,
                  onTap: () => _run(() => _highRiskIndicators(db)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // ── Output card ───────────────────────────────────────────────────
          if (_isLoading)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_output != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: cs.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: cs.outlineVariant),
                ),
                child: SelectableText(
                  _output!,
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            )
          else
            const SizedBox(height: 4),
        ],
      ),
    );
  }

  // ── Local query helpers ─────────────────────────────────────────────────────

  Future<String> _recentVisits(AppDatabase db) async {
    final visits = await db.visitsDao.getVisitsForPatient(widget.patientId);
    if (visits.isEmpty) return 'No visits recorded yet.';

    final recent = visits.take(5);
    final lines = recent.map((v) {
      final date =
          '${v.visitDate.day}/${v.visitDate.month}/${v.visitDate.year}';
      final reason = v.reason?.isNotEmpty == true ? v.reason! : 'General visit';
      return '• $date — $reason';
    });
    return 'Last ${recent.length} visits:\n${lines.join('\n')}';
  }

  Future<String> _currentMedications(AppDatabase db) async {
    final cutoff = DateTime.now().subtract(const Duration(days: 30));
    final visits = await db.visitsDao.getVisitsForPatient(widget.patientId);
    final withRx = visits
        .where(
          (v) =>
              v.prescriptionNotes != null &&
              v.prescriptionNotes!.isNotEmpty &&
              v.visitDate.isAfter(cutoff),
        )
        .toList();

    if (withRx.isEmpty) {
      return 'No active prescriptions found in the last 30 days.';
    }

    final lines = withRx.map((v) {
      final date =
          '${v.visitDate.day}/${v.visitDate.month}/${v.visitDate.year}';
      return '• $date: ${v.prescriptionNotes}';
    });
    return 'Prescriptions (last 30 days):\n${lines.join('\n')}';
  }

  Future<String> _highRiskIndicators(AppDatabase db) async {
    final vitals = await db.vitalsDao.getVitalsForPatient(widget.patientId);
    if (vitals.isEmpty) return 'No vitals recorded — cannot assess risk.';

    final latest = vitals.first;
    final risks = <String>[];

    final systolic = latest.bloodPressureSystolic ?? 0;
    final diastolic = latest.bloodPressureDiastolic ?? 0;
    if (systolic >= 180 || diastolic >= 120) {
      risks.add(
        '🔴 High BP ($systolic/$diastolic mmHg) — refer immediately.',
      );
    }

    final sugar = latest.bloodSugar ?? 0;
    if (sugar >= 250) {
      risks.add(
        '🔴 High blood sugar (${sugar.toStringAsFixed(1)} mg/dL) — refer immediately.',
      );
    }

    if (risks.isEmpty) {
      return '✅ No high-risk indicators currently flagged.\n'
          '(BP: ${systolic > 0 ? '$systolic/$diastolic mmHg' : 'not recorded'}, '
          'Sugar: ${sugar > 0 ? '${sugar.toStringAsFixed(1)} mg/dL' : 'not recorded'})';
    }
    return 'High-risk indicators:\n${risks.join('\n')}';
  }
}

// ── Small prompt button chip ─────────────────────────────────────────────────

class _PromptButton extends StatelessWidget {
  const _PromptButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ActionChip(
      avatar: Icon(icon, size: 16, color: cs.primary),
      label: Text(label),
      onPressed: onTap,
      backgroundColor: cs.primaryContainer,
      labelStyle: TextStyle(
        color: cs.onPrimaryContainer,
        fontSize: 12,
        fontWeight: FontWeight.w500,
      ),
    );
  }
}
