import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:mail_forge/core/errors/email_failure.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/accounts/presentation/providers/accounts_provider.dart';
import 'package:mail_forge/features/accounts/presentation/providers/email_core_providers.dart';
import 'package:mail_forge/features/inbox/domain/entities/account_sync_state.dart';
import 'package:mail_forge/features/inbox/domain/entities/cached_email_message.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_bulk_action.dart';
import 'package:mail_forge/features/inbox/domain/entities/mailbox_role_config.dart';
import 'package:mail_forge/features/sync/presentation/providers/sync_providers.dart';
import 'package:mail_forge/services/email/models/email_mailbox.dart';

/// Immutable Riverpod state for the MailForge Inbox screen.
@immutable
class InboxViewState {
  const InboxViewState({
    this.isUnified = true,
    this.selectedAccountId,
    this.selectedMailboxPath = 'INBOX',
    this.messages = const <CachedEmailMessage>[],
    this.mailboxes = const <EmailMailbox>[],
    this.syncStatesByAccount = const <String, AccountSyncState>{},
    this.isLoading = false,
    this.isRefreshing = false,
    this.isLoadingMore = false,
    this.isRefreshingMailboxes = false,
    this.isBulkOperating = false,
    this.hasMore = false,
    this.currentPage = 1,
    this.selectedMessageKeys = const <String>{},
    this.starringMessageKeys = const <String>{},
    this.errorMessage,
  });

  final bool isUnified;
  final String? selectedAccountId;
  final String selectedMailboxPath;
  final List<CachedEmailMessage> messages;
  final List<EmailMailbox> mailboxes;
  final Map<String, AccountSyncState> syncStatesByAccount;
  final bool isLoading;
  final bool isRefreshing;
  final bool isLoadingMore;
  final bool isRefreshingMailboxes;
  final bool isBulkOperating;
  final bool hasMore;
  final int currentPage;
  final Set<String> selectedMessageKeys;
  final Set<String> starringMessageKeys;
  final String? errorMessage;

  bool get isMultiSelectActive => selectedMessageKeys.isNotEmpty;

  List<CachedEmailMessage> get selectedMessages => messages.where((m) => selectedMessageKeys.contains(m.globalUniqueKey)).toList(growable: false);

  EmailMailbox? get activeMailbox => mailboxes.cast<EmailMailbox?>().firstWhere(
    (m) => m != null && (m.encodedPath == selectedMailboxPath || (selectedMailboxPath == 'INBOX' && m.role == MailboxRole.inbox)),
    orElse: () => null,
  );

  MailboxRole get activeMailboxRole {
    final active = activeMailbox;
    if (active != null) return active.role;
    return MailboxRoleConfig.inferFromPath(selectedMailboxPath);
  }

  List<AccountSyncState> get failingAccountStates =>
      syncStatesByAccount.values.where((s) => s.status == AccountSyncStatus.error || s.status == AccountSyncStatus.offline).toList(growable: false);

