import 'package:flutter/foundation.dart';

import 'package:mail_forge/services/email/models/email_message.dart';

/// Cached, account-isolated email metadata and plain-text preview.
///
/// Composite identity (`accountId`, `mailboxPath`, `messageKey`) ensures
/// messages from different accounts can never collide or mix.
@immutable
class CachedEmailMessage {
  const CachedEmailMessage({
    required this.accountId,
    required this.accountEmail,
    required this.accountDisplayName,
    required this.mailboxPath,
    required this.messageKey,
    required this.sequenceId,
    this.uid,
    required this.subject,
    this.senderName,
    this.senderEmail,
    required this.preview,
    this.receivedAt,
    required this.isRead,
    required this.isStarred,
    required this.hasAttachments,
    this.recipientsText = '',
    this.attachmentNamesText = '',
    this.messageId,
    this.inReplyTo,
    this.references = const <String>[],
    this.to = const <EmailParticipant>[],
    this.cc = const <EmailParticipant>[],
    this.bcc = const <EmailParticipant>[],
    this.replyTo = const <EmailParticipant>[],
  });

  final String accountId;
  final String accountEmail;
  final String accountDisplayName;
  final String mailboxPath;
  final String messageKey;
  final int sequenceId;
  final int? uid;
  final String subject;
  final String? senderName;
  final String? senderEmail;
  final String preview;
  final DateTime? receivedAt;
  final bool isRead;
  final bool isStarred;
  final bool hasAttachments;
  final String recipientsText;
  final String attachmentNamesText;
  final String? messageId;
  final String? inReplyTo;
  final List<String> references;
  final List<EmailParticipant> to;
  final List<EmailParticipant> cc;
  final List<EmailParticipant> bcc;
  final List<EmailParticipant> replyTo;

  /// Globally unique key used for deduplication across Unified Inbox views.
  String get globalUniqueKey => '$accountId::$mailboxPath::$messageKey';

  /// Best available sender label, falling back to `Unknown sender` only for display.
  String get displaySender {
    final name = senderName?.trim();
    if (name != null && name.isNotEmpty) return name;
    final email = senderEmail?.trim();
    if (email != null && email.isNotEmpty) return email;
    return 'Unknown sender';
  }

  CachedEmailMessage copyWith({
    String? mailboxPath,
    int? sequenceId,
    int? uid,
    bool clearUid = false,
    bool? isRead,
    bool? isStarred,
  }) {
    return CachedEmailMessage(
      accountId: accountId,
      accountEmail: accountEmail,
      accountDisplayName: accountDisplayName,
      mailboxPath: mailboxPath ?? this.mailboxPath,
      messageKey: messageKey,
      sequenceId: sequenceId ?? this.sequenceId,
      uid: clearUid ? null : (uid ?? this.uid),
      subject: subject,
      senderName: senderName,
      senderEmail: senderEmail,
      preview: preview,
      receivedAt: receivedAt,
      isRead: isRead ?? this.isRead,
      isStarred: isStarred ?? this.isStarred,
      hasAttachments: hasAttachments,
      recipientsText: recipientsText,
      attachmentNamesText: attachmentNamesText,
      messageId: messageId,
      inReplyTo: inReplyTo,
      references: references,
      to: to,
      cc: cc,
      bcc: bcc,
      replyTo: replyTo,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is CachedEmailMessage &&
        other.accountId == accountId &&
        other.mailboxPath == mailboxPath &&
        other.messageKey == messageKey &&
        other.sequenceId == sequenceId &&
        other.uid == uid &&
        other.subject == subject &&
        other.senderName == senderName &&
        other.senderEmail == senderEmail &&
        other.preview == preview &&
        other.receivedAt == receivedAt &&
        other.isRead == isRead &&
        other.isStarred == isStarred &&
        other.hasAttachments == hasAttachments &&
        other.recipientsText == recipientsText &&
        other.attachmentNamesText == attachmentNamesText &&
        other.messageId == messageId &&
        other.inReplyTo == inReplyTo &&
        listEquals(other.references, references) &&
        listEquals(other.to, to) &&
        listEquals(other.cc, cc) &&
        listEquals(other.bcc, bcc) &&
        listEquals(other.replyTo, replyTo);
  }

  @override
  int get hashCode => Object.hashAll([
    accountId,
    mailboxPath,
    messageKey,
    sequenceId,
    uid,
    subject,
    senderName,
    senderEmail,
    preview,
    receivedAt,
    isRead,
    isStarred,
    hasAttachments,
    recipientsText,
    attachmentNamesText,
    messageId,
    inReplyTo,
    Object.hashAll(references),
    Object.hashAll(to),
    Object.hashAll(cc),
    Object.hashAll(bcc),
    Object.hashAll(replyTo),
  ]);
}
