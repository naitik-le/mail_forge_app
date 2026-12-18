import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:mail_forge/core/constants/app_layout.dart';
import 'package:mail_forge/core/errors/error_message_mapper.dart';
import 'package:mail_forge/core/utils/app_snack_bar.dart';
import 'package:mail_forge/core/utils/date_time_utils.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/accounts/presentation/providers/accounts_provider.dart';
import 'package:mail_forge/features/accounts/presentation/providers/email_core_providers.dart';
import 'package:mail_forge/features/inbox/domain/entities/cached_email_message.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_search_filter.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_search_result.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_thread.dart';
import 'package:mail_forge/features/inbox/domain/entities/mailbox_role_config.dart';
import 'package:mail_forge/features/inbox/presentation/providers/email_search_provider.dart';
import 'package:mail_forge/features/inbox/presentation/providers/inbox_provider.dart';
import 'package:mail_forge/features/inbox/presentation/widgets/email_detail_sheet.dart';
import 'package:mail_forge/features/inbox/presentation/widgets/email_list_tile.dart';
import 'package:mail_forge/features/inbox/presentation/widgets/inbox_message_actions.dart';
import 'package:mail_forge/features/inbox/presentation/widgets/search_filter_sheet.dart';
import 'package:mail_forge/services/email/models/email_mailbox.dart';
import 'package:mail_forge/shared/widgets/widgets.dart';

final _searchTextControllerProvider =
    Provider.autoDispose<TextEditingController>((ref) {
      final controller = TextEditingController();
      ref.onDispose(controller.dispose);
      return controller;
    });

