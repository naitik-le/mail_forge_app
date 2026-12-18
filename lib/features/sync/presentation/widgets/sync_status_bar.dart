import 'package:flutter/material.dart';

import 'package:mail_forge/core/constants/app_layout.dart';
import 'package:mail_forge/core/utils/date_time_utils.dart';
import 'package:mail_forge/features/inbox/domain/entities/account_sync_state.dart';
import 'package:mail_forge/features/sync/presentation/providers/sync_providers.dart';

/// Compact status bar displaying online/offline state, last sync timestamp,
/// pending offline queue count, and manual sync / retry action.
class SyncStatusBar extends StatelessWidget {
  const SyncStatusBar({
    super.key,
    required this.overview,
    required this.syncStates,
    required this.isRefreshing,
    required this.onSyncNow,
  });

  final SyncOverviewState overview;
  final Map<String, AccountSyncState> syncStates;
  final bool isRefreshing;
  final VoidCallback onSyncNow;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final latestSync = _latestSyncTime(syncStates.values);
    final isOffline = !overview.isOnline;
    final hasQueue = overview.pendingCount > 0;
    final hasConflict = overview.conflictCount > 0 || overview.failedCount > 0;

    final IconData icon;
    final Color tint;
    final String statusText;

    if (isRefreshing || overview.isFlushingQueue) {
      icon = Icons.sync;
      tint = colorScheme.primary;
      statusText = 'Synchronizing...';
    } else if (isOffline) {
      icon = Icons.cloud_off_outlined;
      tint = colorScheme.error;
      statusText = hasQueue
          ? 'Offline • ${overview.pendingCount} pending'
          : 'Offline • Showing cached mail';
    } else if (hasConflict) {
      icon = Icons.warning_amber_rounded;
      tint = colorScheme.error;
      statusText =
          '${overview.conflictCount + overview.failedCount} sync issue(s)';
    } else if (hasQueue) {
      icon = Icons.schedule_send_outlined;
      tint = colorScheme.primary;
      statusText = '${overview.pendingCount} pending operation(s)';
    } else if (latestSync != null) {
      icon = Icons.cloud_done_outlined;
      tint = colorScheme.onSurfaceVariant;
      statusText = 'Synced ${DateTimeUtils.formatRelativeTime(latestSync)}';
    } else {
      return const SizedBox.shrink();
    }

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppLayout.spacingMd,
        vertical: AppLayout.spacingXs,
      ),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppLayout.radiusMd),
        border: Border.all(
          color: (isOffline || hasConflict)
              ? tint.withValues(alpha: 0.4)
              : colorScheme.outlineVariant,
        ),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: tint),
          const SizedBox(width: AppLayout.spacingSm),
          Expanded(
            child: Text(
              statusText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(color: tint),
            ),
          ),
          TextButton(
            onPressed: (isRefreshing || overview.isFlushingQueue)
                ? null
                : onSyncNow,
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            child: Text(hasQueue && overview.isOnline ? 'Retry' : 'Sync'),
          ),
        ],
      ),
    );
  }

  DateTime? _latestSyncTime(Iterable<AccountSyncState> states) {
    DateTime? latest;
    for (final s in states) {
      final t = s.lastSyncedAt;
      if (t != null && (latest == null || t.isAfter(latest))) {
        latest = t;
      }
    }
    return latest;
  }
}
