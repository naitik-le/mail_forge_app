import 'package:flutter/foundation.dart';

/// Strategy applied when a local pending operation conflicts with server state.
enum ConflictResolutionStrategy {
  /// Server state wins (e.g. message already deleted remotely).
  serverAuthoritative,

  /// Local user intent is preserved and re-applied safely (e.g. flag update).
  preserveUserIntent,

  /// Operation is paused as a conflict for user visibility (e.g. missing folder).
  recordAndNotify,
}

/// Recorded conflict event between local queued intent and remote IMAP state.
@immutable
class SyncConflictRecord {
  const SyncConflictRecord({
    required this.operationId,
    required this.accountId,
    required this.messageKey,
    required this.reason,
    required this.strategy,
    required this.occurredAt,
  });

  final String operationId;
  final String accountId;
  final String messageKey;
  final String reason;
  final ConflictResolutionStrategy strategy;
  final DateTime occurredAt;
}

/// Payload for an incoming-email local notification.
@immutable
class EmailNotificationPayload {
  const EmailNotificationPayload({
    required this.accountId,
    required this.mailboxPath,
    required this.messageKey,
    required this.senderName,
    required this.subject,
    required this.preview,
    required this.receivedAt,
  });

  final String accountId;
  final String mailboxPath;
  final String messageKey;
  final String senderName;
  final String subject;
  final String preview;
  final DateTime receivedAt;

  String get deduplicationKey => '$accountId::$mailboxPath::$messageKey';
}
