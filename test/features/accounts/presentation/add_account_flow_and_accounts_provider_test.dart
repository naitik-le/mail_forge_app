import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mail_forge/core/errors/email_failure.dart';
import 'package:mail_forge/features/accounts/data/datasources/account_local_datasource.dart';
import 'package:mail_forge/features/accounts/domain/entities/auth_method.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_provider_info.dart';
import 'package:mail_forge/features/accounts/domain/entities/server_endpoint.dart';
import 'package:mail_forge/features/accounts/presentation/providers/account_setup_ui_provider.dart';
import 'package:mail_forge/features/accounts/presentation/providers/accounts_provider.dart';
import 'package:mail_forge/features/accounts/presentation/providers/add_account_flow_provider.dart';
import 'package:mail_forge/features/accounts/presentation/providers/email_core_providers.dart';
import 'package:mail_forge/features/inbox/data/datasources/mail_cache_datasource.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_search_query.dart';
import 'package:mail_forge/services/email/email_engine.dart';
import 'package:mail_forge/services/email/models/discovered_server_config.dart';
import 'package:mail_forge/services/email/models/email_mailbox.dart';
import 'package:mail_forge/services/email/models/email_message.dart';
import 'package:mail_forge/services/email/models/email_send_request.dart';
import 'package:mail_forge/services/security/account_credentials.dart';
import 'package:mail_forge/services/security/credential_vault.dart';

class _InMemoryVault implements CredentialVault {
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

class _ConfigurableEngine implements EmailProtocolEngine {
  _ConfigurableEngine({
    this.discoveredConfig,
    this.discoverError,
    this.verifyError,
    this.connectError,
  });

  final DiscoveredServerConfig? discoveredConfig;
  final Object? discoverError;
  final Object? verifyError;
  final Object? connectError;

  EmailAccount? lastVerifiedAccount;
  AccountCredentials? lastVerifiedCredentials;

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
    if (connectError != null) throw connectError!;
  }

  @override
  Future<void> disconnect() async {}

  @override
  Future<DiscoveredServerConfig?> discoverSettings(String emailAddress) async {
    if (discoverError != null) throw discoverError!;
    return discoveredConfig;
  }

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
  }) async {
    if (verifyError != null) throw verifyError!;
    lastVerifiedAccount = account;
    lastVerifiedCredentials = credentials;
  }
}

class _ThrowingAccountDataSource extends InMemoryAccountLocalDataSource {
  bool throwOnRead = false;

  @override
  Future<List<EmailAccount>> readAll() async {
    if (throwOnRead) {
      throw const StorageFailure(message: 'Database corrupted');
    }
    return super.readAll();
  }
}

