import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:medsync/core/db/app_database.dart';
import 'package:medsync/core/db/database_provider.dart';
import 'package:medsync/core/db/seed_demo_data.dart';
import 'package:medsync/core/db/seed_large_dataset.dart';
import 'package:medsync/core/sync/sync_provider.dart';
import 'package:medsync/features/auth/auth_provider.dart';
import 'package:medsync/shared/widgets/components/connectivity_banner.dart';
import 'package:medsync/shared/widgets/components/pending_sync_dialog.dart';
import 'package:medsync/shared/widgets/error_snackbar.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen>
    with WidgetsBindingObserver {
  Timer? _periodicTimer;
  bool _pendingSyncDialogShown = false;
  String? _previousSyncError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Start the 2-minute periodic sync timer.
    _periodicTimer = Timer.periodic(
      const Duration(minutes: 2),
      (_) => _triggerSync(),
    );
    // Show the pending-sync dialog after the first frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _maybeShowPendingSyncDialog();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _periodicTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycleState) {
    if (lifecycleState == AppLifecycleState.resumed) {
      _triggerSync();
      _pendingSyncDialogShown = false; // allow dialog on next resume
      _maybeShowPendingSyncDialog();
    }
  }

  Future<void> _triggerSync() async {
    await ref.read(syncProvider.notifier).sync();
  }

  Future<void> _maybeShowPendingSyncDialog() async {
    if (_pendingSyncDialogShown) return;
    if (!mounted) return;
    _pendingSyncDialogShown = true;
    await PendingSyncDialog.showIfNeeded(context, ref);
  }

  /// Surface sync errors as a snackbar whenever [SyncState.lastError] changes.
  void _checkSyncError(SyncState syncState) {
    final err = syncState.lastError;
    if (err != null && err != _previousSyncError) {
      _previousSyncError = err;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          AppSnackbar.showError(context, 'Sync failed: $err');
        }
      });
    } else if (err == null) {
      _previousSyncError = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final syncState = ref.watch(syncProvider);
    final isOnline = ref.watch(isOnlineProvider);

    // Surface sync errors.
    _checkSyncError(syncState);

    // Live counts.
    final patientsAsync = ref.watch(_totalPatientsProvider);
    final todayVisitsAsync = ref.watch(_todayVisitsCountProvider);
    final highRiskAsync = ref.watch(_highRiskPatientCountProvider);
    final pendingCountAsync = ref.watch(_pendingSyncCountProvider);
    final syncedTodayAsync = ref.watch(_syncedTodayCountProvider);
    final failedCountAsync = ref.watch(_failedCountProvider);
    final permanentlyFailedAsync = ref.watch(_permanentlyFailedProvider);

    return Scaffold(
      backgroundColor: colorScheme.surface,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── Header ─────────────────────────────────────────────────────
              Row(
                children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: colorScheme.primaryContainer,
                    child: Icon(Icons.person, color: colorScheme.primary),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Welcome back,',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        Text(
                          user.name,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // ── Online / Offline status chip ──
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 400),
                    child: isOnline
                        ? _StatusChip(
                            key: const ValueKey('online'),
                            label: 'Online',
                            color: const Color(0xFF2E7D32),
                            background: const Color(0xFFE8F5E9),
                            icon: Icons.wifi_rounded,
                          )
                        : _StatusChip(
                            key: const ValueKey('offline'),
                            label: 'Offline',
                            color: const Color(0xFFE65100),
                            background: const Color(0xFFFFF3CD),
                            icon: Icons.wifi_off_rounded,
                          ),
                  ),
                  IconButton(
                    tooltip: 'Log out',
                    icon: const Icon(Icons.logout_rounded),
                    onPressed: () {
                      ref.read(authProvider.notifier).logout();
                      context.go('/login');
                    },
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // ── Connectivity banner ────────────────────────────────────────
              const ConnectivityBanner(),
              const SizedBox(height: 20),

              // ── Overview stat cards ────────────────────────────────────────
              Text(
                'Overview',
                style: theme.textTheme.titleSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _StatCard(
                      icon: Icons.people_outline_rounded,
                      label: 'Total Patients',
                      value: patientsAsync.when(
                        data: (n) => '$n',
                        loading: () => '—',
                        error: (_, _) => '?',
                      ),
                      color: colorScheme.primaryContainer,
                      iconColor: colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _StatCard(
                      icon: Icons.today_rounded,
                      label: "Today's Visits",
                      value: todayVisitsAsync.when(
                        data: (n) => '$n',
                        loading: () => '—',
                        error: (_, _) => '?',
                      ),
                      color: colorScheme.secondaryContainer,
                      iconColor: colorScheme.secondary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // ── High-Risk stat card ────────────────────────────────────────
              _StatCard(
                icon: Icons.warning_amber_rounded,
                label: 'High-Risk Patients',
                value: highRiskAsync.when(
                  data: (n) => '$n',
                  loading: () => '—',
                  error: (_, _) => '?',
                ),
                color: highRiskAsync.maybeWhen(
                  data: (n) => n > 0
                      ? colorScheme.errorContainer
                      : colorScheme.surfaceContainerHighest,
                  orElse: () => colorScheme.surfaceContainerHighest,
                ),
                iconColor: highRiskAsync.maybeWhen(
                  data: (n) => n > 0 ? colorScheme.error : colorScheme.outline,
                  orElse: () => colorScheme.outline,
                ),
                subtitle:
                    'BP ≥ 180/120 or sugar ≥ 250 mg/dL (most recent reading)',
              ),
              const SizedBox(height: 12),

              // ── Sync stat cards ────────────────────────────────────────────
              Row(
                children: [
                  Expanded(
                    child: _StatCard(
                      icon: Icons.cloud_off_rounded,
                      label: 'Pending',
                      value: pendingCountAsync.when(
                        data: (n) => '$n',
                        loading: () => '—',
                        error: (_, _) => '?',
                      ),
                      color: colorScheme.tertiaryContainer,
                      iconColor: colorScheme.tertiary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _StatCard(
                      icon: Icons.cloud_done_rounded,
                      label: 'Synced Today',
                      value: syncedTodayAsync.when(
                        data: (n) => '$n',
                        loading: () => '—',
                        error: (_, _) => '?',
                      ),
                      color: colorScheme.secondaryContainer,
                      iconColor: colorScheme.secondary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _StatCard(
                      icon: Icons.error_outline_rounded,
                      label: 'Failed',
                      value: failedCountAsync.when(
                        data: (n) => '$n',
                        loading: () => '—',
                        error: (_, _) => '?',
                      ),
                      color: failedCountAsync.maybeWhen(
                        data: (n) => n > 0
                            ? colorScheme.errorContainer
                            : colorScheme.surfaceContainerHighest,
                        orElse: () => colorScheme.surfaceContainerHighest,
                      ),
                      iconColor: failedCountAsync.maybeWhen(
                        data: (n) =>
                            n > 0 ? colorScheme.error : colorScheme.outline,
                        orElse: () => colorScheme.outline,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // ── Last synced + Sync Now ─────────────────────────────────────
              Row(
                children: [
                  Expanded(
                    child: Text(
                      syncState.isSyncing
                          ? 'Syncing…'
                          : !isOnline
                              ? 'Offline — changes saved locally'
                              : syncAgoLabel(syncState.lastSyncedAt),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Tooltip(
                    message: !isOnline ? 'You are offline' : 'Sync pending data',
                    child: FilledButton.tonalIcon(
                      key: const Key('home_sync_now_btn'),
                      onPressed:
                          (syncState.isSyncing || !isOnline) ? null : _triggerSync,
                      icon: syncState.isSyncing
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Icon(
                              isOnline
                                  ? Icons.sync_rounded
                                  : Icons.cloud_off_rounded,
                              size: 18,
                            ),
                      label: Text(isOnline ? 'Sync Now' : 'Offline'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // ── Sync Issues list ───────────────────────────────────────────
              permanentlyFailedAsync.when(
                data: (failed) {
                  if (failed.isEmpty) return const SizedBox.shrink();
                  return _SyncIssuesSection(entries: failed);
                },
                loading: () => const SizedBox.shrink(),
                error: (_, _) => const SizedBox.shrink(),
              ),

              // ── Actions ────────────────────────────────────────────────────
              Text(
                'Actions',
                style: theme.textTheme.titleSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 12),
              _ActionTile(
                key: const Key('home_register_patient_btn'),
                icon: Icons.person_add_rounded,
                label: 'Register New Patient',
                subtitle: 'Add a new patient to the system',
                color: colorScheme.primary,
                onTap: () => context.push('/patients/new'),
              ),
              const SizedBox(height: 12),
              _ActionTile(
                key: const Key('home_view_patients_btn'),
                icon: Icons.folder_shared_rounded,
                label: 'View Patients',
                subtitle: 'Browse and search patient records',
                color: colorScheme.secondary,
                onTap: () => context.push('/patients'),
              ),

              // ── Debug-only seed buttons ────────────────────────────────────
              if (kDebugMode) ...[
                const SizedBox(height: 24),
                Text(
                  'Debug Tools',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 12),
                _DebugSeedButton(
                  key: const Key('home_load_demo_data_btn'),
                  icon: '🎭',
                  label: 'Load Demo Data',
                  subtitle: '5 demo patients with realistic history',
                  onTap: (ctx, r) => _loadDemoData(ctx, r),
                ),
                const SizedBox(height: 12),
                _DebugSeedButton(
                  key: const Key('home_seed_75_btn'),
                  icon: '🗄',
                  label: 'Seed 75 Patients',
                  subtitle: 'Performance-test dataset (75 patients, ~300 visits)',
                  onTap: (ctx, r) => _seed75Patients(ctx, r),
                ),
              ],
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _loadDemoData(BuildContext ctx, WidgetRef r) async {
    final db = r.read(databaseProvider);
    try {
      await seedDemoData(db);
      if (ctx.mounted) {
        AppSnackbar.showSuccess(ctx, '🎭 Demo data loaded (5 patients)');
      }
    } catch (e) {
      if (ctx.mounted) AppSnackbar.showError(ctx, 'Demo seed failed: $e');
    }
  }

  Future<void> _seed75Patients(BuildContext ctx, WidgetRef r) async {
    final db = r.read(databaseProvider);
    try {
      await seedLargeDataset(db);
      if (ctx.mounted) {
        AppSnackbar.showSuccess(ctx, '🗄 75 patients seeded');
      }
    } catch (e) {
      if (ctx.mounted) AppSnackbar.showError(ctx, 'Large seed failed: $e');
    }
  }
}

// ---------------------------------------------------------------------------
// Providers
// ---------------------------------------------------------------------------

final _totalPatientsProvider = StreamProvider<int>((ref) {
  final db = ref.watch(databaseProvider);
  return db.patientsDao.watchAllPatients().map((list) => list.length);
});

final _todayVisitsCountProvider = StreamProvider<int>((ref) {
  final db = ref.watch(databaseProvider);
  return db.visitsDao.watchTodayVisitsCount();
});

final _highRiskPatientCountProvider = StreamProvider<int>((ref) {
  final db = ref.watch(databaseProvider);
  return db.vitalsDao.watchHighRiskPatientCount();
});

final _pendingSyncCountProvider = StreamProvider<int>((ref) {
  final db = ref.watch(databaseProvider);
  return db.syncQueueDao.watchPendingCount();
});

final _syncedTodayCountProvider = StreamProvider<int>((ref) {
  final db = ref.watch(databaseProvider);
  return db.syncQueueDao.watchSyncedTodayCount();
});

final _failedCountProvider = StreamProvider<int>((ref) {
  final db = ref.watch(databaseProvider);
  return db.syncQueueDao.watchFailedEntries().map((list) => list.length);
});

final _permanentlyFailedProvider =
    StreamProvider<List<SyncQueueData>>((ref) {
  final db = ref.watch(databaseProvider);
  return db.syncQueueDao.watchPermanentlyFailedEntries();
});

// ---------------------------------------------------------------------------
// Sync Issues Section
// ---------------------------------------------------------------------------

class _SyncIssuesSection extends StatelessWidget {
  const _SyncIssuesSection({required this.entries});

  final List<SyncQueueData> entries;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.warning_amber_rounded,
                size: 18, color: colorScheme.error),
            const SizedBox(width: 6),
            Text(
              'Sync Issues (${entries.length})',
              style: theme.textTheme.titleSmall?.copyWith(
                color: colorScheme.error,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ...entries.map(
          (e) => Card(
            margin: const EdgeInsets.only(bottom: 8),
            color: colorScheme.errorContainer,
            child: ListTile(
              dense: true,
              leading: Icon(Icons.sync_problem_rounded,
                  color: colorScheme.error, size: 20),
              title: Text(
                '${e.targetTable} — ${e.operation}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                ),
              ),
              subtitle: Text(
                'Record: ${e.recordId.substring(0, 8)}…  '
                'Retries: ${e.retryCount}',
                style: theme.textTheme.bodySmall,
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Reusable widgets
// ---------------------------------------------------------------------------

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
    required this.iconColor,
    this.subtitle,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;
  final Color iconColor;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: iconColor, size: 22),
          const SizedBox(height: 8),
          Text(
            value,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(
              subtitle!,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontSize: 10,
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.6),
                  ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    super.key,
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: color.withAlpha(30),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: color, size: 24),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded,
                  color: theme.colorScheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Debug seed button
// ---------------------------------------------------------------------------

class _DebugSeedButton extends ConsumerStatefulWidget {
  const _DebugSeedButton({
    super.key,
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.onTap,
  });

  final String icon;
  final String label;
  final String subtitle;
  final Future<void> Function(BuildContext, WidgetRef) onTap;

  @override
  ConsumerState<_DebugSeedButton> createState() => _DebugSeedButtonState();
}

class _DebugSeedButtonState extends ConsumerState<_DebugSeedButton> {
  bool _loading = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: _loading
            ? null
            : () async {
                setState(() => _loading = true);
                try {
                  await widget.onTap(context, ref);
                } finally {
                  if (mounted) setState(() => _loading = false);
                }
              },
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: theme.colorScheme.tertiaryContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: _loading
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(widget.icon,
                        style: const TextStyle(fontSize: 22)),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.label,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      widget.subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Status chip (online / offline indicator in header)
// ---------------------------------------------------------------------------

class _StatusChip extends StatelessWidget {
  const _StatusChip({
    super.key,
    required this.label,
    required this.color,
    required this.background,
    required this.icon,
  });

  final String label;
  final Color color;
  final Color background;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.35), width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 13),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.3,
            ),
          ),
        ],
      ),
    );
  }
}
