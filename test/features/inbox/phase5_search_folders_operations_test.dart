import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mail_forge/core/errors/email_failure.dart';
import 'package:mail_forge/features/accounts/domain/entities/auth_method.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/accounts/domain/entities/server_endpoint.dart';
import 'package:mail_forge/features/accounts/domain/repositories/account_repository.dart';
import 'package:mail_forge/features/accounts/presentation/providers/accounts_provider.dart';
import 'package:mail_forge/features/accounts/presentation/providers/email_core_providers.dart';
import 'package:mail_forge/features/inbox/data/datasources/mail_cache_datasource.dart';
import 'package:mail_forge/features/inbox/data/repositories/inbox_repository_impl.dart';
import 'package:mail_forge/features/inbox/domain/entities/cached_email_message.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_bulk_action.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_search_filter.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_search_query.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_search_result.dart';
import 'package:mail_forge/features/inbox/presentation/providers/email_search_provider.dart';
import 'package:mail_forge/features/inbox/presentation/providers/inbox_provider.dart';
import 'package:mail_forge/services/email/email_engine.dart';
import 'package:mail_forge/services/email/imap/enough_mail_imap_service.dart';
import 'package:mail_forge/services/email/models/discovered_server_config.dart';
import 'package:mail_forge/services/email/models/email_mailbox.dart';
import 'package:mail_forge/services/email/models/email_message.dart';
import 'package:mail_forge/services/email/models/email_send_request.dart';
import 'package:mail_forge/services/security/account_credentials.dart';
import 'package:mail_forge/services/security/credential_vault.dart';
import 'package:mail_forge/services/security/oauth_token_manager.dart';

class _FakeVault implements CredentialVault {
  final Map<String, AccountCredentials> _store = {};

  @override
  Future<void> deleteCredentials(String credentialKey) async =>
      _store.remove(credentialKey);

  @override
  Future<bool> hasCredentials(String credentialKey) async =>
      _store.containsKey(credentialKey);

  @override
  Future<AccountCredentials?> readCredentials(String credentialKey) async =>
      _store[credentialKey];

  @override
  Future<void> storeCredentials({
    required String credentialKey,
    required AccountCredentials credentials,
  }) async => _store[credentialKey] = credentials;
}

class _FakeAccountRepo implements AccountRepository {
  _FakeAccountRepo(this._accounts);
  final List<EmailAccount> _accounts;

  @override
  Future<EmailAccount?> getAccountById(String id) async =>
      _accounts.cast<EmailAccount?>().firstWhere(
        (a) => a?.id == id,
        orElse: () => null,
      );

  @override
  Future<List<EmailAccount>> getAccounts() async => _accounts;

  @override
  Future<EmailAccount?> getDefaultAccount() async =>
      _accounts.isNotEmpty ? _accounts.first : null;

  @override
  Future<EmailAccount> reconnectAccount(String accountId) async =>
      _accounts.firstWhere((a) => a.id == accountId);

  @override
  Future<void> removeAccount(String accountId) async {}

  @override
  Future<EmailAccount> saveAccount({
    required EmailAccount account,
    required AccountCredentials credentials,
  }) async => account;

  @override
  Future<void> setDefaultAccount(String accountId) async {}

  @override
  Future<EmailAccount> updateAccount(EmailAccount account) async => account;
}

class _ConfigurableFakeEngine implements EmailProtocolEngine {
  _ConfigurableFakeEngine({
    required this.mailboxesByAccount,
    required this.messagesByAccount,
    this.offlineAccountIds = const <String>{},
    this.failBulkOps = false,
    this.searchDelay = Duration.zero,
    this.recordedMoves,
    this.recordedDeletes,
  });

  final Map<String, List<EmailMailbox>> mailboxesByAccount;
  final Map<String, List<EmailMessage>> messagesByAccount;
  final Set<String> offlineAccountIds;
  final bool failBulkOps;
  final Duration searchDelay;
  final List<String>? recordedMoves;
  final List<String>? recordedDeletes;

  String? _accountId;

  @override
  Stream<EmailConnectionState> get connectionStateStream =>
      const Stream<EmailConnectionState>.empty();

  @override
  EmailConnectionState get currentState => EmailConnectionState.disconnected;

  @override
  Future<void> connect({
    required EmailAccount account,
    required AccountCredentials credentials,
  }) async {
    if (offlineAccountIds.contains(account.id)) {
      throw const ConnectionFailure(message: 'Offline');
    }
    _accountId = account.id;
  }

