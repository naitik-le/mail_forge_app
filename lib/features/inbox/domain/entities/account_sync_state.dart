import 'package:flutter/foundation.dart';

/// Synchronization lifecycle status for an account mailbox.
enum AccountSyncStatus {
  idle,
  syncing,
  success,
  offline,
  waitingForNetwork,
  pendingOperations,
  error,
}

/// Per-account synchronization metadata and error state.
@immutable
class AccountSyncState {
  const AccountSyncState({
    required this.accountId,
    this.mailboxPath = 'INBOX',
    this.status = AccountSyncStatus.idle,
    this.lastSyncedAt,
    this.errorMessage,
    this.hasMore = true,
    this.currentPage = 1,
    this.pendingOperationCount = 0,
    this.isUsingIdle = false,
  });

  final String accountId;
  final String mailboxPath;
  final AccountSyncStatus status;
  final DateTime? lastSyncedAt;
  final String? errorMessage;
  final bool hasMore;
  final int currentPage;
  final int pendingOperationCount;
  final bool isUsingIdle;

  AccountSyncState copyWith({
    AccountSyncStatus? status,
    DateTime? lastSyncedAt,
    bool clearLastSyncedAt = false,
    String? errorMessage,
    bool clearError = false,
    bool? hasMore,
    int? currentPage,
    int? pendingOperationCount,
    bool? isUsingIdle,
  }) {
    return AccountSyncState(
      accountId: accountId,
      mailboxPath: mailboxPath,
      status: status ?? this.status,
      lastSyncedAt: clearLastSyncedAt
          ? null
          : (lastSyncedAt ?? this.lastSyncedAt),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      hasMore: hasMore ?? this.hasMore,
      currentPage: currentPage ?? this.currentPage,
      pendingOperationCount:
          pendingOperationCount ?? this.pendingOperationCount,
      isUsingIdle: isUsingIdle ?? this.isUsingIdle,
    );
  }
}
