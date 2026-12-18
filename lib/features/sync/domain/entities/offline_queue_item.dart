import 'package:flutter/foundation.dart';

import 'package:mail_forge/features/inbox/domain/entities/email_bulk_action.dart';

/// Execution lifecycle status of a persisted offline operation.
enum OfflineOperationStatus {
  pending,
  processing,
  completed,
  failed,
  conflict,
}

/// Persisted offline message operation queued for execution when online.
@immutable
class OfflineQueueItem {
  const OfflineQueueItem({
    required this.id,
    required this.accountId,
    required this.mailboxPath,
    required this.messageKey,
    required this.sequenceId,
    this.uid,
    required this.action,
    this.status = OfflineOperationStatus.pending,
    this.retryCount = 0,
    this.nextRetryAt,
    required this.createdAt,
    required this.updatedAt,
    this.errorMessage,
    this.conflictNote,
  });

  final String id;
  final String accountId;
  final String mailboxPath;
  final String messageKey;
  final int sequenceId;
  final int? uid;
  final EmailBulkAction action;
  final OfflineOperationStatus status;
  final int retryCount;
  final DateTime? nextRetryAt;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? errorMessage;
  final String? conflictNote;

  /// Deduplication signature scoped to account, mailbox, message, and action.
  String get deduplicationKey =>
      '$accountId::$mailboxPath::$messageKey::${action.type.name}::${action.targetMailboxPath ?? ''}';

  OfflineQueueItem copyWith({
    OfflineOperationStatus? status,
    int? retryCount,
    DateTime? nextRetryAt,
    bool clearNextRetryAt = false,
    DateTime? updatedAt,
    String? errorMessage,
    bool clearErrorMessage = false,
    String? conflictNote,
    bool clearConflictNote = false,
  }) {
    return OfflineQueueItem(
      id: id,
      accountId: accountId,
      mailboxPath: mailboxPath,
      messageKey: messageKey,
      sequenceId: sequenceId,
      uid: uid,
      action: action,
      status: status ?? this.status,
      retryCount: retryCount ?? this.retryCount,
      nextRetryAt: clearNextRetryAt ? null : (nextRetryAt ?? this.nextRetryAt),
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      errorMessage: clearErrorMessage
          ? null
          : (errorMessage ?? this.errorMessage),
      conflictNote: clearConflictNote
          ? null
          : (conflictNote ?? this.conflictNote),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is OfflineQueueItem &&
        other.id == id &&
        other.accountId == accountId &&
        other.mailboxPath == mailboxPath &&
        other.messageKey == messageKey &&
        other.sequenceId == sequenceId &&
        other.uid == uid &&
        other.action == action &&
        other.status == status &&
        other.retryCount == retryCount &&
        other.nextRetryAt == nextRetryAt &&
        other.createdAt == createdAt &&
        other.updatedAt == updatedAt &&
        other.errorMessage == errorMessage &&
        other.conflictNote == conflictNote;
  }

  @override
  int get hashCode => Object.hash(
    id,
    accountId,
    mailboxPath,
    messageKey,
    sequenceId,
    uid,
    action,
    status,
    retryCount,
    nextRetryAt,
    createdAt,
    updatedAt,
    errorMessage,
    conflictNote,
  );
}