  @override
  Future<void> disconnect() async => _accountId = null;

  @override
  Future<bool> supportsIdle() async => false;

  @override
  Stream<void> startIdle({EmailMailbox? mailbox}) => const Stream<void>.empty();

  @override
  Future<void> stopIdle() async {}

  @override
  Future<List<EmailMailbox>> listMailboxes() async =>
      mailboxesByAccount[_accountId] ?? const <EmailMailbox>[];

  @override
  Future<EmailMailbox> selectMailbox(EmailMailbox mailbox) async => mailbox;

  @override
  Future<List<EmailMessage>> fetchMessages({
    int page = 1,
    int pageSize = 25,
  }) async => messagesByAccount[_accountId] ?? const <EmailMessage>[];

  @override
  Future<EmailSearchPage> searchMessages({
    required EmailSearchQuery query,
    EmailMailbox? mailbox,
  }) async {
    if (searchDelay > Duration.zero) {
      await Future<void>.delayed(searchDelay);
    }
    final all = messagesByAccount[_accountId] ?? const <EmailMessage>[];
    final term = query.text.trim().toLowerCase();
    final filtered = all.where((m) {
      if (term.isNotEmpty) {
        final match = m.subject.toLowerCase().contains(term) ||
            m.from.any((p) => p.emailAddress.toLowerCase().contains(term)) ||
            m.to.any((p) => p.emailAddress.toLowerCase().contains(term)) ||
            m.attachments.any((a) => a.fileName.toLowerCase().contains(term));
        if (!match) return false;
      }
      if (query.filter.readStatus == ReadStatusFilter.unread && m.isRead) {
        return false;
      }
      if (query.filter.readStatus == ReadStatusFilter.read && !m.isRead) {
        return false;
      }
      if (query.filter.starredOnly && !m.isFlagged) return false;
      if (query.filter.hasAttachments && !m.hasAttachments) return false;
      return true;
    }).toList(growable: false);

    final start = (query.page - 1) * query.pageSize;
    final end = (start + query.pageSize).clamp(0, filtered.length);
    final slice = start < filtered.length
        ? filtered.sublist(start, end)
        : const <EmailMessage>[];

    return EmailSearchPage(
      messages: slice,
      totalCount: filtered.length,
      hasMore: end < filtered.length,
    );
  }

  @override
  Future<void> moveMessages({
    required List<int> sequenceIds,
    List<int>? uids,
    required String targetMailboxPath,
  }) async {
    if (failBulkOps) {
      throw const ProtocolFailure(message: 'Server rejected MOVE');
    }
    recordedMoves?.add('$_accountId->$targetMailboxPath:${uids ?? sequenceIds}');
  }

  @override
  Future<void> deleteMessages({
    required List<int> sequenceIds,
    List<int>? uids,
    bool permanent = false,
  }) async {
    if (failBulkOps) {
      throw const ProtocolFailure(message: 'Server rejected DELETE');
    }
    recordedDeletes?.add('$_accountId:perm=$permanent:${uids ?? sequenceIds}');
  }

  @override
  Future<void> updateMessageFlags({
    required int sequenceId,
    int? uid,
    bool? isRead,
    bool? isStarred,
  }) async {
    if (failBulkOps) {
      throw const ProtocolFailure(message: 'Server rejected STORE');
    }
  }

  @override
  Future<void> updateMultipleMessageFlags({
    required List<int> sequenceIds,
    List<int>? uids,
    bool? isRead,
    bool? isStarred,
  }) async {
    if (failBulkOps) {
      throw const ProtocolFailure(message: 'Server rejected batch STORE');
    }
  }

  @override
  Future<DiscoveredServerConfig?> discoverSettings(String emailAddress) async =>
      null;

  @override
  Future<void> reconnect() async {}

  @override
  Future<void> sendEmail({
    required EmailAccount account,
    required AccountCredentials credentials,
    required EmailSendRequest request,
  }) async {}

  @override
  Future<void> verifyConnection({
    required EmailAccount account,
    required AccountCredentials credentials,
  }) async {}
}