void main() {
  group('KnownProviderPreset.detectFromEmail', () {
    test('detects Google, Microsoft, Yahoo, Zoho, and Custom presets', () {
      final gmail = KnownProviderPreset.detectFromEmail('User@Gmail.com');
      expect(gmail.providerInfo.providerId, 'google');
      expect(gmail.defaultImapHost, 'imap.gmail.com');
      expect(gmail.supportedAuthMethods, [
        EmailAuthMethod.appPassword,
        EmailAuthMethod.oauth2,
      ]);

      final googlemail = KnownProviderPreset.detectFromEmail('u@googlemail.com');
      expect(googlemail.providerInfo.providerId, 'google');

      for (final domain in [
        'outlook.com',
        'hotmail.com',
        'live.com',
        'office365.com',
      ]) {
        final ms = KnownProviderPreset.detectFromEmail('user@$domain');
        expect(ms.providerInfo.providerId, 'microsoft');
        expect(ms.defaultSmtpPort, 587);
        expect(ms.defaultSmtpTls, TlsSecurityMode.startTls);
        expect(ms.supportedAuthMethods, [EmailAuthMethod.oauth2]);
      }

      for (final domain in ['yahoo.com', 'ymail.com']) {
        final yahoo = KnownProviderPreset.detectFromEmail('user@$domain');
        expect(yahoo.providerInfo.providerId, 'yahoo');
        expect(yahoo.defaultImapHost, 'imap.mail.yahoo.com');
      }

      for (final domain in ['zoho.com', 'zohomail.com']) {
        final zoho = KnownProviderPreset.detectFromEmail('user@$domain');
        expect(zoho.providerInfo.providerId, 'zoho');
        expect(zoho.supportedAuthMethods, contains(EmailAuthMethod.password));
      }

      final custom = KnownProviderPreset.detectFromEmail('me@acme.org');
      expect(custom.providerInfo.providerId, 'custom');
      expect(custom.defaultImapHost, isEmpty);

      final malformed = KnownProviderPreset.detectFromEmail('not-an-email');
      expect(malformed.providerInfo.providerId, 'custom');
    });
  });

  group('AddAccountFlowNotifier', () {
    test('updateEmail auto-fills username and hosts without overwriting user edits', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final sub = container.listen(addAccountFlowProvider, (_, _) {});
      addTearDown(sub.close);

      final notifier = container.read(addAccountFlowProvider.notifier);
      notifier.updateEmail('alice@gmail.com');

      var state = container.read(addAccountFlowProvider);
      expect(state.providerInfo.providerId, 'google');
      expect(state.username, 'alice@gmail.com');
      expect(state.authMethod, EmailAuthMethod.appPassword);
      expect(state.imapHost, 'imap.gmail.com');
      expect(state.smtpHost, 'smtp.gmail.com');

      // Customizing username and imapHost should prevent overwrite on email change
      notifier.updateUsername('custom-user');
      notifier.updateImapHost('custom.imap.local');
      notifier.updateEmail('alice@outlook.com');

      state = container.read(addAccountFlowProvider);
      expect(state.providerInfo.providerId, 'microsoft');
      expect(state.authMethod, EmailAuthMethod.oauth2);
      expect(state.username, 'custom-user');
      expect(state.imapHost, 'custom.imap.local');
    });

    test('discoverSettings handles empty email, discovered config, preset fallback, unknown, and errors', () async {
      _ConfigurableEngine engine = _ConfigurableEngine(
        discoveredConfig: const DiscoveredServerConfig(
          emailAddress: 'me@fastmail.com',
          providerInfo: EmailProviderInfo(
            providerId: 'fastmail',
            displayName: 'Fastmail',
          ),
          incomingServer: ServerEndpointConfig(
            hostname: 'imap.fastmail.com',
            port: 993,
            securityMode: TlsSecurityMode.sslTls,
            isOutgoing: false,
            incomingProtocol: IncomingProtocol.imap,
          ),
          outgoingServer: ServerEndpointConfig(
            hostname: 'smtp.fastmail.com',
            port: 465,
            securityMode: TlsSecurityMode.sslTls,
            isOutgoing: true,
          ),
          supportedAuthMethods: [EmailAuthMethod.appPassword],
        ),
      );

      final container = ProviderContainer(
        overrides: [
          emailEngineFactoryProvider.overrideWithValue(() => engine),
        ],
      );
      addTearDown(container.dispose);
      final sub = container.listen(addAccountFlowProvider, (_, _) {});
      addTearDown(sub.close);

      final notifier = container.read(addAccountFlowProvider.notifier);

      // Empty email guard
      await notifier.discoverSettings();
      expect(
        container.read(addAccountFlowProvider).errorMessage,
        'Enter your email address first.',
      );

      // Discovered config returned
      notifier.updateEmail('me@fastmail.com');
      await notifier.discoverSettings();
      var state = container.read(addAccountFlowProvider);
      expect(state.isDiscovering, isFalse);
      expect(state.providerInfo.providerId, 'fastmail');
      expect(state.imapHost, 'imap.fastmail.com');
      expect(state.smtpHost, 'smtp.fastmail.com');
      expect(state.discoveryNote, contains('Fastmail'));

      // Discovery returns null -> known preset fallback
      engine = _ConfigurableEngine(discoveredConfig: null);
      notifier.updateEmail('me@yahoo.com');
      await notifier.discoverSettings();
      state = container.read(addAccountFlowProvider);
      expect(state.discoveryNote, contains('Yahoo Mail defaults'));

      // Discovery returns null -> unknown custom domain fallback
      notifier.updateImapHost('');
      notifier.updateSmtpHost('');
      notifier.updateEmail('me@unknown-domain.example');
      await notifier.discoverSettings();
      state = container.read(addAccountFlowProvider);
      expect(
        state.discoveryNote,
        'Automatic discovery did not find settings. Enter IMAP and SMTP details manually.',
      );

      // EmailFailure during discovery
      engine = _ConfigurableEngine(
        discoverError: const ConnectionFailure(message: 'No internet connection'),
      );
      await notifier.discoverSettings();
      expect(
        container.read(addAccountFlowProvider).errorMessage,
        'No internet connection',
      );

      // Unexpected non-EmailFailure error during discovery
      engine = _ConfigurableEngine(discoverError: StateError('boom'));
      await notifier.discoverSettings();
      expect(
        container.read(addAccountFlowProvider).errorMessage,
        'Discovery failed. Enter IMAP and SMTP details manually.',
      );
    });

    test('testAndSaveAccount validates ports/secret, maps credential types, and surfaces errors', () async {
      final accountsDs = InMemoryAccountLocalDataSource();
      final vault = _InMemoryVault();
      var engine = _ConfigurableEngine();

      final container = ProviderContainer(
        overrides: [
          accountLocalDataSourceProvider.overrideWithValue(accountsDs),
          mailCacheDataSourceProvider.overrideWithValue(
            InMemoryMailCacheDataSource(),
          ),
          credentialVaultProvider.overrideWithValue(vault),
          emailEngineFactoryProvider.overrideWithValue(() => engine),
        ],
      );
      addTearDown(container.dispose);
      final sub = container.listen(addAccountFlowProvider, (_, _) {});
      addTearDown(sub.close);

      final notifier = container.read(addAccountFlowProvider.notifier);

      // Invalid port
      notifier.updateEmail('me@example.com');
      notifier.updateImapPort('abc');
      expect(await notifier.testAndSaveAccount(), isNull);
      expect(
        container.read(addAccountFlowProvider).errorMessage,
        'Enter valid numeric IMAP and SMTP ports.',
      );

      // Missing password secret
      notifier.updateImapPort('993');
      expect(await notifier.testAndSaveAccount(), isNull);
      expect(
        container.read(addAccountFlowProvider).errorMessage,
        'Password / App Password is required.',
      );

      // Missing OAuth2 token message
      notifier.selectAuthMethod(EmailAuthMethod.oauth2);
      expect(await notifier.testAndSaveAccount(), isNull);
      expect(
        container.read(addAccountFlowProvider).errorMessage,
        'Enter an OAuth2 access token or complete provider OAuth sign-in.',
      );

      // EmailFailure during verifyConnection
      notifier.updateImapHost('imap.example.com');
      notifier.updateSmtpHost('smtp.example.com');
      notifier.updateSecret('tok-123');
      engine = _ConfigurableEngine(
        verifyError: const AuthenticationFailure(message: 'Bad OAuth token'),
      );
      expect(await notifier.testAndSaveAccount(), isNull);
      expect(
        container.read(addAccountFlowProvider).errorMessage,
        'Bad OAuth token',
      );

      // Generic exception during verifyConnection
      engine = _ConfigurableEngine(verifyError: Exception('unexpected'));
      expect(await notifier.testAndSaveAccount(), isNull);
      expect(
        container.read(addAccountFlowProvider).errorMessage,
        'Connection verification failed. Check server settings.',
      );

      // Successful OAuth2 save
      engine = _ConfigurableEngine();
      notifier.updateDisplayName('My Account');
      notifier.setImapAllowUntrustedCert(true);
      notifier.setSmtpAllowUntrustedCert(true);
      final savedOAuth = await notifier.testAndSaveAccount();
      expect(savedOAuth, isNotNull);
      expect(savedOAuth!.status, AccountConnectionStatus.connected);
      expect(savedOAuth.incomingServer.allowUntrustedCertificate, isTrue);
      expect(savedOAuth.outgoingServer.allowUntrustedCertificate, isTrue);
      expect(engine.lastVerifiedCredentials, isA<OAuth2Credentials>());

      // Successful AppPassword save
      notifier.selectAuthMethod(EmailAuthMethod.appPassword);
      notifier.updateSecret('app-pw-123');
      final savedAppPw = await notifier.testAndSaveAccount();
      expect(savedAppPw, isNotNull);
      expect(
        (engine.lastVerifiedCredentials as PasswordCredentials).isAppPassword,
        isTrue,
      );
    });
  });

  group('AccountSetupUiNotifier & AccountsNotifier', () {
    test('AccountSetupUiNotifier toggles protocol, visibility, and SSL flags', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(accountSetupUiProvider.notifier);
      expect(
        container.read(accountSetupUiProvider).protocol,
        IncomingProtocolOption.imap,
      );
      notifier.selectProtocol(IncomingProtocolOption.pop3);
      notifier.togglePasswordVisibility();
      notifier.setIncomingSsl(false);
      notifier.setOutgoingSsl(false);

      final state = container.read(accountSetupUiProvider);
      expect(state.protocol, IncomingProtocolOption.pop3);
      expect(state.obscurePassword, isFalse);
      expect(state.useIncomingSsl, isFalse);
      expect(state.useOutgoingSsl, isFalse);
    });

    test('AccountsNotifier handles reload error, updateAccount, and reconnectAccount failure/success', () async {
      final accountsDs = _ThrowingAccountDataSource();
      final vault = _InMemoryVault();
      var engine = _ConfigurableEngine();

      final container = ProviderContainer(
        overrides: [
          accountLocalDataSourceProvider.overrideWithValue(accountsDs),
          mailCacheDataSourceProvider.overrideWithValue(
            InMemoryMailCacheDataSource(),
          ),
          credentialVaultProvider.overrideWithValue(vault),
          emailEngineFactoryProvider.overrideWithValue(() => engine),
          emailProtocolEngineProvider.overrideWithValue(engine),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(accountsProvider.notifier);
      final initial = await container.read(accountsProvider.future);
      expect(initial, isEmpty);

      const account = EmailAccount(
        id: 'acc-1',
        emailAddress: 'user@example.com',
        displayName: 'User',
        username: 'user@example.com',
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

      await notifier.verifyAndSaveAccount(
        account: account,
        credentials: const PasswordCredentials(password: 'secret'),
      );

      // Update account display name
      await notifier.updateAccount(account.copyWith(displayName: 'Updated'));
      expect(
        container.read(accountsProvider).value!.first.displayName,
        'Updated',
      );

      // Reconnect failure updates status to authRequired & rethrows
      engine = _ConfigurableEngine(
        connectError: const AuthenticationFailure(message: 'Expired'),
      );
      final container2 = ProviderContainer(
        overrides: [
          accountLocalDataSourceProvider.overrideWithValue(accountsDs),
          mailCacheDataSourceProvider.overrideWithValue(
            InMemoryMailCacheDataSource(),
          ),
          credentialVaultProvider.overrideWithValue(vault),
          emailEngineFactoryProvider.overrideWithValue(() => engine),
          emailProtocolEngineProvider.overrideWithValue(engine),
        ],
      );
      addTearDown(container2.dispose);
      await container2.read(accountsProvider.future);

      await expectLater(
        () => container2.read(accountsProvider.notifier).reconnectAccount('acc-1'),
        throwsA(isA<AuthenticationFailure>()),
      );
      expect(
        container2.read(accountsProvider).value!.first.status,
        AccountConnectionStatus.authRequired,
      );

      // Reload error path transitions AsyncValue to error
      accountsDs.throwOnRead = true;
      await container2.read(accountsProvider.notifier).reload();
      expect(container2.read(accountsProvider).hasError, isTrue);
    });
  });
}
