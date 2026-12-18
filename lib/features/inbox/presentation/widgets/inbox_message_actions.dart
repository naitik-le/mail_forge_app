import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:mail_forge/core/constants/app_layout.dart';
import 'package:mail_forge/core/errors/error_message_mapper.dart';
import 'package:mail_forge/core/utils/app_dialogs.dart';
import 'package:mail_forge/core/utils/app_snack_bar.dart';
import 'package:mail_forge/features/accounts/presentation/providers/email_core_providers.dart';
import 'package:mail_forge/features/inbox/domain/entities/cached_email_message.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_bulk_action.dart';
import 'package:mail_forge/features/inbox/presentation/providers/inbox_provider.dart';
import 'package:mail_forge/services/email/models/email_mailbox.dart';

/// Shared bulk-action and folder-move handlers used across Inbox and Search.
abstract final class InboxMessageActions {
  /// Executes [action] on [targets] (or selected messages) with confirmation
  /// and user feedback. Returns the executed [EmailBulkAction] when successful.
  static Future<EmailBulkAction?> executeBulkAction(
    BuildContext context,
    WidgetRef ref,
    EmailBulkAction action, {
    List<CachedEmailMessage>? targets,
  }) async {
    if (action.isDestructive) {
      final count =
          targets?.length ?? ref.read(inboxProvider).selectedMessages.length;
      final confirmed = await AppDialogs.showConfirmation(
        context,
        title: 'Delete Permanently',
        message:
            'Permanently delete $count message${count == 1 ? '' : 's'}? This cannot be undone.',
        confirmLabel: 'Delete Forever',
        isDestructive: true,
      );
      if (!confirmed || !context.mounted) return null;
    }

    try {
      final result = await ref
          .read(inboxProvider.notifier)
          .executeBulkAction(action, targets: targets);
      if (context.mounted && result.succeededCount > 0) {
        AppSnackBar.showSuccess(
          context,
          message:
              result.message ??
              BulkActionConfig.of(
                action.type,
              ).successMessage(result.succeededCount),
        );
      }
      return result.succeededCount > 0 ? action : null;
    } catch (e) {
      if (context.mounted) {
        AppSnackBar.showError(
          context,
          message: ErrorMessageMapper.toUserMessage(
            e,
            fallback: 'Could not complete message action.',
          ),
        );
      }
      return null;
    }
  }

  /// Opens folder picker and moves [targets] (or selected messages) to the
  /// chosen mailbox. Returns the executed move action if completed.
  static Future<EmailBulkAction?> moveToFolder(
    BuildContext context,
    WidgetRef ref, {
    List<CachedEmailMessage>? targets,
  }) async {
    final inboxState = ref.read(inboxProvider);
    final effectiveTargets = targets ?? inboxState.selectedMessages;
    if (effectiveTargets.isEmpty) return null;

    final accountIds = effectiveTargets.map((m) => m.accountId).toSet();
    if (accountIds.length > 1) {
      AppSnackBar.showWarning(
        context,
        message: 'Select messages from a single account to move to a folder.',
      );
      return null;
    }

    final accountId = accountIds.first;
    final mailboxes =
        inboxState.selectedAccountId == accountId &&
            inboxState.mailboxes.isNotEmpty
        ? inboxState.mailboxes
        : await ref.read(inboxRepositoryProvider).getCachedMailboxes(accountId);

    final selectable = mailboxes
        .where(
          (m) =>
              m.isSelectable &&
              m.encodedPath != effectiveTargets.first.mailboxPath,
        )
        .toList(growable: false);

    if (!context.mounted) return null;
    if (selectable.isEmpty) {
      AppSnackBar.showInfo(
        context,
        message: 'No other folders available for this account.',
      );
      return null;
    }

    final chosen = await showDialog<EmailMailbox>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('Move to Folder'),
        children: [
          for (final mailbox in selectable)
            SimpleDialogOption(
              onPressed: () => Navigator.of(dialogContext).pop(mailbox),
              child: Padding(
                padding: EdgeInsets.only(
                  left: (mailbox.depth.clamp(0, 4)) * 12.0,
                ),
                child: Row(
                  children: [
                    const Icon(Icons.folder_outlined, size: 18),
                    const SizedBox(width: AppLayout.spacingSm),
                    Expanded(
                      child: Text(
                        mailbox.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );

    if (chosen == null || !context.mounted) return null;
    return executeBulkAction(
      context,
      ref,
      EmailBulkAction(
        type: EmailBulkActionType.moveToFolder,
        targetMailboxPath: chosen.encodedPath,
      ),
      targets: effectiveTargets,
    );
  }
}
