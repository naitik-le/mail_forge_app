import 'package:flutter/foundation.dart';

/// Email participant (sender or recipient).
@immutable
class EmailParticipant {
  const EmailParticipant({required this.emailAddress, this.displayName});

  final String emailAddress;
  final String? displayName;

  /// Formats participant as `"Display Name <email>"` or `"email"`.
  String get formatted {
    final name = displayName?.trim();
    if (name != null && name.isNotEmpty && name.toLowerCase() != emailAddress.trim().toLowerCase()) {
      return '$name <$emailAddress>';
    }
    return emailAddress;
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'emailAddress': emailAddress,
    if (displayName != null && displayName!.trim().isNotEmpty) 'displayName': displayName!.trim(),
  };

  factory EmailParticipant.fromJson(Map<String, Object?> json) {
    return EmailParticipant(
      emailAddress: (json['emailAddress'] as String? ?? '').trim(),
      displayName: (json['displayName'] as String?)?.trim(),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is EmailParticipant && other.emailAddress == emailAddress && other.displayName == displayName;
  }

  @override
  int get hashCode => Object.hash(emailAddress, displayName);
}

/// Metadata (and optional decoded bytes) for an attachment parsed from a MIME message.
@immutable
class EmailAttachmentMeta {
  const EmailAttachmentMeta({
    required this.fileName,
    required this.mimeType,
    this.sizeBytes,
    this.contentId,
    this.isInline = false,
    this.bytes,
  });

  final String fileName;
  final String mimeType;
  final int? sizeBytes;
  final String? contentId;
  final bool isInline;
  final Uint8List? bytes;

  bool get isImage => mimeType.toLowerCase().startsWith('image/');
}

/// Provider-independent email message model supporting HTML, plain-text, and attachments.
@immutable
class EmailMessage {
  const EmailMessage({
    required this.sequenceId,
    this.uid,
    this.subject = '',
    this.from = const <EmailParticipant>[],
    this.to = const <EmailParticipant>[],
    this.cc = const <EmailParticipant>[],
    this.bcc = const <EmailParticipant>[],
    this.replyTo = const <EmailParticipant>[],
    this.sentAt,
    this.isRead = false,
    this.isFlagged = false,
    this.plainTextBody,
    this.htmlBody,
    this.attachments = const <EmailAttachmentMeta>[],
    this.messageId,
    this.inReplyTo,
    this.references = const <String>[],
  });

  final int sequenceId;
  final int? uid;
  final String subject;
  final List<EmailParticipant> from;
  final List<EmailParticipant> to;
  final List<EmailParticipant> cc;
  final List<EmailParticipant> bcc;
  final List<EmailParticipant> replyTo;
  final DateTime? sentAt;
  final bool isRead;
  final bool isFlagged;
  final String? plainTextBody;
  final String? htmlBody;
  final List<EmailAttachmentMeta> attachments;
  final String? messageId;
  final String? inReplyTo;
  final List<String> references;

  bool get hasAttachments => attachments.isNotEmpty;
}
