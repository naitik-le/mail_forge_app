import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:mail_forge/app/app_router.dart';
import 'package:mail_forge/core/constants/app_layout.dart';
import 'package:mail_forge/core/errors/error_message_mapper.dart';
import 'package:mail_forge/core/utils/app_snack_bar.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/accounts/presentation/providers/accounts_provider.dart';
import 'package:mail_forge/features/accounts/presentation/providers/email_core_providers.dart';
import 'package:mail_forge/features/compose/presentation/screens/compose_screen.dart';
import 'package:mail_forge/features/inbox/domain/entities/cached_email_message.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_bulk_action.dart';
import 'package:mail_forge/features/inbox/domain/services/email_thread_grouper.dart';
import 'package:mail_forge/features/inbox/presentation/providers/email_search_provider.dart';
import 'package:mail_forge/features/inbox/presentation/providers/inbox_provider.dart';
import 'package:mail_forge/features/inbox/presentation/widgets/bulk_action_bar.dart';
import 'package:mail_forge/features/inbox/presentation/widgets/email_detail_sheet.dart';
import 'package:mail_forge/features/inbox/presentation/widgets/email_list_tile.dart';
import 'package:mail_forge/features/inbox/presentation/widgets/inbox_message_actions.dart';
import 'package:mail_forge/features/inbox/presentation/widgets/mailbox_drawer.dart';
import 'package:mail_forge/features/sync/domain/entities/cached_email_body.dart';
import 'package:mail_forge/features/sync/presentation/providers/sync_providers.dart';
import 'package:mail_forge/features/sync/presentation/widgets/sync_status_bar.dart';
import 'package:mail_forge/shared/widgets/widgets.dart';

/// MailForge's original Inbox home screen with Unified Inbox, per-account
/// switching, manual refresh, pagination, and account/settings entry points.
class InboxHomeScreen extends ConsumerWidget {
  const InboxHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accountsAsync = ref.watch(accountsProvider);
    final hasConnectedAccounts = accountsAsync.value?.isNotEmpty ?? false;
    final inboxState = ref.watch(inboxProvider);
    final inboxNotifier = ref.read(inboxProvider.notifier);
    final syncOverview = ref.watch(syncOverviewProvider);

