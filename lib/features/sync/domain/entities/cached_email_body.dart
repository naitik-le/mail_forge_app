import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'package:mail_forge/services/email/models/email_message.dart';

/// Offline-cached full message body and attachment metadata for a single message.
@immutable
class CachedEmailBody {
  const CachedEmailBody({
    required this.accountId,
    required this.mailboxPath,
    required this.messageKey,
    this.plainTextBody,
    this.htmlBody,
    this.attachments = const <EmailAttachmentMeta>[],
    required this.cachedAt,
  });

  final String accountId;
  final String mailboxPath;
  final String messageKey;
  final String? plainTextBody;
  final String? htmlBody;
  final List<EmailAttachmentMeta> attachments;
  final DateTime cachedAt;

  bool get hasBody =>
      (plainTextBody != null && plainTextBody!.trim().isNotEmpty) ||
      (htmlBody != null && htmlBody!.trim().isNotEmpty);

  CachedEmailBody copyWith({
    String? plainTextBody,
    bool clearPlainTextBody = false,
    String? htmlBody,
    bool clearHtmlBody = false,
    List<EmailAttachmentMeta>? attachments,
    DateTime? cachedAt,
  }) {
    return CachedEmailBody(
      accountId: accountId,
      mailboxPath: mailboxPath,
      messageKey: messageKey,
      plainTextBody: clearPlainTextBody
          ? null
          : (plainTextBody ?? this.plainTextBody),
      htmlBody: clearHtmlBody ? null : (htmlBody ?? this.htmlBody),
      attachments: attachments ?? this.attachments,
      cachedAt: cachedAt ?? this.cachedAt,
    );
  }

  static String encodeAttachments(List<EmailAttachmentMeta> items) {
    return jsonEncode(
      items
          .map(
            (a) => <String, Object?>{
              'fileName': a.fileName,
              'mimeType': a.mimeType,
              'sizeBytes': a.sizeBytes,
              'contentId': a.contentId,
              'isInline': a.isInline,
              if (a.bytes != null && a.bytes!.isNotEmpty) 'bytesBase64': base64Encode(a.bytes!),
            },
          )
          .toList(growable: false),
    );
  }

  static List<EmailAttachmentMeta> decodeAttachments(String raw) {
    if (raw.trim().isEmpty) return const <EmailAttachmentMeta>[];
    final decoded = jsonDecode(raw);
    if (decoded is! List) return const <EmailAttachmentMeta>[];
    return decoded
        .whereType<Map>()
        .map((rawMap) {
          final m = rawMap.map((k, v) => MapEntry(k.toString(), v));
          Uint8List? bytes;
          final b64 = m['bytesBase64'] as String?;
          if (b64 != null && b64.isNotEmpty) {
            try {
              bytes = base64Decode(b64);
            } catch (_) {}
          }
          return EmailAttachmentMeta(
            fileName: m['fileName'] as String? ?? 'attachment',
            mimeType: m['mimeType'] as String? ?? 'application/octet-stream',
            sizeBytes: (m['sizeBytes'] as num?)?.toInt(),
            contentId: m['contentId'] as String?,
            isInline: m['isInline'] as bool? ?? false,
            bytes: bytes,
          );
        })
        .toList(growable: false);
  }
}