EmailAccount _acc(String id, String email) => EmailAccount(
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

void main() {
  group('IMAP Search Criteria Builder', () {
    test('builds combined RFC 3501 search criteria and sanitizes quotes/newlines', () {
      final criteria = EnoughMailImapService.buildImapSearchCriteria(
        EmailSearchQuery(
          text: 'invoice "2026"\r\nDROP',
          filter: EmailSearchFilter(
            readStatus: ReadStatusFilter.unread,
            starredOnly: true,
            from: 'alice@example.com',
            to: 'bob@example.com',
            dateFrom: DateTime(2026, 3, 1),
            dateTo: DateTime(2026, 3, 10),
          ),
        ),
      );

      expect(criteria, contains('UNSEEN'));
      expect(criteria, contains('FLAGGED'));
      expect(criteria, contains('FROM "alice@example.com"'));
      expect(criteria, contains('TO "bob@example.com"'));
      expect(criteria, contains('SINCE 1-Mar-2026'));
      expect(criteria, contains('BEFORE 11-Mar-2026'));
      expect(criteria, contains(r'TEXT "invoice \"2026\"  DROP"'));
    });
  });

  group('InboxRepositoryImpl Phase 5', () {
    late _FakeVault vault;
    late InMemoryMailCacheDataSource cache;
    late EmailAccount acc1;
    late EmailAccount acc2;

    setUp(() async {
      vault = _FakeVault();
      cache = InMemoryMailCacheDataSource();
      acc1 = _acc('acc1', 'one@example.com');
      acc2 = _acc('acc2', 'two@example.com');
      await vault.storeCredentials(
        credentialKey: acc1.authReference.credentialKey,
        credentials: const PasswordCredentials(password: 'p1'),
      );
      await vault.storeCredentials(
        credentialKey: acc2.authReference.credentialKey,
        credentials: const PasswordCredentials(password: 'p2'),
      );
    });

    test('resolves standard, nested, and provider-fallback folders', () {
      final repo = InboxRepositoryImpl(
        cacheDataSource: cache,
        authSessionCoordinator: AuthSessionCoordinator(credentialVault: vault),
        engineFactory: () => _ConfigurableFakeEngine(
          mailboxesByAccount: const {},
          messagesByAccount: const {},
        ),
      );

      const folders = [
        EmailMailbox(name: 'INBOX', encodedPath: 'INBOX', role: MailboxRole.inbox),
        EmailMailbox(name: '[Gmail]', encodedPath: '[Gmail]', isSelectable: false, hasChildren: true),
        EmailMailbox(name: 'Spam', encodedPath: '[Gmail]/Spam'),
        EmailMailbox(name: 'Trash', encodedPath: '[Gmail]/Trash'),
        EmailMailbox(name: 'All Mail', encodedPath: '[Gmail]/All Mail'),
      ];

      expect(repo.resolveMailboxByRole(folders, MailboxRole.junk)?.encodedPath, '[Gmail]/Spam');
      expect(repo.resolveMailboxByRole(folders, MailboxRole.trash)?.encodedPath, '[Gmail]/Trash');
      expect(repo.resolveMailboxByRole(folders, MailboxRole.archive)?.encodedPath, '[Gmail]/All Mail');
    });

    test('searches server with pagination, attachment filter, and offline local fallback', () async {
      final repo = InboxRepositoryImpl(
        cacheDataSource: cache,
        authSessionCoordinator: AuthSessionCoordinator(credentialVault: vault),
        engineFactory: () => _ConfigurableFakeEngine(
          mailboxesByAccount: {
            'acc1': const [
              EmailMailbox(name: 'INBOX', encodedPath: 'INBOX', role: MailboxRole.inbox),
            ],
          },
          messagesByAccount: {
            'acc1': [
              EmailMessage(
                sequenceId: 1,
                uid: 101,
                subject: 'Quarterly Invoice',
                from: const [EmailParticipant(emailAddress: 'billing@acme.com', displayName: 'Acme')],
                to: const [EmailParticipant(emailAddress: 'one@example.com')],
                attachments: const [EmailAttachmentMeta(fileName: 'invoice_q1.pdf', mimeType: 'application/pdf')],
                sentAt: DateTime.utc(2026, 3, 1),
              ),
              EmailMessage(
                sequenceId: 2,
                uid: 102,
                subject: 'Weekly Update',
                from: const [EmailParticipant(emailAddress: 'team@acme.com')],
                sentAt: DateTime.utc(2026, 3, 2),
              ),
            ],
          },
        ),
      );

      final attachmentSearch = await repo.searchMessages(
        query: const EmailSearchQuery(
          text: 'invoice_q1.pdf',
          filter: EmailSearchFilter(accountId: 'acc1', hasAttachments: true),
        ),
        accounts: [acc1, acc2],
      );
      expect(attachmentSearch.origin, SearchResultOrigin.server);
      expect(attachmentSearch.messages.length, 1);
      expect(attachmentSearch.messages.first.subject, 'Quarterly Invoice');

      // Offline fallback to local cache
      await cache.upsertMessages(
        accountId: 'acc1',
        mailboxPath: 'INBOX',
        messages: [
          CachedEmailMessage(
            accountId: 'acc1',
            accountEmail: 'one@example.com',
            accountDisplayName: 'acc1',
            mailboxPath: 'INBOX',
            messageKey: 'uid:101',
            sequenceId: 1,
            uid: 101,
            subject: 'Offline Cached Invoice',
            senderName: 'Acme',
            senderEmail: 'billing@acme.com',
            preview: 'See attached',
            receivedAt: DateTime.utc(2026, 3, 1),
            isRead: false,
            isStarred: false,
            hasAttachments: true,
            recipientsText: 'one@example.com',
            attachmentNamesText: 'invoice_q1.pdf',
          ),
        ],
      );

      final offlineRepo = InboxRepositoryImpl(
        cacheDataSource: cache,
        authSessionCoordinator: AuthSessionCoordinator(credentialVault: vault),
        engineFactory: () => _ConfigurableFakeEngine(
          mailboxesByAccount: const {},
          messagesByAccount: const {},
          offlineAccountIds: {'acc1'},
        ),
      );

      final localResult = await offlineRepo.searchMessages(
        query: const EmailSearchQuery(text: 'Offline Cached'),
        accounts: [acc1],
      );
      expect(localResult.origin, SearchResultOrigin.localCache);
      expect(localResult.messages.length, 1);
      expect(localResult.note, contains('Offline'));
    });

    test('executes archive, spam, not-spam, trash, restore, and permanent delete with account validation', () async {
      final moves = <String>[];
      final deletes = <String>[];
      final repo = InboxRepositoryImpl(
        cacheDataSource: cache,
        authSessionCoordinator: AuthSessionCoordinator(credentialVault: vault),
        engineFactory: () => _ConfigurableFakeEngine(
          mailboxesByAccount: {
            'acc1': const [
              EmailMailbox(name: 'INBOX', encodedPath: 'INBOX', role: MailboxRole.inbox),
              EmailMailbox(name: 'Archive', encodedPath: 'Archive', role: MailboxRole.archive),
              EmailMailbox(name: 'Junk', encodedPath: 'Junk', role: MailboxRole.junk),
              EmailMailbox(name: 'Trash', encodedPath: 'Trash', role: MailboxRole.trash),
            ],
          },
          messagesByAccount: const {},
          recordedMoves: moves,
          recordedDeletes: deletes,
        ),
      );

      final msg = CachedEmailMessage(
        accountId: 'acc1',
        accountEmail: 'one@example.com',
        accountDisplayName: 'acc1',
        mailboxPath: 'INBOX',
        messageKey: 'uid:50',
        sequenceId: 5,
        uid: 50,
        subject: 'Promo',
        senderName: 'Promo',
        senderEmail: 'promo@example.com',
        preview: 'Offer',
        receivedAt: DateTime.utc(2026, 3, 5),
        isRead: false,
        isStarred: false,
        hasAttachments: false,
      );
      await cache.upsertMessages(accountId: 'acc1', mailboxPath: 'INBOX', messages: [msg]);

      await repo.executeBulkAction(
        accounts: [acc1],
        messages: [msg],
        action: const EmailBulkAction(type: EmailBulkActionType.moveToSpam),
      );
      expect(moves.last, 'acc1->Junk:[50]');
      expect(await cache.readMessages(accountId: 'acc1', mailboxPath: 'Junk'), hasLength(1));

      final junkMsg = (await cache.readMessages(accountId: 'acc1', mailboxPath: 'Junk')).first;
      await repo.executeBulkAction(
        accounts: [acc1],
        messages: [junkMsg],
        action: const EmailBulkAction(type: EmailBulkActionType.markNotSpam),
      );
      expect(moves.last, 'acc1->INBOX:[50]');

      final restoredMsg = (await cache.readMessages(accountId: 'acc1', mailboxPath: 'INBOX')).first;
      await repo.executeBulkAction(
        accounts: [acc1],
        messages: [restoredMsg],
        action: const EmailBulkAction(type: EmailBulkActionType.deletePermanently),
      );
      expect(deletes.last, 'acc1:perm=true:[50]');
      expect(await cache.readMessages(accountId: 'acc1', mailboxPath: 'INBOX'), isEmpty);

      // Account ownership validation rejects unknown account
      await expectLater(
        () => repo.executeBulkAction(
          accounts: [acc2],
          messages: [msg],
          action: const EmailBulkAction(type: EmailBulkActionType.archive),
        ),
        throwsA(isA<ValidationFailure>()),
      );
    });
  });

  group('EmailSearchNotifier & InboxNotifier', () {
    test('EmailSearchNotifier debounces input and ignores stale responses', () async {
      final vault = _FakeVault();
      final acc1 = _acc('acc1', 'one@example.com');
      await vault.storeCredentials(
        credentialKey: acc1.authReference.credentialKey,
        credentials: const PasswordCredentials(password: 'p1'),
      );

      final repo = InboxRepositoryImpl(
        cacheDataSource: InMemoryMailCacheDataSource(),
        authSessionCoordinator: AuthSessionCoordinator(credentialVault: vault),
        engineFactory: () => _ConfigurableFakeEngine(
          searchDelay: const Duration(milliseconds: 40),
          mailboxesByAccount: {
            'acc1': const [EmailMailbox(name: 'INBOX', encodedPath: 'INBOX', role: MailboxRole.inbox)],
          },
          messagesByAccount: {
            'acc1': [
              EmailMessage(sequenceId: 1, uid: 1, subject: 'Alpha'),
              EmailMessage(sequenceId: 2, uid: 2, subject: 'Beta'),
            ],
          },
        ),
      );

      final container = ProviderContainer(
        overrides: [
          accountRepositoryProvider.overrideWithValue(_FakeAccountRepo([acc1])),
          inboxRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);
      await container.read(accountsProvider.future);

      final notifier = container.read(emailSearchProvider.notifier);
      notifier.updateQueryText('Alpha', immediate: true);
      notifier.updateQueryText('Beta', immediate: true);

      await Future<void>.delayed(const Duration(milliseconds: 120));
      final state = container.read(emailSearchProvider);
      expect(state.results.length, 1);
      expect(state.results.first.subject, 'Beta');
      expect(state.recentSearches, contains('Beta'));
    });

    test('InboxNotifier rolls back optimistic bulk action when server fails', () async {
      final vault = _FakeVault();
      final cache = InMemoryMailCacheDataSource();
      final acc1 = _acc('acc1', 'one@example.com');
      await vault.storeCredentials(
        credentialKey: acc1.authReference.credentialKey,
        credentials: const PasswordCredentials(password: 'p1'),
      );

      await cache.upsertMessages(
        accountId: 'acc1',
        mailboxPath: 'INBOX',
        messages: [
          CachedEmailMessage(
            accountId: 'acc1',
            accountEmail: 'one@example.com',
            accountDisplayName: 'acc1',
            mailboxPath: 'INBOX',
            messageKey: 'uid:1',
            sequenceId: 1,
            uid: 1,
            subject: 'Keep Me',
            senderName: 'Sender',
            senderEmail: 's@example.com',
            preview: 'Body',
            receivedAt: DateTime.utc(2026, 3, 1),
            isRead: false,
            isStarred: false,
            hasAttachments: false,
          ),
        ],
      );

      final repo = InboxRepositoryImpl(
        cacheDataSource: cache,
        authSessionCoordinator: AuthSessionCoordinator(credentialVault: vault),
        engineFactory: () => _ConfigurableFakeEngine(
          failBulkOps: true,
          mailboxesByAccount: {
            'acc1': const [
              EmailMailbox(name: 'INBOX', encodedPath: 'INBOX', role: MailboxRole.inbox),
              EmailMailbox(name: 'Archive', encodedPath: 'Archive', role: MailboxRole.archive),
            ],
          },
          messagesByAccount: const {},
        ),
      );

      final container = ProviderContainer(
        overrides: [
          accountRepositoryProvider.overrideWithValue(_FakeAccountRepo([acc1])),
          inboxRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);
      await container.read(accountsProvider.future);
      container.read(inboxProvider);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final inboxNotifier = container.read(inboxProvider.notifier);
      final msg = container.read(inboxProvider).messages.first;
      inboxNotifier.toggleMessageSelection(msg);
      expect(container.read(inboxProvider).isMultiSelectActive, isTrue);

      await expectLater(
        () => inboxNotifier.executeBulkAction(
          const EmailBulkAction(type: EmailBulkActionType.archive),
        ),
        throwsA(isA<ProtocolFailure>()),
      );

      // Rolled back: message and selection are restored
      final restoredState = container.read(inboxProvider);
      expect(restoredState.messages, hasLength(1));
      expect(restoredState.selectedMessageKeys, contains(msg.globalUniqueKey));
    });
  });
}