  InboxViewState copyWith({
    bool? isUnified,
    String? selectedAccountId,
    bool clearSelectedAccount = false,
    String? selectedMailboxPath,
    List<CachedEmailMessage>? messages,
    List<EmailMailbox>? mailboxes,
    Map<String, AccountSyncState>? syncStatesByAccount,
    bool? isLoading,
    bool? isRefreshing,
    bool? isLoadingMore,
    bool? isRefreshingMailboxes,
    bool? isBulkOperating,
    bool? hasMore,
    int? currentPage,
    Set<String>? selectedMessageKeys,
    Set<String>? starringMessageKeys,
    String? errorMessage,
    bool clearError = false,
  }) {
    return InboxViewState(
      isUnified: isUnified ?? this.isUnified,
      selectedAccountId: clearSelectedAccount ? null : (selectedAccountId ?? this.selectedAccountId),
      selectedMailboxPath: selectedMailboxPath ?? this.selectedMailboxPath,
      messages: messages ?? this.messages,
      mailboxes: mailboxes ?? this.mailboxes,
      syncStatesByAccount: syncStatesByAccount ?? this.syncStatesByAccount,
      isLoading: isLoading ?? this.isLoading,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      isRefreshingMailboxes: isRefreshingMailboxes ?? this.isRefreshingMailboxes,
      isBulkOperating: isBulkOperating ?? this.isBulkOperating,
      hasMore: hasMore ?? this.hasMore,
      currentPage: currentPage ?? this.currentPage,
      selectedMessageKeys: selectedMessageKeys ?? this.selectedMessageKeys,
      starringMessageKeys: starringMessageKeys ?? this.starringMessageKeys,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class InboxNotifier extends Notifier<InboxViewState> {
  static const int _pageSize = 25;
  int _scopeVersion = 0;

  @override
  InboxViewState build() {
    ref.listen<AsyncValue<List<EmailAccount>>>(accountsProvider, (_, next) {
      final accounts = next.value;
      if (accounts != null) {
        _loadCachedForCurrentScope(accounts);
      }
    });
    final initialAccounts = ref.read(accountsProvider).value;
    if (initialAccounts != null) {
      Future.microtask(() => _loadCachedForCurrentScope(initialAccounts));
      if (initialAccounts.isNotEmpty) {
        return const InboxViewState(isLoading: true);
      }
    }
    return const InboxViewState();
  }

  Future<void> _loadCachedForCurrentScope(List<EmailAccount> accounts) async {
    if (accounts.isEmpty) {
      state = const InboxViewState();
      return;
    }

    final validSelected = state.selectedAccountId != null && accounts.any((a) => a.id == state.selectedAccountId);

    final isUnified = state.isUnified || !validSelected;
    final accountId = isUnified ? null : state.selectedAccountId;

    final repo = ref.read(inboxRepositoryProvider);
    final cached = await repo.getCachedMessages(accountId: accountId, accounts: accounts, mailboxPath: state.selectedMailboxPath);
    final mailboxAccountId = accountId ?? (accounts.length == 1 ? accounts.first.id : null);
    final mailboxes = mailboxAccountId != null ? await repo.getCachedMailboxes(mailboxAccountId) : const <EmailMailbox>[];

    state = state.copyWith(
      isUnified: isUnified,
      selectedAccountId: accountId,
      clearSelectedAccount: accountId == null,
      messages: cached,
      mailboxes: mailboxes,
      isLoading: cached.isEmpty,
    );

    if (cached.isEmpty && !state.isRefreshing) {
      await refresh();
    }
  }

  Future<void> selectUnifiedInbox() async {
    _scopeVersion++;
    state = state.copyWith(
      isUnified: true,
      clearSelectedAccount: true,
      selectedMailboxPath: 'INBOX',
      messages: const <CachedEmailMessage>[],
      isLoading: true,
      hasMore: false,
      currentPage: 1,
      selectedMessageKeys: const <String>{},
      clearError: true,
    );
    await refresh(force: true);
  }

  Future<void> selectAccount(String accountId) async {
    _scopeVersion++;
    state = state.copyWith(
      isUnified: false,
      selectedAccountId: accountId,
      selectedMailboxPath: 'INBOX',
      messages: const <CachedEmailMessage>[],
      isLoading: true,
      hasMore: false,
      currentPage: 1,
      selectedMessageKeys: const <String>{},
      clearError: true,
    );
    await refresh(force: true);
  }

  Future<void> selectMailbox(String mailboxPath) async {
    _scopeVersion++;
    state = state.copyWith(
      selectedMailboxPath: mailboxPath,
      messages: const <CachedEmailMessage>[],
      isLoading: true,
      hasMore: false,
      currentPage: 1,
      selectedMessageKeys: const <String>{},
      clearError: true,
    );
    await refresh(force: true);
  }

  Future<void> refreshMailboxes() async {
    final accounts = ref.read(accountsProvider).value ?? const <EmailAccount>[];
    final accountId = state.selectedAccountId ?? (accounts.length == 1 ? accounts.first.id : null);
    if (accountId == null || state.isRefreshingMailboxes) return;
    final account = accounts.cast<EmailAccount?>().firstWhere((a) => a?.id == accountId, orElse: () => null);
    if (account == null) return;

    state = state.copyWith(isRefreshingMailboxes: true, clearError: true);
    try {
      final mailboxes = await ref.read(inboxRepositoryProvider).refreshMailboxes(account);
      state = state.copyWith(mailboxes: mailboxes, isRefreshingMailboxes: false);
    } catch (e) {
      state = state.copyWith(isRefreshingMailboxes: false, errorMessage: e.toString());
      rethrow;
    }
  }

  void toggleThreadSelection(List<CachedEmailMessage> messages) {
    final keys = messages.map((m) => m.globalUniqueKey).toSet();
    final next = Set<String>.from(state.selectedMessageKeys);
    final anySelected = keys.any(next.contains);
    if (anySelected) {
      next.removeAll(keys);
    } else {
      next.addAll(keys);
    }
    state = state.copyWith(selectedMessageKeys: next);
  }

  void toggleMessageSelection(CachedEmailMessage message) {
    final key = message.globalUniqueKey;
    final next = Set<String>.from(state.selectedMessageKeys);
    if (!next.remove(key)) {
      next.add(key);
    }
    state = state.copyWith(selectedMessageKeys: next);
  }

  void selectAllMessages() {
    state = state.copyWith(selectedMessageKeys: state.messages.map((m) => m.globalUniqueKey).toSet());
  }

  void clearSelection() {
    if (state.selectedMessageKeys.isEmpty) return;
    state = state.copyWith(selectedMessageKeys: const <String>{});
  }

  /// Executes [action] on [targets] (or currently selected messages if omitted).
  ///
  /// Applies optimistic UI updates and rolls back if the server operation fails.
  Future<EmailFolderOperationResult> executeBulkAction(EmailBulkAction action, {List<CachedEmailMessage>? targets}) async {
    if (state.isBulkOperating) {
      return const EmailFolderOperationResult(succeededCount: 0);
    }

    final targetMessages = targets ?? state.selectedMessages;
    if (targetMessages.isEmpty) {
      return const EmailFolderOperationResult(succeededCount: 0);
    }

    final accounts = ref.read(accountsProvider).value ?? const <EmailAccount>[];
    final previousMessages = state.messages;
    final previousSelection = state.selectedMessageKeys;
    final targetKeys = targetMessages.map((m) => m.globalUniqueKey).toSet();

    // Apply optimistic local state update.
    final optimisticMessages = switch (action.type) {
      EmailBulkActionType.markRead =>
        previousMessages.map((m) => targetKeys.contains(m.globalUniqueKey) ? m.copyWith(isRead: true) : m).toList(growable: false),
      EmailBulkActionType.markUnread =>
        previousMessages.map((m) => targetKeys.contains(m.globalUniqueKey) ? m.copyWith(isRead: false) : m).toList(growable: false),
      EmailBulkActionType.star =>
        previousMessages.map((m) => targetKeys.contains(m.globalUniqueKey) ? m.copyWith(isStarred: true) : m).toList(growable: false),
      EmailBulkActionType.unstar =>
        previousMessages.map((m) => targetKeys.contains(m.globalUniqueKey) ? m.copyWith(isStarred: false) : m).toList(growable: false),
      EmailBulkActionType.archive ||
      EmailBulkActionType.moveToFolder ||
      EmailBulkActionType.moveToTrash ||
      EmailBulkActionType.restoreFromTrash ||
      EmailBulkActionType.moveToSpam ||
      EmailBulkActionType.markNotSpam ||
      EmailBulkActionType.deletePermanently => previousMessages.where((m) => !targetKeys.contains(m.globalUniqueKey)).toList(growable: false),
    };

    state = state.copyWith(messages: optimisticMessages, selectedMessageKeys: const <String>{}, isBulkOperating: true, clearError: true);

    final repo = ref.read(inboxRepositoryProvider);
    try {
      final result = await repo.executeBulkAction(accounts: accounts, messages: targetMessages, action: action);

      var nextMailboxes = state.mailboxes;
      if (state.selectedAccountId != null) {
        nextMailboxes = await repo.getCachedMailboxes(state.selectedAccountId!);
      }

      state = state.copyWith(isBulkOperating: false, mailboxes: nextMailboxes);
      return result;
    } on ConnectionFailure catch (_) {
      if (action.isDestructive) {
        state = state.copyWith(messages: previousMessages, selectedMessageKeys: previousSelection, isBulkOperating: false);
        rethrow;
      }

      // Queue non-destructive operations for execution when connectivity returns.
      final queueProcessor = ref.read(offlineQueueProcessorProvider);
      for (final msg in targetMessages) {
        await queueProcessor.enqueueOperation(message: msg, action: action);
      }
      state = state.copyWith(isBulkOperating: false);
      await ref.read(syncOverviewProvider.notifier).refreshOverview(accounts);
      return EmailFolderOperationResult(succeededCount: targetMessages.length, message: 'Offline: queued for sync when online.');
    } catch (e) {
      // Roll back optimistic UI changes on server failure.
      state = state.copyWith(messages: previousMessages, selectedMessageKeys: previousSelection, isBulkOperating: false);
      rethrow;
    }
  }

  Future<void> refresh({bool force = false}) async {
    final accounts = ref.read(accountsProvider).value ?? const <EmailAccount>[];
    if (accounts.isEmpty) {
      state = const InboxViewState();
      return;
    }

    if (state.isRefreshing && !force) return;

    final requestScopeVersion = _scopeVersion;
    state = state.copyWith(isLoading: state.messages.isEmpty, isRefreshing: true, currentPage: 1, clearError: true);

    final repo = ref.read(inboxRepositoryProvider);
    try {
      if (state.isUnified || state.selectedAccountId == null) {
        final result = await repo.syncUnifiedInbox(accounts: accounts, mailboxPath: state.selectedMailboxPath, page: 1, pageSize: _pageSize);
        if (requestScopeVersion != _scopeVersion) return;
        final hasMore = result.syncStates.values.any((s) => s.hasMore);
        state = state.copyWith(
          messages: result.messages,
          mailboxes: result.mailboxes.isNotEmpty ? result.mailboxes : state.mailboxes,
          syncStatesByAccount: result.syncStates,
          isLoading: false,
          isRefreshing: false,
          hasMore: hasMore,
          currentPage: 1,
        );
        return;
      }

      final account = accounts.cast<EmailAccount?>().firstWhere((a) => a?.id == state.selectedAccountId, orElse: () => null);
      if (account == null) {
        await selectUnifiedInbox();
        return;
      }

      final result = await repo.syncAccount(account: account, mailboxPath: state.selectedMailboxPath, page: 1, pageSize: _pageSize);
      if (requestScopeVersion != _scopeVersion) return;
      final syncState = result.syncStates[account.id];
      state = state.copyWith(
        messages: result.messages,
        mailboxes: result.mailboxes.isNotEmpty ? result.mailboxes : state.mailboxes,
        syncStatesByAccount: result.syncStates,
        isLoading: false,
        isRefreshing: false,
        hasMore: syncState?.hasMore ?? false,
        currentPage: 1,
        errorMessage: syncState?.errorMessage,
      );
    } catch (e) {
      if (requestScopeVersion != _scopeVersion) return;
      state = state.copyWith(isLoading: false, isRefreshing: false, errorMessage: e.toString());
    }
  }

  Future<void> loadMore() async {
    if (state.isLoadingMore || !state.hasMore) return;
    final accounts = ref.read(accountsProvider).value ?? const <EmailAccount>[];
    if (accounts.isEmpty) return;

    final nextPage = state.currentPage + 1;
    state = state.copyWith(isLoadingMore: true);

    final repo = ref.read(inboxRepositoryProvider);
    if (state.isUnified || state.selectedAccountId == null) {
      final result = await repo.syncUnifiedInbox(accounts: accounts, mailboxPath: state.selectedMailboxPath, page: nextPage, pageSize: _pageSize);
      state = state.copyWith(
        messages: result.messages,
        syncStatesByAccount: result.syncStates,
        isLoadingMore: false,
        hasMore: result.syncStates.values.any((s) => s.hasMore),
        currentPage: nextPage,
      );
      return;
    }

    final account = accounts.cast<EmailAccount?>().firstWhere((a) => a?.id == state.selectedAccountId, orElse: () => null);
    if (account == null) {
      state = state.copyWith(isLoadingMore: false);
      return;
    }

    final result = await repo.syncAccount(account: account, mailboxPath: state.selectedMailboxPath, page: nextPage, pageSize: _pageSize);
    final syncState = result.syncStates[account.id];
    state = state.copyWith(
      messages: result.messages,
      syncStatesByAccount: result.syncStates,
      isLoadingMore: false,
      hasMore: syncState?.hasMore ?? false,
      currentPage: nextPage,
    );
  }

  Future<void> toggleRead(CachedEmailMessage message) async {
    await _updateFlag(message, isRead: !message.isRead);
  }

  Future<void> toggleStarred(CachedEmailMessage message) async {
    await _toggleStarTargets([message], !message.isStarred);
  }

  Future<void> toggleThreadStarred(List<CachedEmailMessage> messages) async {
    if (messages.isEmpty) return;
    final anyStarred = messages.any((m) => m.isStarred);
    await _toggleStarTargets(messages, !anyStarred);
  }

  Future<void> _toggleStarTargets(
    List<CachedEmailMessage> messages,
    bool nextStarred,
  ) async {
    final targetKeys = messages.map((m) => m.globalUniqueKey).toSet();
    if (targetKeys.isEmpty ||
        targetKeys.any(state.starringMessageKeys.contains)) {
      return;
    }

    final accounts = ref.read(accountsProvider).value ?? const <EmailAccount>[];
    final previousStarredByKey = <String, bool>{
      for (final m in state.messages)
        if (targetKeys.contains(m.globalUniqueKey)) m.globalUniqueKey: m.isStarred,
    };

    state = state.copyWith(
      messages: state.messages
          .map(
            (m) => targetKeys.contains(m.globalUniqueKey)
                ? m.copyWith(isStarred: nextStarred)
                : m,
          )
          .toList(growable: false),
      starringMessageKeys: {...state.starringMessageKeys, ...targetKeys},
    );

    final action = EmailBulkAction(
      type: nextStarred ? EmailBulkActionType.star : EmailBulkActionType.unstar,
    );
    final repo = ref.read(inboxRepositoryProvider);
    try {
      await repo.executeBulkAction(
        accounts: accounts,
        messages: messages,
        action: action,
      );
      if (state.selectedAccountId != null) {
        final nextMailboxes = await repo.getCachedMailboxes(
          state.selectedAccountId!,
        );
        state = state.copyWith(
          mailboxes: nextMailboxes,
          starringMessageKeys: state.starringMessageKeys.difference(targetKeys),
        );
      } else {
        state = state.copyWith(
          starringMessageKeys: state.starringMessageKeys.difference(targetKeys),
        );
      }
    } on ConnectionFailure catch (_) {
      final queueProcessor = ref.read(offlineQueueProcessorProvider);
      for (final msg in messages) {
        await queueProcessor.enqueueOperation(message: msg, action: action);
      }
      state = state.copyWith(
        starringMessageKeys: state.starringMessageKeys.difference(targetKeys),
      );
      await ref.read(syncOverviewProvider.notifier).refreshOverview(accounts);
    } catch (e) {
      state = state.copyWith(
        messages: state.messages
            .map((m) {
              final prev = previousStarredByKey[m.globalUniqueKey];
              return prev == null ? m : m.copyWith(isStarred: prev);
            })
            .toList(growable: false),
        starringMessageKeys: state.starringMessageKeys.difference(targetKeys),
      );
      rethrow;
    }
  }

  Future<void> markThreadRead(List<CachedEmailMessage> messages) async {
    final unread = messages.where((m) => !m.isRead).toList(growable: false);
    if (unread.isEmpty) return;
    await executeBulkAction(
      const EmailBulkAction(type: EmailBulkActionType.markRead),
      targets: unread,
    );
  }

  Future<void> _updateFlag(CachedEmailMessage message, {bool? isRead, bool? isStarred}) async {
    final accounts = ref.read(accountsProvider).value ?? const <EmailAccount>[];
    final account = accounts.cast<EmailAccount?>().firstWhere((a) => a?.id == message.accountId, orElse: () => null);
    if (account == null) return;

    final updated = await ref
        .read(inboxRepositoryProvider)
        .updateMessageFlags(account: account, message: message, isRead: isRead, isStarred: isStarred);

    final nextMessages = state.messages.map((m) => m.globalUniqueKey == updated.globalUniqueKey ? updated : m).toList(growable: false);

    state = state.copyWith(messages: nextMessages);
  }
}

final inboxProvider = NotifierProvider<InboxNotifier, InboxViewState>(InboxNotifier.new);
