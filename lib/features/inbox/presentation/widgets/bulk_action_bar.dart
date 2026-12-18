import 'package:flutter/material.dart';

import 'package:mail_forge/core/constants/app_layout.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_bulk_action.dart';
import 'package:mail_forge/services/email/models/email_mailbox.dart';

/// Contextual bulk action bar shown when one or more messages are selected.
class BulkActionBar extends StatelessWidget {
  const BulkActionBar({
    super.key,
    required this.selectedCount,
    required this.activeRole,
    required this.isBusy,
    required this.onSelectAll,
    required this.onClearSelection,
    required this.onAction,
    required this.onMoveToFolder,
  });

  final int selectedCount;
  final MailboxRole activeRole;
  final bool isBusy;
  final VoidCallback onSelectAll;
  final VoidCallback onClearSelection;
  final ValueChanged<EmailBulkAction> onAction;
  final VoidCallback onMoveToFolder;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isInJunk = activeRole == MailboxRole.junk;
    final isInTrash = activeRole == MailboxRole.trash;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppLayout.spacingSm,
        vertical: AppLayout.spacingXs,
      ),
      decoration: BoxDecoration(
        color: colorScheme.primaryContainer.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(AppLayout.radiusMd),
        border: Border.all(color: colorScheme.primary.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                onPressed: isBusy ? null : onClearSelection,
                icon: const Icon(Icons.close),
                tooltip: 'Clear selection',
              ),
              Expanded(
                child: Text(
                  '$selectedCount selected',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              TextButton(
                onPressed: isBusy ? null : onSelectAll,
                child: const Text('Select all'),
              ),
            ],
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                if (!isInTrash)
                  _BulkActionChip(
                    icon: Icons.archive_outlined,
                    label: 'Archive',
                    onPressed: isBusy
                        ? null
                        : () => onAction(
                            const EmailBulkAction(
                              type: EmailBulkActionType.archive,
                            ),
                          ),
                  ),
                if (isInJunk)
                  _BulkActionChip(
                    icon: Icons.mark_email_read_outlined,
                    label: 'Not Spam',
                    onPressed: isBusy
                        ? null
                        : () => onAction(
                            const EmailBulkAction(
                              type: EmailBulkActionType.markNotSpam,
                            ),
                          ),
                  )
                else if (!isInTrash)
                  _BulkActionChip(
                    icon: Icons.report_gmailerrorred_outlined,
                    label: 'Spam',
                    onPressed: isBusy
                        ? null
                        : () => onAction(
                            const EmailBulkAction(
                              type: EmailBulkActionType.moveToSpam,
                            ),
                          ),
                  ),
                if (isInTrash) ...[
                  _BulkActionChip(
                    icon: Icons.restore_from_trash_outlined,
                    label: 'Restore',
                    onPressed: isBusy
                        ? null
                        : () => onAction(
                            const EmailBulkAction(
                              type: EmailBulkActionType.restoreFromTrash,
                            ),
                          ),
                  ),
                  _BulkActionChip(
                    icon: Icons.delete_forever_outlined,
                    label: 'Delete Forever',
                    isDestructive: true,
                    onPressed: isBusy
                        ? null
                        : () => onAction(
                            const EmailBulkAction(
                              type: EmailBulkActionType.deletePermanently,
                            ),
                          ),
                  ),
                ] else ...[
                  _BulkActionChip(
                    icon: Icons.delete_outline,
                    label: 'Trash',
                    onPressed: isBusy
                        ? null
                        : () => onAction(
                            const EmailBulkAction(
                              type: EmailBulkActionType.moveToTrash,
                            ),
                          ),
                  ),
                  if (isInJunk)
                    _BulkActionChip(
                      icon: Icons.delete_forever_outlined,
                      label: 'Delete Forever',
                      isDestructive: true,
                      onPressed: isBusy
                          ? null
                          : () => onAction(
                              const EmailBulkAction(
                                type: EmailBulkActionType.deletePermanently,
                              ),
                            ),
                    ),
                ],
                _BulkActionChip(
                  icon: Icons.drive_file_move_outlined,
                  label: 'Move',
                  onPressed: isBusy ? null : onMoveToFolder,
                ),
                _BulkActionChip(
                  icon: Icons.mark_email_read_outlined,
                  label: 'Read',
                  onPressed: isBusy
                      ? null
                      : () => onAction(
                          const EmailBulkAction(
                            type: EmailBulkActionType.markRead,
                          ),
                        ),
                ),
                _BulkActionChip(
                  icon: Icons.mark_email_unread_outlined,
                  label: 'Unread',
                  onPressed: isBusy
                      ? null
                      : () => onAction(
                          const EmailBulkAction(
                            type: EmailBulkActionType.markUnread,
                          ),
                        ),
                ),
                _BulkActionChip(
                  icon: Icons.star_outline,
                  label: 'Star',
                  onPressed: isBusy
                      ? null
                      : () => onAction(
                          const EmailBulkAction(type: EmailBulkActionType.star),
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

class _BulkActionChip extends StatelessWidget {
  const _BulkActionChip({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.isDestructive = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool isDestructive;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(right: AppLayout.spacingXs),
      child: ActionChip(
        avatar: Icon(
          icon,
          size: 18,
          color: isDestructive ? colorScheme.error : colorScheme.primary,
        ),
        label: Text(
          label,
          style: isDestructive ? TextStyle(color: colorScheme.error) : null,
        ),
        onPressed: onPressed,
      ),
    );
  }
}