    return CustomLoaderOverlay(
      isLoading: (!inboxState.isLoading && inboxState.isRefreshing) || inboxState.isRefreshingMailboxes,
      child: Scaffold(
        drawer: hasConnectedAccounts
            ? MailboxDrawer(
                accounts: accountsAsync.value ?? const <EmailAccount>[],
                isUnified: inboxState.isUnified,
                selectedAccountId: inboxState.selectedAccountId,
                selectedMailboxPath: inboxState.selectedMailboxPath,
                mailboxes: inboxState.mailboxes,
                isRefreshingMailboxes: inboxState.isRefreshingMailboxes,
                onSelectUnified: inboxNotifier.selectUnifiedInbox,
                onSelectAccount: inboxNotifier.selectAccount,
                onSelectMailbox: inboxNotifier.selectMailbox,
                onRefreshMailboxes: () => _handleRefreshMailboxes(context, inboxNotifier),
              )
            : null,
        onDrawerChanged: hasConnectedAccounts
            ? (isOpened) {
                if (isOpened && inboxState.mailboxes.isEmpty && !inboxState.isRefreshingMailboxes) {
                  _handleRefreshMailboxes(context, inboxNotifier);
                }
              }
            : null,
        appBar: AppBar(
          actions: hasConnectedAccounts
              ? [
                  IconButton(
                    onPressed: () {
                      ref
                          .read(emailSearchProvider.notifier)
                          .setInitialContext(
                            accountId: inboxState.selectedAccountId,
                            mailboxPath: inboxState.selectedMailboxPath == 'INBOX' ? null : inboxState.selectedMailboxPath,
                          );
                      Navigator.of(context).pushNamed(AppRoutes.search);
                    },
                    icon: const Icon(Icons.search),
                    tooltip: 'Search',
                  ),
                  IconButton(
                    onPressed: inboxState.isRefreshing ? null : () => inboxNotifier.refresh(),
                    icon: inboxState.isRefreshing ? const CustomLoader.inline() : const Icon(Icons.refresh),
                    tooltip: inboxState.isRefreshing ? 'Syncing...' : 'Refresh inbox',
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Accounts & Settings',
                    icon: const Icon(Icons.account_circle_outlined),
                    onSelected: (value) {
                      if (value == 'manage') {
                        Navigator.of(context).pushNamed(AppRoutes.accounts);
                      } else if (value == 'settings') {
                        Navigator.of(context).pushNamed(AppRoutes.settings);
                      }
                    },
                    itemBuilder: (context) => const [
                      PopupMenuItem<String>(
                        value: 'manage',
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(Icons.manage_accounts_outlined),
                          title: Text('Manage Accounts'),
                          dense: true,
                        ),
                      ),
                      PopupMenuDivider(),
                      PopupMenuItem<String>(
                        value: 'settings',
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(Icons.settings_outlined),
                          title: Text('Settings'),
                          dense: true,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: AppLayout.spacingXs),
                ]
              : [
                  IconButton(
                    onPressed: () => Navigator.of(context).pushNamed(AppRoutes.settings),
                    icon: const Icon(Icons.settings_outlined),
                    tooltip: 'Settings',
                  ),
                  const SizedBox(width: AppLayout.spacingXs),
                ],
        ),
        floatingActionButton: hasConnectedAccounts
            ? FloatingActionButton.extended(
                onPressed: () {
                  Navigator.of(context).pushNamed(AppRoutes.compose, arguments: ComposeScreenArgs(initialAccountId: inboxState.selectedAccountId));
                },
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Compose'),
              )
            : null,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isWide = AppLayout.isWideViewport(constraints.maxWidth);
              final padding = isWide ? AppLayout.pagePaddingWide : AppLayout.pagePaddingMobile;

              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: AppLayout.maxWideContentWidth),
                  child: Padding(
                    padding: padding,
                    child: accountsAsync.when(
                      skipLoadingOnRefresh: false,
                      loading: () => const CustomLoader.overlay(),
                      error: (error, _) => AppCard(
                        child: NoDataWidget(
                          icon: Icons.error_outline,
                          title: 'Unable to load accounts',
                          subtitle: ErrorMessageMapper.toUserMessage(error, fallback: 'Could not load your email accounts. Please try again.'),
                          actionLabel: 'Retry',
                          onAction: () => ref.read(accountsProvider.notifier).reload(),
                        ),
                      ),
                      data: (accounts) {
                        if (accounts.isEmpty) {
                          return _EmptyAccountsView(
                            onAddAccount: () => Navigator.of(context).pushNamed(AppRoutes.addAccount),
                            onOpenSettings: () => Navigator.of(context).pushNamed(AppRoutes.settings),
                          );
                        }

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (accounts.length > 1) ...[
                              _AccountSelectorBar(
                                accounts: accounts,
                                isUnified: inboxState.isUnified,
                                selectedAccountId: inboxState.selectedAccountId,
                                onSelectUnified: inboxNotifier.selectUnifiedInbox,
                                onSelectAccount: inboxNotifier.selectAccount,
                                onManageAccounts: () => Navigator.of(context).pushNamed(AppRoutes.accounts),
                              ),
                              const SizedBox(height: AppLayout.spacingMd),
                            ],
                            if (inboxState.selectedMailboxPath != 'INBOX') ...[
                              _ActiveFolderBanner(
                                folderName: inboxState.activeMailbox?.name ?? inboxState.selectedMailboxPath,
                                onBackToInbox: () => inboxNotifier.selectMailbox('INBOX'),
                              ),
                              const SizedBox(height: AppLayout.spacingSm),
                            ],
                            if (inboxState.isMultiSelectActive) ...[
                              BulkActionBar(
                                selectedCount: inboxState.selectedMessageKeys.length,
                                activeRole: inboxState.activeMailboxRole,
                                isBusy: inboxState.isBulkOperating,
                                onSelectAll: inboxNotifier.selectAllMessages,
                                onClearSelection: inboxNotifier.clearSelection,
                                onAction: (action) => InboxMessageActions.executeBulkAction(context, ref, action),
                                onMoveToFolder: () => InboxMessageActions.moveToFolder(context, ref),
                              ),
                              const SizedBox(height: AppLayout.spacingMd),
                            ],
                            if (inboxState.failingAccountStates.isNotEmpty) ...[
                              _SyncWarningsBanner(
                                failures: inboxState.failingAccountStates.map((s) => s.errorMessage ?? 'Sync error').toList(growable: false),
                              ),
                              const SizedBox(height: AppLayout.spacingMd),
                            ],
                            SyncStatusBar(
                              overview: syncOverview,
                              syncStates: inboxState.syncStatesByAccount,
                              isRefreshing: inboxState.isRefreshing,
                              onSyncNow: () => ref.read(syncOverviewProvider.notifier).syncNow(),
                            ),
                            const SizedBox(height: AppLayout.spacingSm),
                            Expanded(
                              child: InboxMessageList(
                                inboxState: inboxState,
                                onRefresh: inboxNotifier.refresh,
                                onLoadMore: inboxNotifier.loadMore,
                                onToggleRead: inboxNotifier.toggleRead,
                                onToggleStar: inboxNotifier.toggleStarred,
                                onToggleSelect: inboxNotifier.toggleMessageSelection,
                                onMarkThreadRead: inboxNotifier.markThreadRead,
                                onToggleThreadStar: inboxNotifier.toggleThreadStarred,
                                onToggleThreadSelect: inboxNotifier.toggleThreadSelection,
                                onThreadAction: (targets, action) => InboxMessageActions.executeBulkAction(context, ref, action, targets: targets),
                                onThreadMoveToFolder: (targets) => InboxMessageActions.moveToFolder(context, ref, targets: targets),
                                onSingleAction: (message, action) => InboxMessageActions.executeBulkAction(context, ref, action, targets: [message]),
                                onSingleMoveToFolder: (message) => InboxMessageActions.moveToFolder(context, ref, targets: [message]),
                                readCachedBody: (message) => ref
                                    .read(inboxRepositoryProvider)
                                    .readCachedBody(accountId: message.accountId, mailboxPath: message.mailboxPath, messageKey: message.messageKey),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Future<void> _handleRefreshMailboxes(BuildContext context, InboxNotifier inboxNotifier) async {
    try {
      await inboxNotifier.refreshMailboxes();
    } catch (e) {
      if (context.mounted) {
        AppSnackBar.showError(context, message: ErrorMessageMapper.toUserMessage(e, fallback: 'Could not refresh folders.'));
      }
    }
  }
}

class _ActiveFolderBanner extends StatelessWidget {
  const _ActiveFolderBanner({required this.folderName, required this.onBackToInbox});

  final String folderName;
  final VoidCallback onBackToInbox;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppLayout.spacingMd, vertical: AppLayout.spacingXs),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(AppLayout.radiusMd),
      ),
      child: Row(
        children: [
          Icon(Icons.folder_outlined, size: 18, color: colorScheme.primary),
          const SizedBox(width: AppLayout.spacingSm),
          Expanded(
            child: Text(
              folderName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          TextButton(onPressed: onBackToInbox, child: const Text('Inbox')),
        ],
      ),
    );
  }
}

class _EmptyAccountsView extends StatelessWidget {
  const _EmptyAccountsView({required this.onAddAccount, required this.onOpenSettings});

  final VoidCallback onAddAccount;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Center(
      child: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: AppCard(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                InkWell(
                  onTap: onAddAccount,
                  borderRadius: BorderRadius.circular(AppLayout.radiusLg),
                  child: Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: colorScheme.primaryContainer.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(AppLayout.radiusLg),
                    ),
                    child: Icon(Icons.person_add_alt_1_outlined, size: 34, color: colorScheme.primary),
                  ),
                ),
                const SizedBox(height: AppLayout.spacingLg),
                Text('Your inbox is empty', style: theme.textTheme.titleLarge, textAlign: TextAlign.center),
                const SizedBox(height: AppLayout.spacingSm),
                Text(
                  'Tap the icon above or Add Email Account to connect via IMAP and SMTP.',
                  style: theme.textTheme.bodyMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppLayout.spacingLg),
                AppButton(label: 'Add Email Account', icon: Icons.add_circle_outline, onPressed: onAddAccount),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AccountSelectorBar extends StatelessWidget {
  const _AccountSelectorBar({
    required this.accounts,
    required this.isUnified,
    required this.selectedAccountId,
    required this.onSelectUnified,
    required this.onSelectAccount,
    required this.onManageAccounts,
  });

  final List<EmailAccount> accounts;
  final bool isUnified;
  final String? selectedAccountId;
  final VoidCallback onSelectUnified;
  final ValueChanged<String> onSelectAccount;
  final VoidCallback onManageAccounts;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          ChoiceChip(label: const Text('Unified Inbox'), selected: isUnified, onSelected: (_) => onSelectUnified()),
          const SizedBox(width: AppLayout.spacingSm),
          for (final account in accounts) ...[
            ChoiceChip(
              label: Text(account.displayName),
              selected: !isUnified && selectedAccountId == account.id,
              onSelected: (_) => onSelectAccount(account.id),
            ),
            const SizedBox(width: AppLayout.spacingSm),
          ],
          ActionChip(label: const Text('Manage'), avatar: const Icon(Icons.tune, size: 16), onPressed: onManageAccounts),
        ],
      ),
    );
  }
}

class _SyncWarningsBanner extends StatelessWidget {
  const _SyncWarningsBanner({required this.failures});

  final List<String> failures;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppLayout.spacingMd, vertical: AppLayout.spacingSm),
      decoration: BoxDecoration(
        color: colorScheme.errorContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(AppLayout.radiusMd),
        border: Border.all(color: colorScheme.error.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(Icons.warning_amber_rounded, color: colorScheme.error, size: 20),
          const SizedBox(width: AppLayout.spacingSm),
          Expanded(
            child: Text(failures.join(' • '), style: theme.textTheme.bodySmall?.copyWith(color: colorScheme.onSurface)),
          ),
        ],
      ),
    );
  }
}