/// Screen for searching emails across server and local cache with advanced filters.
class EmailSearchScreen extends ConsumerWidget {
  const EmailSearchScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final searchState = ref.watch(emailSearchProvider);
    final searchNotifier = ref.read(emailSearchProvider.notifier);
    final accounts =
        ref.watch(accountsProvider).value ?? const <EmailAccount>[];
    final inboxState = ref.watch(inboxProvider);
    final controller = ref.watch(_searchTextControllerProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    if (controller.text != searchState.queryText) {
      controller.value = TextEditingValue(
        text: searchState.queryText,
        selection: TextSelection.collapsed(
          offset: searchState.queryText.length,
        ),
      );
    }

    final mailboxAccountId =
        inboxState.selectedAccountId ??
        (accounts.length == 1 ? accounts.first.id : null);
    final mailboxesByAccount = <String, List<EmailMailbox>>{
      if (mailboxAccountId != null && inboxState.mailboxes.isNotEmpty)
        mailboxAccountId: inboxState.mailboxes,
    };

    return Scaffold(
        appBar: AppBar(
          titleSpacing: 0,
          title: TextField(
            controller: controller,
            autofocus: true,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Search sender, subject, body, attachment...',
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              filled: false,
              suffixIcon: searchState.queryText.isNotEmpty
                  ? IconButton(
                      tooltip: 'Clear search',
                      onPressed: () {
                        controller.clear();
                        searchNotifier.clearSearch();
                      },
                      icon: const Icon(Icons.close),
                    )
                  : null,
            ),
            onChanged: (value) => searchNotifier.updateQueryText(value),
            onSubmitted: (value) =>
                searchNotifier.updateQueryText(value, immediate: true),
          ),
          actions: [
            IconButton(
              tooltip: 'Search filters',
              onPressed: () => SearchFilterSheet.show(
                context,
                initialFilter: searchState.filter,
                accounts: accounts,
                mailboxesByAccount: mailboxesByAccount,
                onApply: searchNotifier.updateFilter,
              ),
              icon: Badge(
                isLabelVisible: searchState.filter.hasActiveFilters,
                label: Text('${searchState.filter.activeFilterCount}'),
                child: const Icon(Icons.tune_outlined),
              ),
            ),
            const SizedBox(width: AppLayout.spacingXs),
          ],
        ),
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AnimatedExpandable(
                isExpanded: searchState.filter.hasActiveFilters,
                child: _ActiveFiltersBar(
                  filter: searchState.filter,
                  accounts: accounts,
                  onUpdateFilter: searchNotifier.updateFilter,
                  onClearAll: searchNotifier.clearAllFilters,
                ),
              ),
              if (searchState.hasSearched &&
                  !searchState.isSearching &&
                  searchState.errorMessage == null)
                _SearchSummaryBar(searchState: searchState),
                Expanded(
                child: _buildBody(
                  context: context,
                  ref: ref,
                  searchState: searchState,
                  searchNotifier: searchNotifier,
                  theme: theme,
                  colorScheme: colorScheme,
                ),
              ),
            ],
          ),
        ),
    );
  }

  Widget _buildBody({
    required BuildContext context,
    required WidgetRef ref,
    required EmailSearchState searchState,
    required EmailSearchNotifier searchNotifier,
    required ThemeData theme,
    required ColorScheme colorScheme,
  }) {
    if (searchState.isSearching) {
      return const CustomLoader();
    }

    if (searchState.errorMessage != null) {
      return Padding(
        padding: const EdgeInsets.all(AppLayout.spacingMd),
        child: AppCard(
          child: NoDataWidget(
            icon: Icons.error_outline,
            title: 'Search failed',
            subtitle: searchState.errorMessage!,
            actionLabel: 'Retry',
            onAction: () => searchNotifier.executeSearch(),
          ),
        ),
      );
    }

    if (!searchState.hasSearched) {
      return ListView(
        padding: const EdgeInsets.all(AppLayout.spacingMd),
        children: [
          if (searchState.recentSearches.isNotEmpty) ...[
            Text(
              'Recent searches',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: AppLayout.spacingSm),
            Wrap(
              spacing: AppLayout.spacingSm,
              runSpacing: AppLayout.spacingXs,
              children: [
                for (final term in searchState.recentSearches)
                  ActionChip(
                    avatar: const Icon(Icons.history, size: 16),
                    label: Text(term),
                    onPressed: () => searchNotifier.applyRecentSearch(term),
                  ),
              ],
            ),
            const SizedBox(height: AppLayout.spacingLg),
          ],
          const NoDataWidget(
            icon: Icons.manage_search_outlined,
            title: 'Search your emails',
            subtitle:
                'Search by sender, recipient, subject, message text, or use filters to narrow results.',
          ),
        ],
      );
    }

    if (searchState.results.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(AppLayout.spacingMd),
        child: NoDataWidget(
          icon: Icons.search_off_outlined,
          title: 'No matching emails',
          subtitle:
              'Try different keywords or clear some filters to broaden your search.',
          actionLabel: searchState.filter.hasActiveFilters
              ? 'Clear filters'
              : null,
          onAction: searchState.filter.hasActiveFilters
              ? searchNotifier.clearAllFilters
              : null,
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(AppLayout.spacingMd),
      itemCount: searchState.results.length + (searchState.hasMore ? 1 : 0),
      separatorBuilder: (_, _) => const SizedBox(height: AppLayout.spacingSm),
      itemBuilder: (context, index) {
        if (index >= searchState.results.length) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: AppLayout.spacingSm),
            child: Center(
              child: OutlinedButton(
                onPressed: searchState.isLoadingMore
                    ? null
                    : () => searchNotifier.loadMore(),
                child: searchState.isLoadingMore
                    ? const CustomLoader.inline()
                    : const Text('Load more results'),
              ),
            ),
          );
        }

        final message = searchState.results[index];
        return AnimatedReveal(
          key: ValueKey(message.globalUniqueKey),
          child: EmailTile(
            message: message,
            showAccountBadge: searchState.filter.accountId == null,
            isStarLoading: searchState.starringMessageKeys.contains(
              message.globalUniqueKey,
            ),
            onTap: () => _openSearchResultDetails(
              context,
              ref,
              searchNotifier,
              message,
            ),
            onToggleStar: () => _handleToggleStar(
              context,
              ref,
              searchNotifier,
              message,
            ),
          ),
        );
      },
    );
  }

  void _openSearchResultDetails(
    BuildContext context,
    WidgetRef ref,
    EmailSearchNotifier searchNotifier,
    CachedEmailMessage message,
  ) {
    final thread = EmailThread(
      threadId: message.globalUniqueKey,
      accountId: message.accountId,
      messages: [message],
    );
    EmailDetailSheet.show(
      context,
      thread: thread,
      activeMailboxRole: MailboxRoleConfig.inferFromPath(message.mailboxPath),
      readCachedBody: (msg) => ref
          .read(inboxRepositoryProvider)
          .readCachedBody(
            accountId: msg.accountId,
            mailboxPath: msg.mailboxPath,
            messageKey: msg.messageKey,
          ),
      onToggleRead: (msg) => _markMessageRead(ref, searchNotifier, msg),
      onSingleAction: (msg, action) async {
        final executed = await InboxMessageActions.executeBulkAction(
          context,
          ref,
          action,
          targets: [msg],
        );
        if (executed != null) {
          searchNotifier.applyBulkActionToResults(executed, [msg]);
        }
      },
      onSingleMoveToFolder: (msg) async {
        final executed = await InboxMessageActions.moveToFolder(
          context,
          ref,
          targets: [msg],
        );
        if (executed != null) {
          searchNotifier.applyBulkActionToResults(executed, [msg]);
        }
      },
    );
  }

  Future<void> _markMessageRead(
    WidgetRef ref,
    EmailSearchNotifier searchNotifier,
    CachedEmailMessage message,
  ) async {
    try {
      await searchNotifier.updateMessageFlags(message, isRead: true);
      await ref.read(inboxProvider.notifier).markThreadRead([message]);
    } catch (_) {
      // Best-effort read status sync when opening a search result.
    }
  }

  Future<void> _handleToggleStar(
    BuildContext context,
    WidgetRef ref,
    EmailSearchNotifier searchNotifier,
    CachedEmailMessage message,
  ) async {
    try {
      await searchNotifier.toggleStar(message);
    } catch (e) {
      if (context.mounted) {
        AppSnackBar.showError(
          context,
          message: ErrorMessageMapper.toUserMessage(
            e,
            fallback: 'Could not update star status.',
          ),
        );
      }
    }
  }
}

