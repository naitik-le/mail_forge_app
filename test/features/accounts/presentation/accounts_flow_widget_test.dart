import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mail_forge/app/app_router.dart';
import 'package:mail_forge/core/theme/app_theme.dart';
import 'package:mail_forge/features/accounts/data/datasources/account_local_datasource.dart';
import 'package:mail_forge/features/accounts/domain/entities/auth_method.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/accounts/domain/entities/server_endpoint.dart';
import 'package:mail_forge/features/accounts/presentation/providers/accounts_provider.dart';
import 'package:mail_forge/features/accounts/presentation/providers/email_core_providers.dart';
import 'package:mail_forge/features/accounts/presentation/screens/account_details_screen.dart';
import 'package:mail_forge/features/accounts/presentation/screens/accounts_management_screen.dart';
import 'package:mail_forge/features/accounts/presentation/screens/add_account_screen.dart';
import 'package:mail_forge/features/inbox/data/datasources/mail_cache_datasource.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_search_query.dart';
import 'package:mail_forge/services/email/email_engine.dart';
import 'package:mail_forge/services/email/models/discovered_server_config.dart';
import 'package:mail_forge/services/email/models/email_mailbox.dart';
import 'package:mail_forge/services/email/models/email_message.dart';
import 'package:mail_forge/services/email/models/email_send_request.dart';
import 'package:mail_forge/services/security/account_credentials.dart';
import 'package:mail_forge/services/security/credential_vault.dart';

class _Vault implements CredentialVault {
  final Map<String, AccountCredentials> store = {};

  @override
  Future<void> deleteCredentials(String credentialKey) async =>
      store.remove(credentialKey);

  @override
  Future<bool> hasCredentials(String credentialKey) async =>
      store.containsKey(credentialKey);

  @override
  Future<AccountCredentials?> readCredentials(String credentialKey) async =>
      store[credentialKey];

  @override
  Future<void> storeCredentials({
    required String credentialKey,
    required AccountCredentials credentials,
  }) async {
    store[credentialKey] = credentials;
  }
}

