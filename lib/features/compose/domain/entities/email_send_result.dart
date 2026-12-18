import 'package:flutter/foundation.dart';

/// Result returned after a successful SMTP send operation.
@immutable
class EmailSendResult {
  const EmailSendResult({
    required this.accountId,
    required this.messageId,
    required this.sentAt,
    required this.recipientCount,
  });

  final String accountId;
  final String messageId;
  final DateTime sentAt;
  final int recipientCount;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is EmailSendResult &&
        other.accountId == accountId &&
        other.messageId == messageId &&
        other.sentAt == sentAt &&
        other.recipientCount == recipientCount;
  }

  @override
  int get hashCode => Object.hash(accountId, messageId, sentAt, recipientCount);
}
