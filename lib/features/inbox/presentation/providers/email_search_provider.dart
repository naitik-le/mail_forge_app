import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:mail_forge/core/errors/error_message_mapper.dart';
import 'package:mail_forge/core/utils/debouncer.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/accounts/presentation/providers/accounts_provider.dart';
import 'package:mail_forge/features/accounts/presentation/providers/email_core_providers.dart';
import 'package:mail_forge/features/inbox/domain/entities/cached_email_message.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_bulk_action.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_search_filter.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_search_query.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_search_result.dart';

/// Immutable Riverpod state for the Email Search screen.
@immutable
class EmailSearchState {
  const EmailSearchState({
    this.queryText = '',
    this.filter = const EmailSearchFilter(),
    this.results = const <CachedEmailMessage>[],
    this.recentSearches = const <String>[],
    this.origin,
    this.totalCount,
    this.hasMore = false,
    this.currentPage = 1,
    this.isSearching = false,
    this.isLoadingMore = false,
    this.hasSearched = false,
    this.starringMessageKeys = const <String>{},
    this.errorMessage,
    this.capabilityNote,
  });

  final String queryText;
  final EmailSearchFilter filter;
  final List<CachedEmailMessage> results;
  final List<String> recentSearches;
  final SearchResultOrigin? origin;
  final int? totalCount;
  final bool hasMore;
  final int currentPage;
  final bool isSearching;
  final bool isLoadingMore;
  final bool hasSearched;
  final Set<String> starringMessageKeys;
  final String? errorMessage;
  final String? capabilityNote;

  bool get hasCriteria =>
      queryText.trim().isNotEmpty || filter.hasActiveFilters;

  EmailSearchState copyWith({
    String? queryText,
    EmailSearchFilter? filter,
    List<CachedEmailMessage>? results,
    List<String>? recentSearches,
    SearchResultOrigin? origin,
    bool clearOrigin = false,
    int? totalCount,
    bool clearTotalCount = false,
    bool? hasMore,
    int? currentPage,
    bool? isSearching,
    bool? isLoadingMore,
    bool? hasSearched,
    Set<String>? starringMessageKeys,
    String? errorMessage,
    bool clearError = false,
    String? capabilityNote,
    bool clearCapabilityNote = false,
  }) {
    return EmailSearchState(
      queryText: queryText ?? this.queryText,
      filter: filter ?? this.filter,
      results: results ?? this.results,
      recentSearches: recentSearches ?? this.recentSearches,
      origin: clearOrigin ? null : (origin ?? this.origin),
      totalCount: clearTotalCount ? null : (totalCount ?? this.totalCount),
      hasMore: hasMore ?? this.hasMore,
      currentPage: currentPage ?? this.currentPage,
      isSearching: isSearching ?? this.isSearching,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      hasSearched: hasSearched ?? this.hasSearched,
      starringMessageKeys: starringMessageKeys ?? this.starringMessageKeys,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      capabilityNote: clearCapabilityNote
          ? null
          : (capabilityNote ?? this.capabilityNote),
    );
  }
}

class EmailSearchNotifier extends Notifier<EmailSearchState> {
  static const int _pageSize = 25;
  static const int _maxRecentSearches = 8;

  late final Debouncer _debouncer;
  int _requestToken = 0;

  @override
  EmailSearchState build() {
    _debouncer = Debouncer(delay: const Duration(milliseconds: 350));
    ref.onDispose(() {
      _debouncer.dispose();
      _requestToken++;
    });

    // Invalidate stale search results if accounts change.
    ref.listen<AsyncValue<List<EmailAccount>>>(accountsProvider, (prev, next) {
      final prevIds = prev?.value?.map((a) => a.id).toSet() ?? const <String>{};
      final nextAccounts = next.value ?? const <EmailAccount>[];
      final nextIds = nextAccounts.map((a) => a.id).toSet();
      if (!setEquals(prevIds, nextIds)) {
        _requestToken++;
        final selectedAcc = state.filter.accountId;
        final nextFilter =
            (selectedAcc != null && !nextIds.contains(selectedAcc))
            ? state.filter.copyWith(clearAccountId: true, clearMailboxPath: true)
            : state.filter;
        state = state.copyWith(
          filter: nextFilter,
          results: const <CachedEmailMessage>[],
          hasSearched: false,
          clearTotalCount: true,
          clearOrigin: true,
          clearError: true,
        );
      }
    });

    return const EmailSearchState();
  }

  void setInitialContext({String? accountId, String? mailboxPath}) {
    final nextFilter = state.filter.copyWith(
      accountId: accountId,
      clearAccountId: accountId == null,
      mailboxPath: mailboxPath,
      clearMailboxPath: mailboxPath == null,
    );
    state = state.copyWith(filter: nextFilter);
  }

