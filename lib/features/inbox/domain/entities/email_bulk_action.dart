import 'package:flutter/foundation.dart';

import 'package:mail_forge/services/email/models/email_mailbox.dart';

/// Supported single and bulk message management actions.
enum EmailBulkActionType {
  markRead,
  markUnread,
  star,
  unstar,
  archive,
  moveToFolder,
  moveToTrash,
  restoreFromTrash,
  moveToSpam,
  markNotSpam,
  deletePermanently,
}

/// Metadata descriptor for each [EmailBulkActionType].
@immutable
class BulkActionConfig {
  const BulkActionConfig({
    required this.type,
    required this.successVerb,
    this.targetRole,
    this.isDestructive = false,
  });

  final EmailBulkActionType type;
  final String successVerb;
  final MailboxRole? targetRole;
  final bool isDestructive;

  String successMessage(int count) {
    final suffix = count == 1 ? 'message' : '$count messages';
    return '$successVerb $suffix.'.replaceFirst('  ', ' ');
  }

  static const Map<EmailBulkActionType, BulkActionConfig> _registry =
      <EmailBulkActionType, BulkActionConfig>{
        EmailBulkActionType.markRead: BulkActionConfig(
          type: EmailBulkActionType.markRead,
          successVerb: 'Marked as read:',
        ),
        EmailBulkActionType.markUnread: BulkActionConfig(
          type: EmailBulkActionType.markUnread,
          successVerb: 'Marked as unread:',
        ),
        EmailBulkActionType.star: BulkActionConfig(
          type: EmailBulkActionType.star,
          successVerb: 'Starred',
        ),
        EmailBulkActionType.unstar: BulkActionConfig(
          type: EmailBulkActionType.unstar,
          successVerb: 'Unstarred',
        ),
        EmailBulkActionType.archive: BulkActionConfig(
          type: EmailBulkActionType.archive,
          successVerb: 'Archived',
          targetRole: MailboxRole.archive,
        ),
        EmailBulkActionType.moveToFolder: BulkActionConfig(
          type: EmailBulkActionType.moveToFolder,
          successVerb: 'Moved',
        ),
        EmailBulkActionType.moveToTrash: BulkActionConfig(
          type: EmailBulkActionType.moveToTrash,
          successVerb: 'Moved to Trash:',
          targetRole: MailboxRole.trash,
        ),
        EmailBulkActionType.restoreFromTrash: BulkActionConfig(
          type: EmailBulkActionType.restoreFromTrash,
          successVerb: 'Restored to Inbox:',
          targetRole: MailboxRole.inbox,
        ),
        EmailBulkActionType.moveToSpam: BulkActionConfig(
          type: EmailBulkActionType.moveToSpam,
          successVerb: 'Moved to Spam:',
          targetRole: MailboxRole.junk,
        ),
        EmailBulkActionType.markNotSpam: BulkActionConfig(
          type: EmailBulkActionType.markNotSpam,
          successVerb: 'Marked as Not Spam:',
          targetRole: MailboxRole.inbox,
        ),
        EmailBulkActionType.deletePermanently: BulkActionConfig(
          type: EmailBulkActionType.deletePermanently,
          successVerb: 'Permanently deleted',
          isDestructive: true,
        ),
      };

  static BulkActionConfig of(EmailBulkActionType type) => _registry[type]!;
}

/// Immutable bulk or single-message action descriptor.
@immutable
class EmailBulkAction {
  const EmailBulkAction({
    required this.type,
    this.targetMailboxPath,
  });

  final EmailBulkActionType type;
  final String? targetMailboxPath;

  bool get isDestructive => BulkActionConfig.of(type).isDestructive;

  EmailBulkAction copyWith({
    EmailBulkActionType? type,
    String? targetMailboxPath,
    bool clearTargetMailboxPath = false,
  }) {
    return EmailBulkAction(
      type: type ?? this.type,
      targetMailboxPath: clearTargetMailboxPath
          ? null
          : (targetMailboxPath ?? this.targetMailboxPath),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is EmailBulkAction &&
        other.type == type &&
        other.targetMailboxPath == targetMailboxPath;
  }

  @override
  int get hashCode => Object.hash(type, targetMailboxPath);
}

/// Outcome summary for folder/message operations.
@immutable
class EmailFolderOperationResult {
  const EmailFolderOperationResult({
    required this.succeededCount,
    this.failedCount = 0,
    this.targetMailboxPath,
    this.message,
  });

  final int succeededCount;
  final int failedCount;
  final String? targetMailboxPath;
  final String? message;
}
