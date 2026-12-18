import 'package:flutter/foundation.dart';

import 'package:mail_forge/features/compose/domain/entities/email_attachment.dart';
import 'package:mail_forge/features/compose/domain/entities/email_message_reference.dart';
import 'package:mail_forge/features/compose/domain/entities/email_recipient.dart';

const Object _draftUnset = Object();

/// Immutable email draft entity isolated by [accountId].
///
/// Never stores passwords, OAuth tokens, or authentication headers.
@immutable
class EmailDraft {
  const EmailDraft({
    required this.id,
    required this.accountId,
    this.mode = ComposeMode.newMessage,
    this.to = const <EmailRecipient>[],
    this.cc = const <EmailRecipient>[],
    this.bcc = const <EmailRecipient>[],
    this.subject = '',
    this.plainTextBody = '',
    this.htmlBody,
    this.isHtmlEnabled = false,
    this.attachments = const <EmailAttachment>[],
    this.reference,
    this.includeQuotedMessage = true,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String accountId;
  final ComposeMode mode;
  final List<EmailRecipient> to;
  final List<EmailRecipient> cc;
  final List<EmailRecipient> bcc;
  final String subject;
  final String plainTextBody;
  final String? htmlBody;
  final bool isHtmlEnabled;
  final List<EmailAttachment> attachments;
  final EmailMessageReference? reference;
  final bool includeQuotedMessage;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get hasContent =>
      to.isNotEmpty ||
      cc.isNotEmpty ||
      bcc.isNotEmpty ||
      subject.trim().isNotEmpty ||
      plainTextBody.trim().isNotEmpty ||
      (htmlBody != null && htmlBody!.trim().isNotEmpty) ||
      attachments.isNotEmpty;

  EmailDraft copyWith({
    String? id,
    String? accountId,
    ComposeMode? mode,
    List<EmailRecipient>? to,
    List<EmailRecipient>? cc,
    List<EmailRecipient>? bcc,
    String? subject,
    String? plainTextBody,
    Object? htmlBody = _draftUnset,
    bool? isHtmlEnabled,
    List<EmailAttachment>? attachments,
    Object? reference = _draftUnset,
    bool? includeQuotedMessage,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return EmailDraft(
      id: id ?? this.id,
      accountId: accountId ?? this.accountId,
      mode: mode ?? this.mode,
      to: to ?? this.to,
      cc: cc ?? this.cc,
      bcc: bcc ?? this.bcc,
      subject: subject ?? this.subject,
      plainTextBody: plainTextBody ?? this.plainTextBody,
      htmlBody: identical(htmlBody, _draftUnset)
          ? this.htmlBody
          : htmlBody as String?,
      isHtmlEnabled: isHtmlEnabled ?? this.isHtmlEnabled,
      attachments: attachments ?? this.attachments,
      reference: identical(reference, _draftUnset)
          ? this.reference
          : reference as EmailMessageReference?,
      includeQuotedMessage: includeQuotedMessage ?? this.includeQuotedMessage,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'accountId': accountId,
    'mode': mode.name,
    'to': to.map((e) => e.toJson()).toList(),
    'cc': cc.map((e) => e.toJson()).toList(),
    'bcc': bcc.map((e) => e.toJson()).toList(),
    'subject': subject,
    'plainTextBody': plainTextBody,
    if (htmlBody != null) 'htmlBody': htmlBody,
    'isHtmlEnabled': isHtmlEnabled,
    'attachments': attachments.map((e) => e.toJson()).toList(),
    if (reference != null) 'reference': reference!.toJson(),
    'includeQuotedMessage': includeQuotedMessage,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
  };

  factory EmailDraft.fromJson(Map<String, dynamic> json) {
    return EmailDraft(
      id: json['id'] as String,
      accountId: json['accountId'] as String,
      mode: ComposeMode.values.firstWhere(
        (m) => m.name == json['mode'],
        orElse: () => ComposeMode.newMessage,
      ),
      to:
          (json['to'] as List<dynamic>?)
              ?.whereType<Map<String, dynamic>>()
              .map(EmailRecipient.fromJson)
              .toList(growable: false) ??
          const <EmailRecipient>[],
      cc:
          (json['cc'] as List<dynamic>?)
              ?.whereType<Map<String, dynamic>>()
              .map(EmailRecipient.fromJson)
              .toList(growable: false) ??
          const <EmailRecipient>[],
      bcc:
          (json['bcc'] as List<dynamic>?)
              ?.whereType<Map<String, dynamic>>()
              .map(EmailRecipient.fromJson)
              .toList(growable: false) ??
          const <EmailRecipient>[],
      subject: json['subject'] as String? ?? '',
      plainTextBody: json['plainTextBody'] as String? ?? '',
      htmlBody: json['htmlBody'] as String?,
      isHtmlEnabled: json['isHtmlEnabled'] as bool? ?? false,
      attachments:
          (json['attachments'] as List<dynamic>?)
              ?.whereType<Map<String, dynamic>>()
              .map(EmailAttachment.fromJson)
              .toList(growable: false) ??
          const <EmailAttachment>[],
      reference: json['reference'] is Map<String, dynamic>
          ? EmailMessageReference.fromJson(
              json['reference'] as Map<String, dynamic>,
            )
          : null,
      includeQuotedMessage: json['includeQuotedMessage'] as bool? ?? true,
      createdAt: DateTime.parse(json['createdAt'] as String),
      updatedAt: DateTime.parse(json['updatedAt'] as String),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is EmailDraft &&
        other.id == id &&
        other.accountId == accountId &&
        other.mode == mode &&
        listEquals(other.to, to) &&
        listEquals(other.cc, cc) &&
        listEquals(other.bcc, bcc) &&
        other.subject == subject &&
        other.plainTextBody == plainTextBody &&
        other.htmlBody == htmlBody &&
        other.isHtmlEnabled == isHtmlEnabled &&
        listEquals(other.attachments, attachments) &&
        other.reference == reference &&
        other.includeQuotedMessage == includeQuotedMessage &&
        other.createdAt == createdAt &&
        other.updatedAt == updatedAt;
  }

  @override
  int get hashCode => Object.hash(
    id,
    accountId,
    mode,
    Object.hashAll(to),
    Object.hashAll(cc),
    Object.hashAll(bcc),
    subject,
    plainTextBody,
    htmlBody,
    isHtmlEnabled,
    Object.hashAll(attachments),
    reference,
    includeQuotedMessage,
    createdAt,
    updatedAt,
  );
}
