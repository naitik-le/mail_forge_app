import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mail_forge/core/errors/email_failure.dart';
import 'package:mail_forge/features/accounts/data/datasources/account_local_datasource.dart';
import 'package:mail_forge/features/accounts/domain/entities/auth_method.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/accounts/domain/entities/server_endpoint.dart';
import 'package:mail_forge/features/accounts/presentation/providers/accounts_provider.dart';
import 'package:mail_forge/features/accounts/presentation/providers/email_core_providers.dart';
import 'package:mail_forge/features/inbox/data/datasources/mail_cache_datasource.dart';
import 'package:mail_forge/features/inbox/domain/entities/cached_email_message.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_bulk_action.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_search_filter.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_search_query.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_search_result.dart';
import 'package:mail_forge/features/inbox/domain/repositories/inbox_repository.dart';
import 'package:mail_forge/features/inbox/presentation/providers/email_search_provider.dart';
import 'package:mail_forge/features/sync/domain/entities/account_sync_settings.dart';
import 'package:mail_forge/features/sync/domain/entities/cached_email_body.dart';
import 'package:mail_forge/services/email/models/email_mailbox.dart';

class _StubInboxRepository implements InboxRepository {
  _StubInboxRepository({required this.onSearch});

  final Future<EmailSearchResult> Function(EmailSearchQuery query) onSearch;

  @override
  Future<EmailSearchResult> searchMessages({
    required EmailSearchQuery query,
    required List<EmailAccount> accounts,
  }) => onSearch(query);

  @override
  Future<void> clearAccountCache(String accountId) async {}

  @override
  Future<void> clearOfflineBodies({String? accountId}) async {}

  @override
  Future<EmailFolderOperationResult> executeBulkAction({
    required List<EmailAccount> accounts,
    required List<CachedEmailMessage> messages,
    required EmailBulkAction action,
  }) async => const EmailFolderOperationResult(succeededCount: 0);

  @override
  Future<int> getCachedBodyCount({String? accountId}) async => 0;

  @override
  Future<List<EmailMailbox>> getCachedMailboxes(String accountId) async =>
      const [];

  @override
  Future<List<CachedEmailMessage>> getCachedMessages({
    String? accountId,
    required List<EmailAccount> accounts,
    String mailboxPath = 'INBOX',
  }) async => const [];

  @override
  Future<AccountSyncSettings> getSyncSettings(String accountId) async =>
      AccountSyncSettings(accountId: accountId);

  @override
  Future<CachedEmailBody?> readCachedBody({
    required String accountId,
    required String mailboxPath,
    required String messageKey,
  }) async => null;

  @override
  Future<List<EmailMailbox>> refreshMailboxes(EmailAccount account) async =>
      const [];

  @override
  EmailMailbox? resolveMailboxByRole(
    List<EmailMailbox> mailboxes,
    MailboxRole role,
  ) => null;

  @override
  Future<void> saveSyncSettings(AccountSyncSettings settings) async {}

  @override
  Future<InboxSyncResult> syncAccount({
    required EmailAccount account,
    String mailboxPath = 'INBOX',
    int page = 1,
    int pageSize = 25,
  }) async => const InboxSyncResult(messages: [], syncStates: {});

  @override
  Future<InboxSyncResult> syncUnifiedInbox({
    required List<EmailAccount> accounts,
    String mailboxPath = 'INBOX',
    int page = 1,
    int pageSize = 25,
  }) async => const InboxSyncResult(messages: [], syncStates: {});

  @override
  Future<CachedEmailMessage> updateMessageFlags({
    required EmailAccount account,
    required CachedEmailMessage message,
    bool? isRead,
    bool? isStarred,
  }) async => message;
}

EmailAccount _account(String id, String email) {
  return EmailAccount(
    id: id,
    emailAddress: email,
    displayName: id,
    username: email,
    incomingServer: const ServerEndpointConfig(
      hostname: 'imap.example.com',
      port: 993,
      securityMode: TlsSecurityMode.sslTls,
      isOutgoing: false,
      incomingProtocol: IncomingProtocol.imap,
    ),
    outgoingServer: const ServerEndpointConfig(
      hostname: 'smtp.example.com',
      port: 465,
      securityMode: TlsSecurityMode.sslTls,
      isOutgoing: true,
    ),
    authReference: EmailAuthReference(
      credentialKey: 'cred-$id',
      method: EmailAuthMethod.password,
    ),
  );
}

CachedEmailMessage _msg(String accId, int uid, String subject) {
  return CachedEmailMessage(
    accountId: accId,
    accountEmail: '$accId@example.com',
    accountDisplayName: accId,
    mailboxPath: 'INBOX',
    messageKey: 'uid:$uid',
    sequenceId: uid,
    uid: uid,
    subject: subject,
    senderName: 'Sender',
    senderEmail: 'sender@example.com',
    preview: 'Preview $subject',
    receivedAt: DateTime.utc(2026, 12, 10, 9, uid),
    isRead: false,
    isStarred: false,
    hasAttachments: false,
  );
}

