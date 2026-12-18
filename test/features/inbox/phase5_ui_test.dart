import 'package:flutter/material.dart';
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
import 'package:mail_forge/features/inbox/domain/entities/cached_email_message.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_search_query.dart';
import 'package:mail_forge/features/inbox/presentation/providers/inbox_provider.dart';
import 'package:mail_forge/features/inbox/presentation/screens/email_search_screen.dart';
import 'package:mail_forge/features/inbox/presentation/widgets/mailbox_drawer.dart';
import 'package:mail_forge/services/email/email_engine.dart';
import 'package:mail_forge/services/email/models/discovered_server_config.dart';
import 'package:mail_forge/services/email/models/email_mailbox.dart';
import 'package:mail_forge/services/email/models/email_message.dart';
import 'package:mail_forge/services/email/models/email_send_request.dart';
import 'package:mail_forge/services/security/account_credentials.dart';
import 'package:mail_forge/services/security/credential_vault.dart';

class _UiVault implements CredentialVault {
  @override
  Future<void> deleteCredentials(String credentialKey) async {}

  @override
  Future<bool> hasCredentials(String credentialKey) async => true;

  @override
  Future<AccountCredentials?> readCredentials(String credentialKey) async =>
      const PasswordCredentials(password: 'secret');

  @override
  Future<void> storeCredentials({
    required String credentialKey,
    required AccountCredentials credentials,
  }) async {}
}

class _UiEngine implements EmailProtocolEngine {
  @override
  Stream<EmailConnectionState> get connectionStateStream =>
      const Stream<EmailConnectionState>.empty();

  @override
  EmailConnectionState get currentState => EmailConnectionState.disconnected;

  @override
  Future<void> connect({
    required EmailAccount account,
    required AccountCredentials credentials,
  }) async {}

  @override
  Future<void> deleteMessages({
    required List<int> sequenceIds,
    List<int>? uids,
    bool permanent = false,
  }) async {}

  @override
  Future<void> disconnect() async {}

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
  }) async => const [];

  @override
  Future<List<EmailMailbox>> listMailboxes() async => const [
    EmailMailbox(name: 'INBOX', encodedPath: 'INBOX', role: MailboxRole.inbox, unreadCount: 2),
    EmailMailbox(name: 'Spam', encodedPath: 'Junk', role: MailboxRole.junk, unreadCount: 1),
    EmailMailbox(name: 'Trash', encodedPath: 'Trash', role: MailboxRole.trash),
  ];

  @override
  Future<void> moveMessages({
    required List<int> sequenceIds,
    List<int>? uids,
    required String targetMailboxPath,
  }) async {}

  @override
  Future<void> reconnect() async {}

  @override
  Future<EmailSearchPage> searchMessages({
    required EmailSearchQuery query,
    EmailMailbox? mailbox,
  }) async => EmailSearchPage(
    messages: [
      EmailMessage(
        sequenceId: 1,
        uid: 10,
        subject: 'Matched Query Subject',
        from: const [EmailParticipant(emailAddress: 'alice@example.com', displayName: 'Alice')],
        sentAt: DateTime.utc(2026, 3, 1),
      ),
    ],
    totalCount: 1,
    hasMore: false,
  );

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
  Future<void> verifyConnection({
    required EmailAccount account,
    required AccountCredentials credentials,
  }) async {}
}

EmailAccount _buildAcc() => const EmailAccount(
  id: 'acc-1',
  emailAddress: 'me@example.com',
  displayName: 'Me',
  username: 'me@example.com',
  incomingServer: ServerEndpointConfig(
    hostname: 'imap.example.com',
    port: 993,
    securityMode: TlsSecurityMode.sslTls,
    isOutgoing: false,
    incomingProtocol: IncomingProtocol.imap,
  ),
  outgoingServer: ServerEndpointConfig(
    hostname: 'smtp.example.com',
    port: 465,
    securityMode: TlsSecurityMode.sslTls,
    isOutgoing: true,
  ),
  authReference: EmailAuthReference(
    credentialKey: 'cred-1',
    method: EmailAuthMethod.password,
  ),
);