  void updateQueryText(String text, {bool immediate = false}) {
    state = state.copyWith(queryText: text, clearError: true);
    _debouncer.cancel();

    if (!state.hasCriteria) {
      _requestToken++;
      state = state.copyWith(
        results: const <CachedEmailMessage>[],
        isSearching: false,
        hasSearched: false,
        clearTotalCount: true,
        clearOrigin: true,
        clearCapabilityNote: true,
      );
      return;
    }

    if (immediate) {
      executeSearch();
    } else {
      _debouncer.run(executeSearch);
    }
  }

  void clearSearch() {
    _debouncer.cancel();
    _requestToken++;
    state = state.copyWith(
      queryText: '',
      results: const <CachedEmailMessage>[],
      isSearching: false,
      isLoadingMore: false,
      hasSearched: false,
      hasMore: false,
      currentPage: 1,
      clearTotalCount: true,
      clearOrigin: true,
      clearError: true,
      clearCapabilityNote: true,
    );
  }

  Future<void> applyRecentSearch(String term) async {
    updateQueryText(term, immediate: true);
  }

  void updateFilter(EmailSearchFilter nextFilter) {
    state = state.copyWith(filter: nextFilter, clearError: true);
    _debouncer.cancel();
    if (state.hasCriteria) {
      executeSearch();
    } else {
      _requestToken++;
      state = state.copyWith(
        results: const <CachedEmailMessage>[],
        isSearching: false,
        hasSearched: false,
        clearTotalCount: true,
        clearOrigin: true,
        clearCapabilityNote: true,
      );
    }
  }

  void clearAllFilters() {
    updateFilter(state.filter.clearAll());
  }

  Future<void> executeSearch({
    SearchSource source = SearchSource.serverAndLocal,
  }) async {
    if (!state.hasCriteria) return;

    final accounts = ref.read(accountsProvider).value ?? const <EmailAccount>[];
    if (accounts.isEmpty) {
      state = state.copyWith(
        results: const <CachedEmailMessage>[],
        isSearching: false,
        hasSearched: true,
        totalCount: 0,
        hasMore: false,
      );
      return;
    }

    final token = ++_requestToken;
    final trimmed = state.queryText.trim();
    final updatedRecent = _recordRecentSearch(trimmed, state.recentSearches);

    state = state.copyWith(
      isSearching: true,
      isLoadingMore: false,
      currentPage: 1,
      recentSearches: updatedRecent,
      clearError: true,
      clearCapabilityNote: true,
    );

    final query = EmailSearchQuery(
      text: trimmed,
      filter: state.filter,
      page: 1,
      pageSize: _pageSize,
      source: source,
    );

    try {
      final result = await ref
          .read(inboxRepositoryProvider)
          .searchMessages(query: query, accounts: accounts);

      if (token != _requestToken) return;

      state = state.copyWith(
        results: result.messages,
        origin: result.origin,
        totalCount: result.totalCount,
        hasMore: result.hasMore,
        currentPage: 1,
        isSearching: false,
        hasSearched: true,
        capabilityNote: result.note,
      );
    } catch (e) {
      if (token != _requestToken) return;
      state = state.copyWith(
        isSearching: false,
        hasSearched: true,
        errorMessage: ErrorMessageMapper.toUserMessage(
          e,
          fallback: 'Search failed. Please try again.',
        ),
      );
    }
  }

  Future<void> loadMore({
    SearchSource source = SearchSource.serverAndLocal,
  }) async {
    if (state.isSearching || state.isLoadingMore || !state.hasMore) return;
    final accounts = ref.read(accountsProvider).value ?? const <EmailAccount>[];
    if (accounts.isEmpty) return;

    final token = _requestToken;
    final nextPage = state.currentPage + 1;
    state = state.copyWith(isLoadingMore: true, clearError: true);

    final query = EmailSearchQuery(
      text: state.queryText.trim(),
      filter: state.filter,
      page: nextPage,
      pageSize: _pageSize,
      source: source,
    );

    try {
      final result = await ref
          .read(inboxRepositoryProvider)
          .searchMessages(query: query, accounts: accounts);

      if (token != _requestToken) return;

      final merged = <String, CachedEmailMessage>{
        for (final msg in state.results) msg.globalUniqueKey: msg,
        for (final msg in result.messages) msg.globalUniqueKey: msg,
      }.values.toList(growable: false);

      state = state.copyWith(
        results: merged,
        hasMore: result.hasMore,
        currentPage: nextPage,
        isLoadingMore: false,
      );
    } catch (e) {
      if (token != _requestToken) return;
      state = state.copyWith(
        isLoadingMore: false,
        errorMessage: ErrorMessageMapper.toUserMessage(
          e,
          fallback: 'Could not load more search results.',
        ),
      );
    }
  }