class InboxMessageList extends StatelessWidget {
  const InboxMessageList({
    super.key,
    required this.inboxState,
    required this.onRefresh,
    required this.onLoadMore,
    required this.onToggleRead,
    required this.onToggleStar,
    this.onToggleSelect,
    this.onSingleAction,
    this.onSingleMoveToFolder,
    this.onMarkThreadRead,
    this.onToggleThreadStar,
    this.onToggleThreadSelect,
    this.onThreadAction,
    this.onThreadMoveToFolder,
    this.readCachedBody,
  });

  final InboxViewState inboxState;
  final Future<void> Function() onRefresh;
  final Future<void> Function() onLoadMore;
  final ValueChanged<CachedEmailMessage> onToggleRead;
  final ValueChanged<CachedEmailMessage> onToggleStar;
  final ValueChanged<CachedEmailMessage>? onToggleSelect;
  final void Function(CachedEmailMessage message, EmailBulkAction action)? onSingleAction;
  final ValueChanged<CachedEmailMessage>? onSingleMoveToFolder;
  final ValueChanged<List<CachedEmailMessage>>? onMarkThreadRead;
  final ValueChanged<List<CachedEmailMessage>>? onToggleThreadStar;
  final ValueChanged<List<CachedEmailMessage>>? onToggleThreadSelect;
  final void Function(List<CachedEmailMessage> messages, EmailBulkAction action)? onThreadAction;
  final ValueChanged<List<CachedEmailMessage>>? onThreadMoveToFolder;
  final Future<CachedEmailBody?> Function(CachedEmailMessage message)? readCachedBody;

