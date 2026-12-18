import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mail_forge/app/app_router.dart';
import 'package:mail_forge/core/theme/app_theme.dart';
import 'package:mail_forge/features/accounts/data/datasources/account_local_datasource.dart';
import 'package:mail_forge/features/accounts/domain/entities/auth_method.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/accounts/domain/entities/server_endpoint.dart';
import 'package:mail_forge/features/accounts/presentation/providers/email_core_providers.dart';
import 'package:mail_forge/features/compose/data/datasources/draft_local_datasource.dart';
import 'package:mail_forge/features/compose/presentation/providers/compose_providers.dart';
import 'package:mail_forge/features/compose/presentation/screens/compose_screen.dart';
import 'package:mail_forge/features/inbox/data/datasources/mail_cache_datasource.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_search_query.dart';
import 'package:mail_forge/features/inbox/presentation/screens/email_search_screen.dart';
import 'package:mail_forge/features/sync/domain/entities/cached_email_body.dart';
import 'package:mail_forge/services/email/email_engine.dart';
import 'package:mail_forge/services/email/models/discovered_server_config.dart';
import 'package:mail_forge/services/email/models/email_mailbox.dart';
import 'package:mail_forge/services/email/models/email_message.dart';
import 'package:mail_forge/services/email/models/email_send_request.dart';
import 'package:mail_forge/services/security/account_credentials.dart';
import 'package:mail_forge/services/security/credential_vault.dart';

class _SearchVault implements CredentialVault {
  @override
  Future<void> deleteCredentials(String credentialKey) async {}

  @override
  Future<bool> hasCredentials(String credentialKey) async => true;

  @override
  Future<AccountCredentials?> readCredentials(String credentialKey) async =>
      const PasswordCredentials(password: 'pw');

  @override
  Future<void> storeCredentials({
    required String credentialKey,
    required AccountCredentials credentials,
  }) async {}
}

class _SearchEngine implements EmailProtocolEngine {
  final List<({int? uid, bool? isRead, bool? isStarred})> flagUpdates = [];
  final List<String> movedTo = [];

  @override
  Stream<EmailConnectionState> get connectionStateStream =>
      const Stream<EmailConnectionState>.empty();

  @override
  EmailConnectionState get currentState => EmailConnectionState.connected;

  @override
  Future<void> connect({
    required EmailAccount account,
    required AccountCredentials credentials,
  }) async {}

  @override
  Future<void> disconnect() async {}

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
    EmailMailbox(name: 'INBOX', encodedPath: 'INBOX', role: MailboxRole.inbox),
    EmailMailbox(
      name: 'Trash',
      encodedPath: 'Trash',
      role: MailboxRole.trash,
    ),
    EmailMailbox(
      name: 'Archive',
      encodedPath: 'Archive',
      role: MailboxRole.archive,
    ),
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
  Stream<void> startIdle({EmailMailbox? mailbox}) => const Stream<void>.empty();

  @override
  Future<void> stopIdle() async {}

  @override
  Future<bool> supportsIdle() async => false;

  @override
  Future<void> updateMessageFlags({
    required int sequenceId,
    int? uid,
    bool? isRead,
    bool? isStarred,
  }) async {
    flagUpdates.add((uid: uid, isRead: isRead, isStarred: isStarred));
  }

  @override
  Future<void> updateMultipleMessageFlags({
    required List<int> sequenceIds,
    List<int>? uids,
    bool? isRead,
    bool? isStarred,
  }) async {
    for (final uid in uids ?? sequenceIds) {
      flagUpdates.add((uid: uid, isRead: isRead, isStarred: isStarred));
    }
  }

  @override
  Future<EmailSearchPage> searchMessages({
    required EmailSearchQuery query,
    EmailMailbox? mailbox,
  }) async {
    return EmailSearchPage(
      messages: [
        EmailMessage(
          sequenceId: 1,
          uid: 101,
          subject: 'Invoice Q4',
          from: const [
            EmailParticipant(
              emailAddress: 'billing@acme.test',
              displayName: 'Acme Billing',
            ),
          ],
          to: const [EmailParticipant(emailAddress: 'me@example.com')],
          sentAt: DateTime.utc(2026, 12, 10, 9, 0),
          plainTextBody: 'Preview text',
          isRead: false,
          isFlagged: false,
        ),
      ],
      totalCount: 1,
      hasMore: false,
    );
  }

