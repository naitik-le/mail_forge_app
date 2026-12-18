import 'package:flutter/foundation.dart';

import 'package:mail_forge/services/email/models/email_message.dart';

/// Outgoing attachment payload for MIME message generation.
///
/// Supports [filePath] for file-backed attachments (avoiding unnecessary
/// upfront memory copies) as well as in-memory [bytes].
@immutable
class EmailOutgoingAttachment {
  const EmailOutgoingAttachment({
    required this.fileName,
    required this.mimeType,
    this.bytes,
    this.filePath,
  }) : assert(
         bytes != null || filePath != null,
         'Attachment must provide either bytes or a filePath.',
       );

  final String fileName;
  final String mimeType;
  final Uint8List? bytes;
  final String? filePath;
}

/// Provider-independent request for composing and sending an email via SMTP.
@immutable
class EmailSendRequest {
  const EmailSendRequest({
    required this.from,
    required this.to,
    this.cc = const <EmailParticipant>[],
    this.bcc = const <EmailParticipant>[],
    required this.subject,
    this.plainTextBody,
    this.htmlBody,
    this.attachments = const <EmailOutgoingAttachment>[],
    this.inReplyTo,
    this.references = const <String>[],
    this.messageId,
  });

  final EmailParticipant from;
  final List<EmailParticipant> to;
  final List<EmailParticipant> cc;
  final List<EmailParticipant> bcc;
  final String subject;
  final String? plainTextBody;
  final String? htmlBody;
  final List<EmailOutgoingAttachment> attachments;
  final String? inReplyTo;
  final List<String> references;
  final String? messageId;
}