  @override
  Widget build(BuildContext context) {
    if (inboxState.isLoading && inboxState.messages.isEmpty) {
      return const CustomLoader();
    }

    if (inboxState.messages.isEmpty) {
      return RefreshIndicator(
        onRefresh: onRefresh,
        child: ListView(
          children: [
            AppCard(
              child: NoDataWidget(
                icon: Icons.mark_email_read_outlined,
                title: 'No messages yet',
                subtitle: inboxState.errorMessage ?? 'Pull down or tap Refresh to synchronize your inbox.',
                actionLabel: 'Sync Now',
                actionIcon: Icons.sync,
                onAction: onRefresh,
              ),
            ),
          ],
        ),
      );
    }

    final threads = EmailThreadGrouper.group(inboxState.messages);

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView.separated(
        itemCount: threads.length + (inboxState.hasMore ? 1 : 0),
        separatorBuilder: (_, _) => const SizedBox(height: AppLayout.spacingSm),
        itemBuilder: (context, index) {
          if (index >= threads.length) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: AppLayout.spacingMd),
              child: Center(
                child: AppButton(
                  label: inboxState.isLoadingMore ? 'Loading...' : 'Load Older Messages',
                  variant: AppButtonVariant.secondary,
                  isLoading: inboxState.isLoadingMore,
                  onPressed: onLoadMore,
                ),
              ),
            );
          }