  @override
  Future<void> moveMessages({
    required List<int> sequenceIds,
    List<int>? uids,
    required String targetMailboxPath,
  }) async {
    movedTo.add(targetMailboxPath);
  }

  @override
  Future<void> deleteMessages({
    required List<int> sequenceIds,
    List<int>? uids,
    bool permanent = false,
  }) async {
    movedTo.add(permanent ? 'PERMANENT' : 'Trash');
  }

  @override
  Future<void> verifyConnection({
    required EmailAccount account,
    required AccountCredentials credentials,
  }) async {}
}

void main() {
  testWidgets(
    'EmailSearchScreen opens detail sheet on tap, toggles star, replies, and moves to Trash',
    (tester) async {
      final accountsDs = InMemoryAccountLocalDataSource();
      await accountsDs.upsert(
        const EmailAccount(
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
          isDefault: true,
        ),
      );

      final cacheDs = InMemoryMailCacheDataSource();
      await cacheDs.saveMailboxes(
        accountId: 'acc-1',
        mailboxes: const [
          EmailMailbox(
            name: 'INBOX',
            encodedPath: 'INBOX',
            role: MailboxRole.inbox,
          ),
          EmailMailbox(
            name: 'Trash',
            encodedPath: 'Trash',
            role: MailboxRole.trash,
          ),
        ],
      );
      await cacheDs.saveMessageBodies([
        CachedEmailBody(
          accountId: 'acc-1',
          mailboxPath: 'INBOX',
          messageKey: 'uid:101',
          plainTextBody: 'Full cached invoice body for Q4.',
          attachments: const [
            EmailAttachmentMeta(
              fileName: 'invoice-q4.pdf',
              mimeType: 'application/pdf',
              sizeBytes: 2048,
            ),
          ],
          cachedAt: DateTime.utc(2026, 12, 10),
        ),
      ]);

      final engine = _SearchEngine();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            accountLocalDataSourceProvider.overrideWithValue(accountsDs),
            mailCacheDataSourceProvider.overrideWithValue(cacheDs),
            draftLocalDataSourceProvider.overrideWithValue(
              InMemoryDraftLocalDataSource(),
            ),
            credentialVaultProvider.overrideWithValue(_SearchVault()),
            emailEngineFactoryProvider.overrideWithValue(() => engine),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            initialRoute: AppRoutes.search,
            onGenerateRoute: AppRouter.onGenerateRoute,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(EmailSearchScreen), findsOneWidget);

      // Search and submit
      await tester.enterText(find.byType(TextField).first, 'Invoice');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();

      expect(find.text('Invoice Q4'), findsOneWidget);
      expect(find.text('1 result'), findsOneWidget);

      // Toggle star on search result
      await tester.tap(find.byTooltip('Star'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Unstar'), findsOneWidget);
      expect(
        engine.flagUpdates.any((u) => u.uid == 101 && u.isStarred == true),
        isTrue,
      );

      // Tap search result -> opens EmailDetailSheet with offline body + actions
      await tester.tap(find.text('Invoice Q4'));
      await tester.pumpAndSettle();

      expect(find.text('Full cached invoice body for Q4.'), findsOneWidget);
      expect(find.text('invoice-q4.pdf'), findsOneWidget);
      expect(find.byTooltip('Reply'), findsOneWidget);
      expect(find.byTooltip('Trash'), findsOneWidget);

      // Tap Reply -> opens ComposeScreen with Re: Invoice Q4
      await tester.tap(find.byTooltip('Reply'));
      await tester.pumpAndSettle();
      expect(find.byType(ComposeScreen), findsOneWidget);
      expect(find.text('Re: Invoice Q4'), findsOneWidget);

      // Return to SearchScreen, re-open details, and Trash message
      await tester.tap(find.byTooltip('Save draft & close'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Invoice Q4'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Trash'));
      await tester.pumpAndSettle();

      expect(engine.movedTo, contains('Trash'));
      expect(find.text('No matching emails'), findsOneWidget);
    },
  );
}
