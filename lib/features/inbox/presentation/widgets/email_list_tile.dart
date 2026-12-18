import 'package:flutter/material.dart';

import 'package:mail_forge/core/constants/app_layout.dart';
import 'package:mail_forge/core/utils/date_time_utils.dart';
import 'package:mail_forge/features/inbox/domain/entities/cached_email_message.dart';
import 'package:mail_forge/shared/widgets/custom_loader.dart';

/// Original MailForge email list item supporting Unified Inbox account badges,
/// read/unread indicators, star toggles, and attachment indicators.
class EmailTile extends StatelessWidget {
  const EmailTile({
    super.key,
    required this.message,
    required this.showAccountBadge,
    required this.onTap,
    required this.onToggleStar,
    this.onLongPress,
    this.isSelected = false,
    this.isSelectionMode = false,
    this.isStarLoading = false,
    this.threadCount = 1,
    this.participantsLabel,
    this.isUnreadOverride,
    this.isStarredOverride,
    this.hasAttachmentsOverride,
  });

  final CachedEmailMessage message;
  final bool showAccountBadge;
  final VoidCallback onTap;
  final VoidCallback onToggleStar;
  final VoidCallback? onLongPress;
  final bool isSelected;
  final bool isSelectionMode;
  final bool isStarLoading;
  final int threadCount;
  final String? participantsLabel;
  final bool? isUnreadOverride;
  final bool? isStarredOverride;
  final bool? hasAttachmentsOverride;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isUnread = isUnreadOverride ?? !message.isRead;
    final isStarred = isStarredOverride ?? message.isStarred;
    final hasAttachments = hasAttachmentsOverride ?? message.hasAttachments;
    final senderText = (participantsLabel != null && participantsLabel!.isNotEmpty) ? participantsLabel! : message.displaySender;
    final initial = _senderInitial(message.displaySender);

    return Material(
      color: isSelected
          ? colorScheme.primaryContainer.withValues(alpha: 0.35)
          : (isUnread ? colorScheme.primaryContainer.withValues(alpha: 0.14) : colorScheme.surface),
      borderRadius: BorderRadius.circular(AppLayout.radiusMd),
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(AppLayout.radiusMd),
        child: Container(
          padding: const EdgeInsets.all(AppLayout.spacingMd),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppLayout.radiusMd),
            border: Border.all(
              color: isSelected ? colorScheme.primary : (isUnread ? colorScheme.primary.withValues(alpha: 0.35) : colorScheme.outline),
              width: isSelected ? 1.5 : 1.0,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: isSelected ? colorScheme.primary : (isUnread ? colorScheme.primary : colorScheme.surfaceContainerHighest),
                foregroundColor: isSelected || isUnread ? colorScheme.onPrimary : colorScheme.onSurfaceVariant,
                child: isSelected
                    ? const Icon(Icons.check, size: 20)
                    : Text(
                        initial,
                        style: theme.textTheme.titleMedium?.copyWith(color: isUnread ? colorScheme.onPrimary : colorScheme.onSurfaceVariant),
                      ),
              ),
              const SizedBox(width: AppLayout.spacingMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  senderText,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: isUnread ? FontWeight.w700 : FontWeight.w500),
                                ),
                              ),
                              if (threadCount > 1) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: isUnread ? colorScheme.primary.withValues(alpha: 0.16) : colorScheme.surfaceContainerHighest,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    '$threadCount',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: isUnread ? colorScheme.primary : colorScheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (message.receivedAt != null) ...[
                          const SizedBox(width: AppLayout.spacingSm),
                          Text(
                            DateTimeUtils.formatMessageTimestamp(message.receivedAt!),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: isUnread ? colorScheme.primary : colorScheme.onSurfaceVariant,
                              fontWeight: isUnread ? FontWeight.w600 : FontWeight.w400,
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (message.senderEmail != null &&
                        message.senderEmail!.trim().isNotEmpty &&
                        message.senderEmail!.trim().toLowerCase() != message.displaySender.toLowerCase()) ...[
                      const SizedBox(height: 1),
                      Text(
                        message.senderEmail!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(color: colorScheme.onSurfaceVariant),
                      ),
                    ],
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Text(
                            message.subject,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurface,
                              fontWeight: isUnread ? FontWeight.w600 : FontWeight.w400,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppLayout.spacingXs),
                        IconButton(
                          onPressed: isStarLoading ? null : onToggleStar,
                          tooltip: isStarLoading
                              ? 'Updating star'
                              : (isStarred ? 'Unstar' : 'Star'),
                          icon: isStarLoading
                              ? CustomLoader.inline(
                                  size: 18,
                                  color: Colors.amber.shade600,
                                )
                              : Icon(
                                  isStarred ? Icons.star : Icons.star_border,
                                  color: isStarred
                                      ? Colors.amber.shade600
                                      : colorScheme.onSurfaceVariant,
                                  size: 20,
                                ),
                        ),
                      ],
                    ),
                    // if (message.preview.isNotEmpty) ...[
                    //   const SizedBox(height: 2),
                    //   Text(message.preview, maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodyMedium),
                    // ],
                    if (hasAttachments) ...[
                      const SizedBox(height: AppLayout.spacingSm),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: colorScheme.onSurfaceVariant.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.attach_file, size: 16, color: colorScheme.onSurfaceVariant),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                message.attachmentNamesText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelSmall?.copyWith(color: colorScheme.onSurfaceVariant),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    // if (showAccountBadge) ...[
                    //   const SizedBox(height: AppLayout.spacingSm),
                    //
                    //   Container(
                    //     padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    //     decoration: BoxDecoration(color: colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(999)),
                    //     child: Text(
                    //       message.accountEmail,
                    //       maxLines: 1,
                    //       overflow: TextOverflow.ellipsis,
                    //       style: theme.textTheme.labelSmall?.copyWith(color: colorScheme.onSurfaceVariant),
                    //     ),
                    //   ),
                    // ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _senderInitial(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '?';
    return trimmed[0].toUpperCase();
  }
}
