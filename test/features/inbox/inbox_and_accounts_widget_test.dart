import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mail_forge/app/app.dart';
import 'package:mail_forge/features/accounts/data/datasources/account_local_datasource.dart';
import 'package:mail_forge/features/accounts/domain/entities/auth_method.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/accounts/domain/entities/server_endpoint.dart';
import 'package:mail_forge/features/accounts/presentation/providers/accounts_provider.dart';
import 'package:mail_forge/features/accounts/presentation/providers/email_core_providers.dart';
import 'package:mail_forge/features/inbox/data/datasources/mail_cache_datasource.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_search_query.dart';
import 'package:mail_forge/features/inbox/presentation/providers/inbox_provider.dart';
import 'package:mail_forge/services/email/email_engine.dart';
import 'package:mail_forge/services/email/models/discovered_server_config.dart';
import 'package:mail_forge/services/email/models/email_mailbox.dart';
import 'package:mail_forge/services/email/models/email_message.dart';
import 'package:mail_forge/services/email/models/email_send_request.dart';
import 'package:mail_forge/services/security/account_credentials.dart';
import 'package:mail_forge/services/security/credential_vault.dart';

class _TestVault implements CredentialVault {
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

class _TestEngine implements EmailProtocolEngine {
  _TestEngine(this.messagesByAccount);

  final Map<String, List<EmailMessage>> messagesByAccount;
  String? _currentAccountId;

  @override
  Stream<EmailConnectionState> get connectionStateStream =>
      const Stream<EmailConnectionState>.empty();

  @override
  EmailConnectionState get currentState => EmailConnectionState.connected;

  @override
  Future<void> connect({
    required EmailAccount account,
    required AccountCredentials credentials,
  }) async {
    _currentAccountId = account.id;
  }

  @override
  Future<void> disconnect() async => _currentAccountId = null;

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
  }) async => messagesByAccount[_currentAccountId] ?? const [];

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

EmailAccount _buildAccount(String id, String name, String email) {
  return EmailAccount(
    id: id,
    emailAddress: email,
    displayName: name,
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
  testWidgets(
    'Multi-account switching, Unified Inbox, default selection, and removal',
    (WidgetTester tester) async {
      final localAccounts = InMemoryAccountLocalDataSource();
      final cache = InMemoryMailCacheDataSource();
      final vault = _TestVault();

      final container = ProviderContainer(
        overrides: [
          accountLocalDataSourceProvider.overrideWithValue(localAccounts),
          mailCacheDataSourceProvider.overrideWithValue(cache),
          credentialVaultProvider.overrideWithValue(vault),
          emailEngineFactoryProvider.overrideWithValue(
            () => _TestEngine({
              'acc-1': [
                EmailMessage(
                  sequenceId: 1,
                  uid: 1,
                  subject: 'Work Update',
                  from: const [
                    EmailParticipant(emailAddress: 'boss@work.test'),
                  ],
                  sentAt: DateTime.utc(2026, 12, 8, 10, 0),
                  plainTextBody: 'Please review',
                ),
              ],
              'acc-2': [
                EmailMessage(
                  sequenceId: 1,
                  uid: 2,
                  subject: 'Weekend Plans',
                  from: const [
                    EmailParticipant(emailAddress: 'friend@home.test'),
                  ],
                  sentAt: DateTime.utc(2026, 12, 8, 11, 0),
                  plainTextBody: 'Lunch on Sunday?',
                ),
              ],
            }),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MailForgeApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Add two accounts via AccountsNotifier
      final acc1 = _buildAccount('acc-1', 'Work', 'work@example.com');
      final acc2 = _buildAccount('acc-2', 'Personal', 'home@example.com');
      await container
          .read(accountsProvider.notifier)
          .verifyAndSaveAccount(
            account: acc1,
            credentials: const PasswordCredentials(password: 'pw-1'),
          );
      await container
          .read(accountsProvider.notifier)
          .verifyAndSaveAccount(
            account: acc2,
            credentials: const PasswordCredentials(password: 'pw-2'),
          );
      await tester.pumpAndSettle();

      // Refresh Unified Inbox
      await container.read(inboxProvider.notifier).refresh();
      await tester.pumpAndSettle();

      expect(find.text('Unified Inbox'), findsOneWidget);
      expect(find.text('Work Update'), findsOneWidget);
      expect(find.text('Weekend Plans'), findsOneWidget);

      // Switch to Work account only
      await tester.tap(find.text('Work'));
      await tester.pumpAndSettle();
      expect(find.text('Work Update'), findsOneWidget);
      expect(find.text('Weekend Plans'), findsNothing);

      // Set Personal as default & remove Work
      await container
          .read(accountsProvider.notifier)
          .setDefaultAccount('acc-2');
      await container.read(accountsProvider.notifier).removeAccount('acc-1');
      await tester.pumpAndSettle();

      final remaining = container.read(accountsProvider).value!;
      expect(remaining.length, 1);
      expect(remaining.first.id, 'acc-2');
      expect(remaining.first.isDefault, isTrue);
    },
  );
}