void main() {
  testWidgets('MailboxDrawer renders standard, nested, and unread count badges', (tester) async {
    String? selectedPath;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MailboxDrawer(
            accounts: [_buildAcc()],
            isUnified: false,
            selectedAccountId: 'acc-1',
            selectedMailboxPath: 'INBOX',
            mailboxes: const [
              EmailMailbox(name: 'INBOX', encodedPath: 'INBOX', role: MailboxRole.inbox, unreadCount: 4),
              EmailMailbox(name: 'Spam', encodedPath: 'Junk', role: MailboxRole.junk, unreadCount: 2),
              EmailMailbox(name: 'Receipts', encodedPath: 'Work/Receipts', role: MailboxRole.other),
            ],
            isRefreshingMailboxes: false,
            onSelectUnified: () {},
            onSelectAccount: (_) {},
            onSelectMailbox: (path) => selectedPath = path,
            onRefreshMailboxes: () {},
          ),
        ),
      ),
    );

    expect(find.text('INBOX'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(find.text('Spam'), findsOneWidget);
    expect(find.text('Receipts'), findsOneWidget);

    await tester.tap(find.text('Spam'));
    await tester.pumpAndSettle();
    expect(selectedPath, 'Junk');
  });

  testWidgets('EmailSearchScreen renders search, filter sheet, and results in dark theme', (tester) async {
    final accountDs = InMemoryAccountLocalDataSource();
    await accountDs.upsert(_buildAcc());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          accountLocalDataSourceProvider.overrideWithValue(accountDs),
          mailCacheDataSourceProvider.overrideWithValue(InMemoryMailCacheDataSource()),
          credentialVaultProvider.overrideWithValue(_UiVault()),
          emailEngineFactoryProvider.overrideWithValue(() => _UiEngine()),
        ],
        child: MaterialApp(
          theme: ThemeData.dark(),
          home: const EmailSearchScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Search your emails'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.tune_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Search Filters'), findsOneWidget);

    await tester.tap(find.text('Starred'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply Filters'));
    await tester.pumpAndSettle();

    expect(find.text('Matched Query Subject'), findsOneWidget);
    expect(find.text('1 result'), findsOneWidget);
  });

  testWidgets('InboxHomeScreen multi-select shows BulkActionBar on small screen', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final accountDs = InMemoryAccountLocalDataSource();
    await accountDs.upsert(_buildAcc());
    final cache = InMemoryMailCacheDataSource();
    await cache.upsertMessages(
      accountId: 'acc-1',
      mailboxPath: 'INBOX',
      messages: [
        CachedEmailMessage(
          accountId: 'acc-1',
          accountEmail: 'me@example.com',
          accountDisplayName: 'Me',
          mailboxPath: 'INBOX',
          messageKey: 'uid:1',
          sequenceId: 1,
          uid: 1,
          subject: 'Selectable Email',
          senderName: 'Bob',
          senderEmail: 'bob@example.com',
          preview: 'Hello',
          receivedAt: DateTime.utc(2026, 3, 1),
          isRead: false,
          isStarred: false,
          hasAttachments: false,
        ),
      ],
    );

    final container = ProviderContainer(
      overrides: [
        accountLocalDataSourceProvider.overrideWithValue(accountDs),
        mailCacheDataSourceProvider.overrideWithValue(cache),
        credentialVaultProvider.overrideWithValue(_UiVault()),
        emailEngineFactoryProvider.overrideWithValue(() => _UiEngine()),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MailForgeApp(),
      ),
    );
    await container.read(accountsProvider.future);
    await tester.pumpAndSettle();

    await tester.longPress(find.text('Selectable Email'));
    await tester.pumpAndSettle();

    expect(find.text('1 selected'), findsOneWidget);
    expect(find.text('Archive'), findsOneWidget);
    expect(find.text('Spam'), findsOneWidget);
    expect(find.text('Trash'), findsOneWidget);
    expect(container.read(inboxProvider).isMultiSelectActive, isTrue);
  });
}