          final thread = threads[index];
          final message = thread.latestMessage;
          final isSelected = thread.messages.any((m) => inboxState.selectedMessageKeys.contains(m.globalUniqueKey));
          final isStarLoading = thread.messages.any((m) => inboxState.starringMessageKeys.contains(m.globalUniqueKey));
          return AnimatedReveal(
            key: ValueKey(thread.threadId),
            child: EmailTile(
              message: message,
              showAccountBadge: inboxState.isUnified,
              isSelected: isSelected,
              isSelectionMode: inboxState.isMultiSelectActive,
              isStarLoading: isStarLoading,
              threadCount: thread.messageCount,
              participantsLabel: thread.isMultiMessage ? thread.participantsSummary : null,
              isUnreadOverride: thread.hasUnread,
              isStarredOverride: thread.isStarred,
              hasAttachmentsOverride: thread.hasAttachments,
              onTap: () {
                if (inboxState.isMultiSelectActive && (onToggleThreadSelect != null || onToggleSelect != null)) {
                  if (onToggleThreadSelect != null) {
                    onToggleThreadSelect!(thread.messages);
                  } else {
                    onToggleSelect!(message);
                  }
                } else {
                  EmailDetailSheet.show(
                    context,
                    thread: thread,
                    activeMailboxRole: inboxState.activeMailboxRole,
                    readCachedBody: readCachedBody,
                    onMarkThreadRead: onMarkThreadRead,
                    onToggleRead: onToggleRead,
                    onThreadAction: onThreadAction,
                    onSingleAction: onSingleAction,
                    onThreadMoveToFolder: onThreadMoveToFolder,
                    onSingleMoveToFolder: onSingleMoveToFolder,
                  );
                }
              },
              onLongPress: (onToggleThreadSelect != null || onToggleSelect != null)
                  ? () {
                      if (onToggleThreadSelect != null) {
                        onToggleThreadSelect!(thread.messages);
                      } else {
                        onToggleSelect!(message);
                      }
                    }
                  : null,
              onToggleStar: () {
                if (onToggleThreadStar != null) {
                  onToggleThreadStar!(thread.messages);
                } else {
                  onToggleStar(message);
                }
              },
            ),
          );
        },
      ),
    );
  }
}