void main() {
  group('EmailSearchNotifier application flows', () {
    test(
      'handles empty accounts, recent search deduplication/cap, loadMore pagination, and clear',
      () async {
        final accountsDs = InMemoryAccountLocalDataSource();
        var failNext = false;

        final stubRepo = _StubInboxRepository(
          onSearch: (query) async {
            if (failNext) {
              throw const ConnectionFailure(message: 'Network lost');
            }
            if (query.page == 1) {
              return EmailSearchResult(
                messages: [
                  _msg('acc-1', 1, 'Result 1 (${query.text})'),
                  _msg('acc-1', 2, 'Result 2 (${query.text})'),
                ],
                origin: SearchResultOrigin.server,
                totalCount: 3,
                hasMore: true,
                note: 'Server search complete',
              );
            }
            return EmailSearchResult(
              messages: [
                _msg('acc-1', 2, 'Result 2 (${query.text})'), // duplicate UID
                _msg('acc-1', 3, 'Result 3 (${query.text})'),
              ],
              origin: SearchResultOrigin.server,
              totalCount: 3,
              hasMore: false,
            );
          },
        );

        final container = ProviderContainer(
          overrides: [
            accountLocalDataSourceProvider.overrideWithValue(accountsDs),
            mailCacheDataSourceProvider.overrideWithValue(
              InMemoryMailCacheDataSource(),
            ),
            inboxRepositoryProvider.overrideWithValue(stubRepo),
          ],
        );
        addTearDown(container.dispose);

        await container.read(accountsProvider.future);
        final notifier = container.read(emailSearchProvider.notifier);

        // No accounts -> returns 0 results without hitting repository
        notifier.updateQueryText('invoice', immediate: true);
        await Future<void>.delayed(Duration.zero);
        expect(container.read(emailSearchProvider).hasSearched, isTrue);
        expect(container.read(emailSearchProvider).totalCount, 0);

        // Add account and reload
        await accountsDs.upsert(_account('acc-1', 'acc-1@example.com'));
        await container.read(accountsProvider.notifier).reload();

        // Set initial context
        notifier.setInitialContext(accountId: 'acc-1', mailboxPath: 'Sent');
        expect(container.read(emailSearchProvider).filter.accountId, 'acc-1');
        expect(container.read(emailSearchProvider).filter.mailboxPath, 'Sent');

        // Execute search and load page 2 (deduplicating UID 2)
        await notifier.applyRecentSearch('budget');
        var state = container.read(emailSearchProvider);
        expect(state.results.length, 2);
        expect(state.hasMore, isTrue);
        expect(state.capabilityNote, 'Server search complete');
        expect(state.recentSearches, ['budget']);

        await notifier.loadMore();
        state = container.read(emailSearchProvider);
        expect(state.currentPage, 2);
        expect(state.results.map((m) => m.uid), [1, 2, 3]);
        expect(state.hasMore, isFalse);

        // Recent searches deduplicate case-insensitively and cap at 8
        for (var i = 1; i <= 9; i++) {
          notifier.updateQueryText('term-$i', immediate: true);
          await Future<void>.delayed(Duration.zero);
        }
        notifier.updateQueryText('TERM-5', immediate: true);
        await Future<void>.delayed(Duration.zero);
        final recents = container.read(emailSearchProvider).recentSearches;
        expect(recents.length, 8);
        expect(recents.first, 'TERM-5');

        // Filter update & clearAllFilters
        notifier.updateFilter(
          const EmailSearchFilter(readStatus: ReadStatusFilter.unread),
        );
        await Future<void>.delayed(Duration.zero);
        expect(
          container.read(emailSearchProvider).filter.readStatus,
          ReadStatusFilter.unread,
        );

        // Search error surfaces mapped message
        failNext = true;
        await notifier.executeSearch();
        expect(
          container.read(emailSearchProvider).errorMessage,
          'Network lost',
        );

        // Clearing query text & filters resets criteria
        notifier.updateQueryText('');
        notifier.clearAllFilters();
        state = container.read(emailSearchProvider);
        expect(state.hasCriteria, isFalse);
        expect(state.hasSearched, isFalse);
        expect(state.results, isEmpty);

        // Removing selected account invalidates filter.accountId
        failNext = false;
        notifier.setInitialContext(accountId: 'acc-1', mailboxPath: 'INBOX');
        await accountsDs.delete('acc-1');
        await container.read(accountsProvider.notifier).reload();
        expect(container.read(emailSearchProvider).filter.accountId, isNull);
        expect(container.read(emailSearchProvider).filter.mailboxPath, isNull);

        notifier.clearSearch();
        expect(container.read(emailSearchProvider).queryText, isEmpty);
      },
    );
  });
}