class _FlowEngine implements EmailProtocolEngine {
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
  Future<List<EmailMailbox>> listMailboxes() async => const [];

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

EmailAccount _makeAccount(
  String id,
  String email, {
  bool isDefault = false,
  AccountConnectionStatus status = AccountConnectionStatus.connected,
}) {
  return EmailAccount(
    id: id,
    emailAddress: email,
    displayName: 'Name $id',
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
    isDefault: isDefault,
    status: status,
  );
}

void main() {
  group('AddAccountScreen widget flow', () {
    testWidgets(
      'detects Gmail preset, auto-detects settings, validates secret, and saves account',
      (tester) async {
        final accountsDs = InMemoryAccountLocalDataSource();
        final vault = _Vault();
        final engine = _FlowEngine();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              accountLocalDataSourceProvider.overrideWithValue(accountsDs),
              mailCacheDataSourceProvider.overrideWithValue(
                InMemoryMailCacheDataSource(),
              ),
              credentialVaultProvider.overrideWithValue(vault),
              emailEngineFactoryProvider.overrideWithValue(() => engine),
              emailProtocolEngineProvider.overrideWithValue(engine),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              home: Builder(
                builder: (context) => Scaffold(
                  body: ElevatedButton(
                    onPressed: () =>
                        Navigator.of(context).pushNamed(AppRoutes.addAccount),
                    child: const Text('Open Add'),
                  ),
                ),
              ),
              onGenerateRoute: AppRouter.onGenerateRoute,
            ),
          ),
        );

        await tester.tap(find.text('Open Add'));
        await tester.pumpAndSettle();

        expect(find.byType(AddAccountScreen), findsOneWidget);
        expect(find.text('Custom IMAP / SMTP'), findsOneWidget);

        // Enter Gmail address -> provider chip & policy note update
        await tester.enterText(
          find.widgetWithText(TextFormField, 'you@example.com'),
          'qa@gmail.com',
        );
        await tester.pump();

        expect(find.text('Google / Gmail'), findsOneWidget);
        expect(find.textContaining('Gmail requires OAuth 2.0'), findsOneWidget);
        expect(
          tester.widget<TextFormField>(find.byType(TextFormField).at(2)).controller?.text,
          'qa@gmail.com',
        );
        expect(
          tester.widget<TextFormField>(find.byType(TextFormField).at(4)).controller?.text,
          'imap.gmail.com',
        );
        expect(
          tester.widget<TextFormField>(find.byType(TextFormField).at(6)).controller?.text,
          'smtp.gmail.com',
        );

        // Tap Auto-Detect Server Settings -> applies Gmail defaults note
        await tester.ensureVisible(find.text('Auto-Detect Server Settings'));
        await tester.tap(find.text('Auto-Detect Server Settings'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Applied Google / Gmail defaults'),
          findsOneWidget,
        );

        // Tapping Verify & Save without secret shows validation error
        await tester.ensureVisible(find.text('Verify & Save Account'));
        await tester.tap(find.text('Verify & Save Account'));
        await tester.pumpAndSettle();
        expect(
          find.text('Password / App Password is required.'),
          findsWidgets,
        );

        // Dismiss the error SnackBar so it does not cover bottom buttons
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();

        // Enter app password and verify secret visibility toggle
        final secretField = find.widgetWithText(
          TextFormField,
          'Enter provider-issued app password',
        );
        await tester.ensureVisible(secretField);
        await tester.enterText(secretField, 'abcd-efgh-ijkl');
        await tester.ensureVisible(find.byTooltip('Show secret'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Show secret'));
        await tester.pump();
        expect(find.byTooltip('Hide secret'), findsOneWidget);

        // Tap Verify & Save -> succeeds, shows snackbar, pops back
        await tester.ensureVisible(find.text('Verify & Save Account'));
        await tester.tap(find.text('Verify & Save Account'));
        await tester.pumpAndSettle();

        expect(find.byType(AddAccountScreen), findsNothing);
        expect(
          find.text('Connected and saved qa@gmail.com.'),
          findsOneWidget,
        );
        expect((await accountsDs.readAll()).length, 1);
      },
    );
  });

  group('AccountsManagementScreen & AccountDetailsScreen flow', () {
    testWidgets(
      'shows empty state, manages default/reconnect/details, and removes account',
      (tester) async {
        final accountsDs = InMemoryAccountLocalDataSource();
        final vault = _Vault();
        final acc1 = _makeAccount('acc-1', 'first@example.com', isDefault: true);
        final acc2 = _makeAccount(
          'acc-2',
          'second@example.com',
          status: AccountConnectionStatus.authRequired,
        );
        await vault.storeCredentials(
          credentialKey: acc1.authReference.credentialKey,
          credentials: const PasswordCredentials(password: 'p1'),
        );
        await vault.storeCredentials(
          credentialKey: acc2.authReference.credentialKey,
          credentials: const PasswordCredentials(password: 'p2'),
        );

        final container = ProviderContainer(
          overrides: [
            accountLocalDataSourceProvider.overrideWithValue(accountsDs),
            mailCacheDataSourceProvider.overrideWithValue(
              InMemoryMailCacheDataSource(),
            ),
            credentialVaultProvider.overrideWithValue(vault),
            emailEngineFactoryProvider.overrideWithValue(() => _FlowEngine()),
            emailProtocolEngineProvider.overrideWithValue(_FlowEngine()),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.light,
              initialRoute: AppRoutes.accounts,
              onGenerateRoute: AppRouter.onGenerateRoute,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Empty state initially
        expect(find.text('No accounts configured'), findsOneWidget);

        // Add accounts and reload
        await accountsDs.upsert(acc1);
        await accountsDs.upsert(acc2);
        await container.read(accountsProvider.notifier).reload();
        await tester.pumpAndSettle();

        expect(find.text('Connected Accounts (2)'), findsOneWidget);
        expect(find.text('Default'), findsOneWidget);
        expect(find.text('Auth Required'), findsOneWidget);

        // Tap Set Default on second account
        await tester.tap(find.text('Set Default'));
        await tester.pumpAndSettle();
        expect(
          find.text('second@example.com set as default.'),
          findsOneWidget,
        );

        // Open AccountDetailsScreen for acc-1
        await tester.tap(find.text('first@example.com'));
        await tester.pumpAndSettle();
        expect(find.byType(AccountDetailsScreen), findsOneWidget);
        expect(find.text('Incoming: imap.example.com:993 (sslTls)'), findsOneWidget);
        expect(find.text('Outgoing: smtp.example.com:465 (sslTls)'), findsOneWidget);

        // Reconnect from details screen
        await tester.tap(find.text('Reconnect'));
        await tester.pumpAndSettle();
        expect(find.text('Reconnected first@example.com.'), findsOneWidget);

        // Remove account from details screen -> pops back to management
        await tester.tap(find.text('Remove Account'));
        await tester.pumpAndSettle();
        expect(find.byType(AccountsManagementScreen), findsOneWidget);
        expect(find.text('Connected Accounts (1)'), findsOneWidget);
      },
    );

    testWidgets('AccountDetailsScreen shows fallback when accountId is missing', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            accountLocalDataSourceProvider.overrideWithValue(
              InMemoryAccountLocalDataSource(),
            ),
            mailCacheDataSourceProvider.overrideWithValue(
              InMemoryMailCacheDataSource(),
            ),
            credentialVaultProvider.overrideWithValue(_Vault()),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const AccountDetailsScreen(accountId: 'nonexistent'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Account not found'), findsOneWidget);
    });
  });
}
