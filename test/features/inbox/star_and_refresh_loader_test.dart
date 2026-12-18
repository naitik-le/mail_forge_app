import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mail_forge/core/theme/app_theme.dart';
import 'package:mail_forge/features/accounts/data/datasources/account_local_datasource.dart';
import 'package:mail_forge/features/accounts/domain/entities/auth_method.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/accounts/domain/entities/server_endpoint.dart';
import 'package:mail_forge/features/accounts/presentation/providers/email_core_providers.dart';
import 'package:mail_forge/features/compose/data/datasources/draft_local_datasource.dart';
import 'package:mail_forge/features/compose/presentation/providers/compose_providers.dart';
import 'package:mail_forge/features/inbox/data/datasources/mail_cache_datasource.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_search_query.dart';
import 'package:mail_forge/features/inbox/presentation/providers/inbox_provider.dart';
import 'package:mail_forge/features/inbox/presentation/screens/email_search_screen.dart';
import 'package:mail_forge/features/inbox/presentation/screens/inbox_home_screen.dart';
import 'package:mail_forge/services/email/email_engine.dart';
import 'package:mail_forge/services/email/models/discovered_server_config.dart';
import 'package:mail_forge/services/email/models/email_mailbox.dart';
import 'package:mail_forge/services/email/models/email_message.dart';
import 'package:mail_forge/services/email/models/email_send_request.dart';
import 'package:mail_forge/services/security/account_credentials.dart';
import 'package:mail_forge/services/security/credential_vault.dart';
import 'package:mail_forge/shared/widgets/custom_loader.dart';

class _LoaderTestVault implements CredentialVault {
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

class _LoaderTestEngine implements EmailProtocolEngine {
  Completer<List<EmailMessage>>? nextFetchCompleter;
  Completer<void>? nextStarCompleter;
  List<EmailMessage> messages = _defaultMessages();
  final List<({int? uid, bool? isStarred})> starCalls = [];

  static List<EmailMessage> _defaultMessages() => [
    EmailMessage(
      sequenceId: 1,
      uid: 101,
      messageId: '<msg-101@example.com>',
      subject: 'Alpha Mail',
      from: const [
        EmailParticipant(
          emailAddress: 'alice@example.com',
          displayName: 'Alice',
        ),
      ],
      to: const [EmailParticipant(emailAddress: 'me@example.com')],
      sentAt: DateTime.utc(2026, 12, 18, 10, 0),
      plainTextBody: 'First message body',
      isRead: false,
      isFlagged: false,
    ),
    EmailMessage(
      sequenceId: 2,
      uid: 102,
      messageId: '<msg-102@example.com>',
      subject: 'Beta Mail',
      from: const [
        EmailParticipant(
          emailAddress: 'bob@example.com',
          displayName: 'Bob',
        ),
      ],
      to: const [EmailParticipant(emailAddress: 'me@example.com')],
      sentAt: DateTime.utc(2026, 12, 18, 9, 0),
      plainTextBody: 'Second message body',
      isRead: true,
      isFlagged: false,
    ),
  ];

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
  }) async {
    final completer = nextFetchCompleter;
    if (completer != null) {
      nextFetchCompleter = null;
      return completer.future;
    }
    return messages;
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
    if (isStarred != null) {
      starCalls.add((uid: uid, isStarred: isStarred));
      final completer = nextStarCompleter;
      if (completer != null) {
        nextStarCompleter = null;
        await completer.future;
      }
    }
  }

  @override
  Future<void> updateMultipleMessageFlags({
    required List<int> sequenceIds,
    List<int>? uids,
    bool? isRead,
    bool? isStarred,
  }) async {
    if (isStarred != null) {
      for (final uid in uids ?? sequenceIds) {
        starCalls.add((uid: uid, isStarred: isStarred));
      }
      final completer = nextStarCompleter;
      if (completer != null) {
        nextStarCompleter = null;
        await completer.future;
      }
    }
  }

  @override
  Future<EmailSearchPage> searchMessages({
    required EmailSearchQuery query,
    EmailMailbox? mailbox,
  }) async {
    return EmailSearchPage(
      messages: [messages.first],
      totalCount: 1,
      hasMore: false,
    );
  }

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

EmailAccount _buildTestAccount() {
  return const EmailAccount(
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
  );
}