class _ActiveFiltersBar extends StatelessWidget {
  const _ActiveFiltersBar({
    required this.filter,
    required this.accounts,
    required this.onUpdateFilter,
    required this.onClearAll,
  });

  final EmailSearchFilter filter;
  final List<EmailAccount> accounts;
  final ValueChanged<EmailSearchFilter> onUpdateFilter;
  final VoidCallback onClearAll;

  @override
  Widget build(BuildContext context) {
    final chips = <Widget>[];

    if (filter.readStatus != ReadStatusFilter.all) {
      chips.add(
        InputChip(
          label: Text(
            filter.readStatus == ReadStatusFilter.unread ? 'Unread' : 'Read',
          ),
          onDeleted: () =>
              onUpdateFilter(filter.copyWith(readStatus: ReadStatusFilter.all)),
        ),
      );
    }
    if (filter.starredOnly) {
      chips.add(
        InputChip(
          label: const Text('Starred'),
          onDeleted: () =>
              onUpdateFilter(filter.copyWith(starredOnly: false)),
        ),
      );
    }
    if (filter.hasAttachments) {
      chips.add(
        InputChip(
          label: const Text('Has attachments'),
          onDeleted: () =>
              onUpdateFilter(filter.copyWith(hasAttachments: false)),
        ),
      );
    }
    if (filter.from != null && filter.from!.trim().isNotEmpty) {
      chips.add(
        InputChip(
          label: Text('From: ${filter.from}'),
          onDeleted: () => onUpdateFilter(filter.copyWith(clearFrom: true)),
        ),
      );
    }
    if (filter.to != null && filter.to!.trim().isNotEmpty) {
      chips.add(
        InputChip(
          label: Text('To: ${filter.to}'),
          onDeleted: () => onUpdateFilter(filter.copyWith(clearTo: true)),
        ),
      );
    }
    if (filter.dateFrom != null || filter.dateTo != null) {
      final fromLabel = filter.dateFrom != null
          ? DateTimeUtils.formatMessageTimestamp(filter.dateFrom!)
          : '...';
      final toLabel = filter.dateTo != null
          ? DateTimeUtils.formatMessageTimestamp(filter.dateTo!)
          : '...';
      chips.add(
        InputChip(
          label: Text('$fromLabel - $toLabel'),
          onDeleted: () => onUpdateFilter(
            filter.copyWith(clearDateFrom: true, clearDateTo: true),
          ),
        ),
      );
    }
    if (filter.accountId != null) {
      final account = accounts.cast<EmailAccount?>().firstWhere(
        (a) => a?.id == filter.accountId,
        orElse: () => null,
      );
      chips.add(
        InputChip(
          label: Text(account?.emailAddress ?? 'Account'),
          onDeleted: () => onUpdateFilter(
            filter.copyWith(clearAccountId: true, clearMailboxPath: true),
          ),
        ),
      );
    }
    if (filter.mailboxPath != null) {
      chips.add(
        InputChip(
          label: Text('Folder: ${filter.mailboxPath}'),
          onDeleted: () =>
              onUpdateFilter(filter.copyWith(clearMailboxPath: true)),
        ),
      );
    }

    chips.add(ActionChip(label: const Text('Clear all'), onPressed: onClearAll));

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(
        horizontal: AppLayout.spacingMd,
        vertical: AppLayout.spacingXs,
      ),
      child: Wrap(spacing: AppLayout.spacingXs, children: chips),
    );
  }
}

class _SearchSummaryBar extends StatelessWidget {
  const _SearchSummaryBar({required this.searchState});

  final EmailSearchState searchState;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final count = searchState.totalCount ?? searchState.results.length;
    final originLabel = switch (searchState.origin) {
      SearchResultOrigin.server => 'Server',
      SearchResultOrigin.localCache => 'Local Cache',
      SearchResultOrigin.mixed => 'Server + Local',
      null => '',
    };

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppLayout.spacingMd,
        vertical: AppLayout.spacingXs,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '$count result${count == 1 ? '' : 's'}',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (originLabel.isNotEmpty) ...[
                const SizedBox(width: AppLayout.spacingSm),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    originLabel,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (searchState.capabilityNote != null) ...[
            const SizedBox(height: 2),
            Text(
              searchState.capabilityNote!,
              style: theme.textTheme.labelSmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