  /// Toggles star flag on a search result with per-item loader and rollback.
  Future<void> toggleStar(CachedEmailMessage message) async {
    if (state.starringMessageKeys.contains(message.globalUniqueKey)) return;
    await updateMessageFlags(message, isStarred: !message.isStarred);
  }

  /// Updates read/star flags on a search result and persists via repository.
  Future<void> updateMessageFlags(
    CachedEmailMessage message, {
    bool? isRead,
    bool? isStarred,
  }) async {
    final accounts = ref.read(accountsProvider).value ?? const <EmailAccount>[];
    final account = accounts.cast<EmailAccount?>().firstWhere(
      (a) => a?.id == message.accountId,
      orElse: () => null,
    );
    if (account == null) return;

    final key = message.globalUniqueKey;
    final previousResults = state.results;
    final optimistic = message.copyWith(isRead: isRead, isStarred: isStarred);
    state = state.copyWith(
      results: previousResults
          .map((m) => m.globalUniqueKey == key ? optimistic : m)
          .toList(growable: false),
      starringMessageKeys: isStarred != null
          ? {...state.starringMessageKeys, key}
          : state.starringMessageKeys,
    );

    try {
      final updated = await ref
          .read(inboxRepositoryProvider)
          .updateMessageFlags(
            account: account,
            message: message,
            isRead: isRead,
            isStarred: isStarred,
          );
      state = state.copyWith(
        results: state.results
            .map(
              (m) => m.globalUniqueKey == updated.globalUniqueKey ? updated : m,
            )
            .toList(growable: false),
        starringMessageKeys: isStarred != null
            ? state.starringMessageKeys.difference({key})
            : state.starringMessageKeys,
      );
    } catch (e) {
      state = state.copyWith(
        results: previousResults,
        starringMessageKeys: isStarred != null
            ? state.starringMessageKeys.difference({key})
            : state.starringMessageKeys,
      );
      rethrow;
    }
  }

  /// Syncs local search results after a bulk/folder action from the detail sheet.
  void applyBulkActionToResults(
    EmailBulkAction action,
    List<CachedEmailMessage> targets,
  ) {
    if (targets.isEmpty) return;
    final targetKeys = targets.map((m) => m.globalUniqueKey).toSet();
    final updated = switch (action.type) {
      EmailBulkActionType.markRead => state.results
          .map(
            (m) => targetKeys.contains(m.globalUniqueKey)
                ? m.copyWith(isRead: true)
                : m,
          )
          .toList(growable: false),
      EmailBulkActionType.markUnread => state.results
          .map(
            (m) => targetKeys.contains(m.globalUniqueKey)
                ? m.copyWith(isRead: false)
                : m,
          )
          .toList(growable: false),
      EmailBulkActionType.star => state.results
          .map(
            (m) => targetKeys.contains(m.globalUniqueKey)
                ? m.copyWith(isStarred: true)
                : m,
          )
          .toList(growable: false),
      EmailBulkActionType.unstar => state.results
          .map(
            (m) => targetKeys.contains(m.globalUniqueKey)
                ? m.copyWith(isStarred: false)
                : m,
          )
          .toList(growable: false),
      EmailBulkActionType.archive ||
      EmailBulkActionType.moveToFolder ||
      EmailBulkActionType.moveToTrash ||
      EmailBulkActionType.restoreFromTrash ||
      EmailBulkActionType.moveToSpam ||
      EmailBulkActionType.markNotSpam ||
      EmailBulkActionType.deletePermanently => state.results
          .where((m) => !targetKeys.contains(m.globalUniqueKey))
          .toList(growable: false),
    };

    final removedCount = state.results.length - updated.length;
    final nextTotal = state.totalCount != null
        ? (state.totalCount! - removedCount).clamp(0, 1 << 30)
        : null;
    state = state.copyWith(results: updated, totalCount: nextTotal);
  }

  List<String> _recordRecentSearch(String term, List<String> existing) {
    if (term.isEmpty) return existing;
    final next = <String>[
      term,
      ...existing.where((t) => t.toLowerCase() != term.toLowerCase()),
    ];
    if (next.length > _maxRecentSearches) {
      return next.sublist(0, _maxRecentSearches);
    }
    return next;
  }
}

final emailSearchProvider =
    NotifierProvider<EmailSearchNotifier, EmailSearchState>(
      EmailSearchNotifier.new,
    );