void main() {
  testWidgets(
    'Inbox shows middle loader on initial load and refresh, and per-star inline loader on star tap',
    (tester) async {
      final accountsDs = InMemoryAccountLocalDataSource();
      await accountsDs.upsert(_buildTestAccount());
      final cacheDs = InMemoryMailCacheDataSource();
      final engine = _LoaderTestEngine();
      final initialFetchCompleter = Completer<List<EmailMessage>>();
      engine.nextFetchCompleter = initialFetchCompleter;

      final container = ProviderContainer(
        overrides: [
          accountLocalDataSourceProvider.overrideWithValue(accountsDs),
          mailCacheDataSourceProvider.overrideWithValue(cacheDs),
          draftLocalDataSourceProvider.overrideWithValue(
            InMemoryDraftLocalDataSource(),
          ),
          credentialVaultProvider.overrideWithValue(_LoaderTestVault()),
          emailEngineFactoryProvider.overrideWithValue(() => engine),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.light,
            home: const InboxHomeScreen(),
          ),
        ),
      );
      // Let account stream + initial load reach pending IMAP fetch.
      await tester.pump();
      await tester.pump();

      // First-time load: centered CustomLoader shown in message list; overlay remains inactive.
      expect(
        find.descendant(
          of: find.byType(InboxMessageList),
          matching: find.byType(CustomLoader),
        ),
        findsOneWidget,
      );
      expect(find.byType(BackdropFilter), findsNothing);
      expect(
        tester.widget<CustomLoaderOverlay>(find.byType(CustomLoaderOverlay)).isLoading,
        isFalse,
      );

      // Finish initial load.
      initialFetchCompleter.complete(_LoaderTestEngine._defaultMessages());
      await tester.pumpAndSettle();

      expect(find.text('Alpha Mail'), findsOneWidget);
      expect(find.text('Beta Mail'), findsOneWidget);
      expect(find.byType(CustomLoader), findsNothing);

      // Refresh while messages are already loaded: middle CustomLoaderOverlay activates.
      final refreshCompleter = Completer<List<EmailMessage>>();
      engine.nextFetchCompleter = refreshCompleter;
      unawaited(container.read(inboxProvider.notifier).refresh());
      await tester.pump();

      expect(
        tester.widget<CustomLoaderOverlay>(find.byType(CustomLoaderOverlay)).isLoading,
        isTrue,
      );
      expect(find.byType(BackdropFilter), findsWidgets);
      expect(find.byTooltip('Syncing...'), findsOneWidget);

      refreshCompleter.complete(_LoaderTestEngine._defaultMessages());
      await tester.pumpAndSettle();
      expect(
        tester.widget<CustomLoaderOverlay>(find.byType(CustomLoaderOverlay)).isLoading,
        isFalse,
      );

      // Star tap on first message: inline loader ONLY on tapped star, no middle overlay.
      final starCompleter = Completer<void>();
      engine.nextStarCompleter = starCompleter;

      await tester.tap(find.byTooltip('Star').first);
      await tester.pump();

      expect(
        tester.widget<CustomLoaderOverlay>(find.byType(CustomLoaderOverlay)).isLoading,
        isFalse,
      );
      expect(find.byType(BackdropFilter), findsNothing);
      expect(find.byTooltip('Updating star'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byTooltip('Updating star'),
          matching: find.byType(CustomLoader),
        ),
        findsOneWidget,
      );
      // Sibling email's star remains untouched.
      expect(find.byTooltip('Star'), findsOneWidget);

      starCompleter.complete();
      await tester.pumpAndSettle();

      expect(find.byTooltip('Updating star'), findsNothing);
      expect(find.byTooltip('Unstar'), findsOneWidget);
      expect(find.byTooltip('Star'), findsOneWidget);
      expect(
        engine.starCalls,
        contains((uid: 101, isStarred: true)),
      );
    },
  );

  testWidgets(
    'EmailSearchScreen shows per-star inline loader without full-screen overlay loader',
    (tester) async {
      final accountsDs = InMemoryAccountLocalDataSource();
      await accountsDs.upsert(_buildTestAccount());
      final cacheDs = InMemoryMailCacheDataSource();
      await cacheDs.saveMailboxes(
        accountId: 'acc-1',
        mailboxes: const [
          EmailMailbox(
            name: 'INBOX',
            encodedPath: 'INBOX',
            role: MailboxRole.inbox,
          ),
        ],
      );
      final engine = _LoaderTestEngine();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            accountLocalDataSourceProvider.overrideWithValue(accountsDs),
            mailCacheDataSourceProvider.overrideWithValue(cacheDs),
            draftLocalDataSourceProvider.overrideWithValue(
              InMemoryDraftLocalDataSource(),
            ),
            credentialVaultProvider.overrideWithValue(_LoaderTestVault()),
            emailEngineFactoryProvider.overrideWithValue(() => engine),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const EmailSearchScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'Alpha');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();

      expect(find.text('Alpha Mail'), findsOneWidget);

      final starCompleter = Completer<void>();
      engine.nextStarCompleter = starCompleter;

      await tester.tap(find.byTooltip('Star'));
      await tester.pump();

      expect(find.byType(CustomLoaderOverlay), findsNothing);
      expect(find.byTooltip('Updating star'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byTooltip('Updating star'),
          matching: find.byType(CustomLoader),
        ),
        findsOneWidget,
      );

      starCompleter.complete();
      await tester.pumpAndSettle();

      expect(find.byTooltip('Updating star'), findsNothing);
      expect(find.byTooltip('Unstar'), findsOneWidget);
      expect(
        engine.starCalls,
        contains((uid: 101, isStarred: true)),
      );
    },
  );
}
