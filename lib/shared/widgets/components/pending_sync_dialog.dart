import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:medsync/core/sync/sync_provider.dart';

/// Shows a modal dialog prompting the user to sync pending offline data.
///
/// Call [PendingSyncDialog.showIfNeeded] on app resume / first load:
/// it only shows if the device is online AND there are pending records.
class PendingSyncDialog extends ConsumerWidget {
  const PendingSyncDialog({super.key, required this.pendingCount});

  final int pendingCount;

  /// Checks the current state and shows the dialog if appropriate.
  /// Returns without doing anything if offline or no pending records.
  static Future<void> showIfNeeded(BuildContext context, WidgetRef ref) async {
    final isOnline = ref.read(isOnlineProvider);
    if (!isOnline) return;

    final pendingAsync = ref.read(pendingSyncCountProvider);
    final pending = pendingAsync.when(
      data: (n) => n,
      loading: () => 0,
      error: (_, _) => 0,
    );
    if (pending == 0) return;

    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PendingSyncDialog(pendingCount: pending),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final syncState = ref.watch(syncProvider);

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      contentPadding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
      actionsPadding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Icon
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: colorScheme.primaryContainer,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.cloud_upload_rounded,
              color: colorScheme.primary,
              size: 28,
            ),
          ),
          const SizedBox(height: 16),

          // Title
          Text(
            'Unsynced Data Found',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 10),

          // Body
          Text(
            'You have $pendingCount record${pendingCount == 1 ? '' : 's'} '
            'that ${pendingCount == 1 ? 'was' : 'were'} created offline '
            'and ${pendingCount == 1 ? 'has' : 'have'} not yet been synced '
            'to the cloud.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),

          // Progress indicator while syncing
          if (syncState.isSyncing) ...[
            LinearProgressIndicator(
              borderRadius: BorderRadius.circular(4),
              color: colorScheme.primary,
            ),
            const SizedBox(height: 12),
            Text(
              'Syncing\u2026',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
          ],
        ],
      ),
      actions: [
        // Later
        TextButton(
          onPressed: syncState.isSyncing
              ? null
              : () => Navigator.of(context).pop(),
          child: const Text('Later'),
        ),

        // Sync Now
        FilledButton.icon(
          onPressed: syncState.isSyncing
              ? null
              : () async {
                  await ref.read(syncProvider.notifier).sync();
                  if (context.mounted) Navigator.of(context).pop();
                },
          icon: const Icon(Icons.sync_rounded, size: 18),
          label: const Text('Sync Now'),
        ),
      ],
    );
  }
}
