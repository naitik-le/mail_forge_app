import 'package:flutter_test/flutter_test.dart';
import 'package:mail_forge/core/errors/email_failure.dart';
import 'package:mail_forge/features/accounts/domain/entities/auth_method.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/accounts/domain/entities/server_endpoint.dart';
import 'package:mail_forge/features/inbox/data/datasources/mail_cache_datasource.dart';
import 'package:mail_forge/features/inbox/data/repositories/inbox_repository_impl.dart';
import 'package:mail_forge/features/inbox/domain/entities/account_sync_state.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_search_query.dart';
import 'package:mail_forge/services/email/email_engine.dart';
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
  }) async {
    _store[credentialKey] = credentials;
  }
}

class _FakeEngine implements EmailProtocolEngine {
  _FakeEngine({
    required this.messagesByAccountId,
    required this.failingAccountIds,
    required this.onConnect,
  });

  final Map<String, List<EmailMessage>> messagesByAccountId;
  final Set<String> failingAccountIds;
  final void Function(String accountId) onConnect;
  String? _connectedAccountId;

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
    onConnect(account.id);
    if (failingAccountIds.contains(account.id)) {
      throw ConnectionFailure(
        message: 'Connection timed out for ${account.emailAddress}',
      );
    }
    _connectedAccountId = account.id;
  }

  @override
  Future<void> disconnect() async {
    _connectedAccountId = null;
  }

  @override
  Future<bool> supportsIdle() async => false;

  @override
  Stream<void> startIdle({EmailMailbox? mailbox}) => const Stream<void>.empty();

  @override
  Future<void> stopIdle() async {}

  @override
  Future<DiscoveredServerConfig?> discoverSettings(String emailAddress) async =>
      null;

  @override
  Future<List<EmailMessage>> fetchMessages({
    int page = 1,
    int pageSize = 25,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 10));
    return messagesByAccountId[_connectedAccountId] ?? const [];
  }

  @override
  Future<List<EmailMailbox>> listMailboxes() async => const [
    EmailMailbox(name: 'INBOX', encodedPath: 'INBOX', role: MailboxRole.inbox),
  ];

  @override
  Future<void> reconnect() async {}

  @override
  Future<EmailMailbox> selectMailbox(EmailMailbox mailbox) async => mailbox;

  @override
  Future<void> sendEmail({
    required EmailAccount account,
    required AccountCredentials credentials,
    required EmailSendRequest request,
  }) async {}

  @override
  Future<void> updateMessageFlags({
    required int sequenceId,
    int? uid,
    bool? isRead,
    bool? isStarred,
  }) async {}

  @override
  Future<void> updateMultipleMessageFlags({
    required List<int> sequenceIds,
    List<int>? uids,
    bool? isRead,
    bool? isStarred,
  }) async {}

  @override
  Future<EmailSearchPage> searchMessages({
    required EmailSearchQuery query,
    EmailMailbox? mailbox,
  }) async => const EmailSearchPage(messages: [], totalCount: 0, hasMore: false);

  @override
  Future<void> moveMessages({
    required List<int> sequenceIds,
    List<int>? uids,
    required String targetMailboxPath,
  }) async {}

  @override
  Future<void> deleteMessages({
    required List<int> sequenceIds,
    List<int>? uids,
    bool permanent = false,
  }) async {}

  @override
  Future<void> verifyConnection({
    required EmailAccount account,
    required AccountCredentials credentials,
  }) async {}
}

EmailAccount _account(String id, String email) {
  return EmailAccount(
    id: id,
    emailAddress: email,
    displayName: id.toUpperCase(),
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

void main() {
  group('InboxRepositoryImpl', () {
    test(
      'isolates accounts, deduplicates, sorts by timestamp, and survives single-account failure',
      () async {
        final vault = _FakeVault();
        final cache = InMemoryMailCacheDataSource();
        final accA = _account('a', 'alice@example.com');
        final accB = _account('b', 'bob@example.com');

        await vault.storeCredentials(
          credentialKey: accA.authReference.credentialKey,
          credentials: const PasswordCredentials(password: 'test-pw-a'),
        );
        await vault.storeCredentials(
          credentialKey: accB.authReference.credentialKey,
          credentials: const PasswordCredentials(password: 'test-pw-b'),
        );

        final repo = InboxRepositoryImpl(
          cacheDataSource: cache,
          authSessionCoordinator: AuthSessionCoordinator(
            credentialVault: vault,
          ),
          engineFactory: () => _FakeEngine(
            failingAccountIds: {'b'},
            onConnect: (_) {},
            messagesByAccountId: {
              'a': [
                EmailMessage(
                  sequenceId: 1,
                  uid: 101,
                  subject: 'Older',
                  from: const [
                    EmailParticipant(emailAddress: 's1@example.com'),
                  ],
                  sentAt: DateTime.utc(2026, 12, 8, 9, 0),
                  plainTextBody: 'First message',
                ),
                EmailMessage(
                  sequenceId: 2,
                  uid: 102,
                  subject: 'Newer',
                  from: const [
                    EmailParticipant(emailAddress: 's2@example.com'),
                  ],
                  sentAt: DateTime.utc(2026, 12, 8, 11, 0),
                  htmlBody:
                      '<script>alert(1)</script><p>Safe <b>preview</b></p>',
                ),
                // Duplicate UID on same account should deduplicate cleanly
                EmailMessage(
                  sequenceId: 2,
                  uid: 102,
                  subject: 'Newer',
                  from: const [
                    EmailParticipant(emailAddress: 's2@example.com'),
                  ],
                  sentAt: DateTime.utc(2026, 12, 8, 11, 0),
                  htmlBody: '<p>Safe <b>preview</b></p>',
                ),
              ],
            },
          ),
        );

        final unified = await repo.syncUnifiedInbox(accounts: [accA, accB]);

        // Account B failed, but Account A's messages are still displayed.
        expect(unified.syncStates['a']?.status, AccountSyncStatus.success);
        expect(unified.syncStates['b']?.status, AccountSyncStatus.offline);
        expect(unified.messages.length, 2);

        // Sorted newest first.
        expect(unified.messages.first.subject, 'Newer');
        expect(unified.messages.last.subject, 'Older');

        // HTML script tags stripped from preview.
        expect(unified.messages.first.preview, isNot(contains('alert(1)')));
        expect(unified.messages.first.preview, contains('Safe preview'));

        // Account B's isolated cache remains empty.
        final bobMessages = await repo.getCachedMessages(
          accountId: 'b',
          accounts: [accA, accB],
        );
        expect(bobMessages, isEmpty);
      },
    );

    test(
      'prevents duplicate concurrent sync requests for same account',
      () async {
        final vault = _FakeVault();
        final cache = InMemoryMailCacheDataSource();
        final accA = _account('a', 'alice@example.com');
        await vault.storeCredentials(
          credentialKey: accA.authReference.credentialKey,
          credentials: const PasswordCredentials(password: 'test-pw-a'),
        );

        var connectCount = 0;
        final repo = InboxRepositoryImpl(
          cacheDataSource: cache,
          authSessionCoordinator: AuthSessionCoordinator(
            credentialVault: vault,
          ),
          engineFactory: () => _FakeEngine(
            failingAccountIds: const {},
            onConnect: (_) => connectCount++,
            messagesByAccountId: const {'a': []},
          ),
        );

        await Future.wait([
          repo.syncAccount(account: accA),
          repo.syncAccount(account: accA),
        ]);

        expect(connectCount, 1);
      },
    );
  });
}
