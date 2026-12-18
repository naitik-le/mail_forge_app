import 'package:flutter/foundation.dart';

import 'package:mail_forge/features/compose/domain/entities/email_attachment.dart';
import 'package:mail_forge/features/compose/domain/entities/email_recipient.dart';

const Object _refUnset = Object();

/// Composition mode distinguishing new messages from replies and forwards.
enum ComposeMode { newMessage, reply, replyAll, forward }

/// Threading and context reference to an original email for Reply/Reply All/Forward.
@immutable
class EmailMessageReference {
  const EmailMessageReference({
    required this.originalAccountId,
    required this.originalMessageKey,
    this.originalMessageId,
    this.inReplyTo,
    this.references = const <String>[],
    this.originalSubject = '',
    this.originalSender,
    this.originalReplyTo = const <EmailRecipient>[],
    this.originalTo = const <EmailRecipient>[],
    this.originalCc = const <EmailRecipient>[],
    this.originalSentAt,
    this.originalPlainText,
    this.originalHtmlBody,
    this.originalAttachments = const <EmailAttachment>[],
  });

  final String originalAccountId;
  final String originalMessageKey;
  final String? originalMessageId;
  final String? inReplyTo;
  final List<String> references;
  final String originalSubject;
  final EmailRecipient? originalSender;
  final List<EmailRecipient> originalReplyTo;
  final List<EmailRecipient> originalTo;
  final List<EmailRecipient> originalCc;
  final DateTime? originalSentAt;
  final String? originalPlainText;
  final String? originalHtmlBody;
  final List<EmailAttachment> originalAttachments;

  EmailMessageReference copyWith({
    String? originalAccountId,
    String? originalMessageKey,
    Object? originalMessageId = _refUnset,
    Object? inReplyTo = _refUnset,
    List<String>? references,
    String? originalSubject,
    Object? originalSender = _refUnset,
    List<EmailRecipient>? originalReplyTo,
    List<EmailRecipient>? originalTo,
    List<EmailRecipient>? originalCc,
    Object? originalSentAt = _refUnset,
    Object? originalPlainText = _refUnset,
    Object? originalHtmlBody = _refUnset,
    List<EmailAttachment>? originalAttachments,
  }) {
    return EmailMessageReference(
      originalAccountId: originalAccountId ?? this.originalAccountId,
      originalMessageKey: originalMessageKey ?? this.originalMessageKey,
      originalMessageId: identical(originalMessageId, _refUnset)
          ? this.originalMessageId
          : originalMessageId as String?,
      inReplyTo: identical(inReplyTo, _refUnset)
          ? this.inReplyTo
          : inReplyTo as String?,
      references: references ?? this.references,
      originalSubject: originalSubject ?? this.originalSubject,
      originalSender: identical(originalSender, _refUnset)
          ? this.originalSender
          : originalSender as EmailRecipient?,
      originalReplyTo: originalReplyTo ?? this.originalReplyTo,
      originalTo: originalTo ?? this.originalTo,
      originalCc: originalCc ?? this.originalCc,
      originalSentAt: identical(originalSentAt, _refUnset)
          ? this.originalSentAt
          : originalSentAt as DateTime?,
      originalPlainText: identical(originalPlainText, _refUnset)
          ? this.originalPlainText
          : originalPlainText as String?,
      originalHtmlBody: identical(originalHtmlBody, _refUnset)
          ? this.originalHtmlBody
          : originalHtmlBody as String?,
      originalAttachments: originalAttachments ?? this.originalAttachments,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'originalAccountId': originalAccountId,
    'originalMessageKey': originalMessageKey,
    if (originalMessageId != null) 'originalMessageId': originalMessageId,
    if (inReplyTo != null) 'inReplyTo': inReplyTo,
    if (references.isNotEmpty) 'references': references,
    'originalSubject': originalSubject,
    if (originalSender != null) 'originalSender': originalSender!.toJson(),
    if (originalTo.isNotEmpty)
      'originalTo': originalTo.map((e) => e.toJson()).toList(),
    if (originalCc.isNotEmpty)
      'originalCc': originalCc.map((e) => e.toJson()).toList(),
    if (originalSentAt != null)
      'originalSentAt': originalSentAt!.toUtc().toIso8601String(),
    if (originalPlainText != null) 'originalPlainText': originalPlainText,
    if (originalHtmlBody != null) 'originalHtmlBody': originalHtmlBody,
  };

  factory EmailMessageReference.fromJson(Map<String, dynamic> json) {
    final sentRaw = json['originalSentAt'] as String?;
    return EmailMessageReference(
      originalAccountId: json['originalAccountId'] as String,
      originalMessageKey: json['originalMessageKey'] as String,
      originalMessageId: json['originalMessageId'] as String?,
      inReplyTo: json['inReplyTo'] as String?,
      references:
          (json['references'] as List<dynamic>?)?.whereType<String>().toList(
            growable: false,
          ) ??
          const <String>[],
      originalSubject: json['originalSubject'] as String? ?? '',
      originalSender: json['originalSender'] is Map<String, dynamic>
          ? EmailRecipient.fromJson(
              json['originalSender'] as Map<String, dynamic>,
            )
          : null,
      originalTo:
          (json['originalTo'] as List<dynamic>?)
              ?.whereType<Map<String, dynamic>>()
              .map(EmailRecipient.fromJson)
              .toList(growable: false) ??
          const <EmailRecipient>[],
      originalCc:
          (json['originalCc'] as List<dynamic>?)
              ?.whereType<Map<String, dynamic>>()
              .map(EmailRecipient.fromJson)
              .toList(growable: false) ??
          const <EmailRecipient>[],
      originalSentAt: sentRaw != null ? DateTime.tryParse(sentRaw) : null,
      originalPlainText: json['originalPlainText'] as String?,
      originalHtmlBody: json['originalHtmlBody'] as String?,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is EmailMessageReference &&
        other.originalAccountId == originalAccountId &&
        other.originalMessageKey == originalMessageKey &&
        other.originalMessageId == originalMessageId &&
        other.inReplyTo == inReplyTo &&
        listEquals(other.references, references) &&
        other.originalSubject == originalSubject &&
        other.originalSender == originalSender &&
        listEquals(other.originalTo, originalTo) &&
        listEquals(other.originalCc, originalCc) &&
        other.originalSentAt == originalSentAt &&
        other.originalPlainText == originalPlainText &&
        other.originalHtmlBody == originalHtmlBody;
  }

  @override
  int get hashCode => Object.hash(
    originalAccountId,
    originalMessageKey,
    originalMessageId,
    inReplyTo,
    Object.hashAll(references),
    originalSubject,
    originalSender,
    Object.hashAll(originalTo),
    Object.hashAll(originalCc),
    originalSentAt,
    originalPlainText,
    originalHtmlBody,
  );
}
