import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mail_forge/core/errors/email_failure.dart';
import 'package:mail_forge/features/accounts/data/datasources/account_local_datasource.dart';
import 'package:mail_forge/features/accounts/data/repositories/account_repository_impl.dart';
import 'package:mail_forge/features/accounts/domain/entities/auth_method.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/accounts/domain/entities/server_endpoint.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_search_query.dart';
import 'package:mail_forge/services/email/email_engine.dart';
import 'package:mail_forge/services/email/models/discovered_server_config.dart';
import 'package:mail_forge/services/email/models/email_mailbox.dart';
import 'package:mail_forge/services/email/models/email_message.dart';
import 'package:mail_forge/services/email/models/email_send_request.dart';
import 'package:mail_forge/services/security/account_credentials.dart';
import 'package:mail_forge/services/security/credential_vault.dart';
import 'package:mail_forge/services/security/oauth_token_manager.dart';

class _FakeCredentialVault implements CredentialVault {
  final Map<String, AccountCredentials> _store = {};

  @override
  Future<void> deleteCredentials(String credentialKey) async {
    _store.remove(credentialKey);
  }

  @override
  Future<bool> hasCredentials(String credentialKey) async {
    return _store.containsKey(credentialKey);
  }

  @override
  Future<AccountCredentials?> readCredentials(String credentialKey) async {
    return _store[credentialKey];
  }

  @override
  Future<void> storeCredentials({
    required String credentialKey,
    required AccountCredentials credentials,
  }) async {
    _store[credentialKey] = credentials;
  }
}

class _FakeOAuthRefresher implements OAuthTokenRefresher {
  int refreshCalls = 0;

  @override
  Future<OAuth2Credentials> refreshToken({
    required String providerId,
    required OAuth2Credentials currentCredentials,
  }) async {
    refreshCalls++;
    return currentCredentials.copyWith(
      accessToken: 'refreshed-access-token',
      expiresAt: DateTime.utc(2026, 12, 9, 12, 0),
    );
  }
}

class _FakeEmailEngine implements EmailProtocolEngine {
  bool shouldFailAuth = false;

  @override
  EmailConnectionState get currentState => EmailConnectionState.disconnected;

  @override
  Stream<EmailConnectionState> get connectionStateStream =>
      const Stream<EmailConnectionState>.empty();

  @override
  Future<void> connect({
    required EmailAccount account,
    required AccountCredentials credentials,
  }) async {
    if (shouldFailAuth) {
      throw const AuthenticationFailure(
        message: 'Invalid credentials',
        requiresOAuth2: true,
      );
    }
  }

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
  Future<List<EmailMailbox>> listMailboxes() async => const [];

  @override
  Future<void> reconnect() async {}

  @override
  Future<EmailMailbox> selectMailbox(EmailMailbox mailbox) async => mailbox;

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

EmailAccount _sampleAccount({
  required String id,
  required String email,
  bool isDefault = false,
}) {
  return EmailAccount(
    id: id,
    emailAddress: email,
    displayName: 'Test User',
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
      credentialKey: 'key-$id',
      method: EmailAuthMethod.oauth2,
      oauthProviderId: 'example',
    ),
    isDefault: isDefault,
  );
}

void main() {
  group('AuthSessionCoordinator', () {
    test(
      'refreshes expiring OAuth2 token and persists updated credentials',
      () async {
        final vault = _FakeCredentialVault();
        final refresher = _FakeOAuthRefresher();
        final coordinator = AuthSessionCoordinator(
          credentialVault: vault,
          oauthTokenRefresher: refresher,
        );

        final account = _sampleAccount(id: '1', email: 'a@example.com');
        final now = DateTime.utc(2026, 12, 8, 12, 0);

        await vault.storeCredentials(
          credentialKey: account.authReference.credentialKey,
          credentials: OAuth2Credentials(
            accessToken: 'old-token',
            refreshToken: 'refresh-token',
            expiresAt: now.add(const Duration(minutes: 1)),
          ),
        );

        final resolved = await coordinator.resolveValidCredentials(
          account,
          now: now,
        );
        expect(refresher.refreshCalls, 1);
        expect(resolved, isA<OAuth2Credentials>());
        expect(
          (resolved as OAuth2Credentials).accessToken,
          'refreshed-access-token',
        );

        final persisted = await vault.readCredentials(
          account.authReference.credentialKey,
        );
        expect(
          (persisted! as OAuth2Credentials).accessToken,
          'refreshed-access-token',
        );
      },
    );

    test(
      'throws AuthenticationFailure when expired and no refresher exists',
      () async {
        final vault = _FakeCredentialVault();
        final coordinator = AuthSessionCoordinator(credentialVault: vault);
        final account = _sampleAccount(id: '1', email: 'a@example.com');
        final now = DateTime.utc(2026, 12, 8, 12, 0);

        await vault.storeCredentials(
          credentialKey: account.authReference.credentialKey,
          credentials: OAuth2Credentials(
            accessToken: 'expired-token',
            expiresAt: now.subtract(const Duration(minutes: 10)),
          ),
        );

        expect(
          () => coordinator.resolveValidCredentials(account, now: now),
          throwsA(isA<AuthenticationFailure>()),
        );
      },
    );
  });

  group('AccountRepositoryImpl', () {
    test(
      'saves, switches default, reconnects, and removes accounts cleanly',
      () async {
        final local = InMemoryAccountLocalDataSource();
        final vault = _FakeCredentialVault();
        final engine = _FakeEmailEngine();
        final repo = AccountRepositoryImpl(
          localDataSource: local,
          credentialVault: vault,
          authSessionCoordinator: AuthSessionCoordinator(
            credentialVault: vault,
          ),
          emailEngine: engine,
        );

        final acc1 = _sampleAccount(id: 'acc-1', email: 'one@example.com');
        final acc2 = _sampleAccount(id: 'acc-2', email: 'two@example.com');

        final saved1 = await repo.saveAccount(
          account: acc1,
          credentials: const PasswordCredentials(password: 'test-pw-1'),
        );
        expect(saved1.isDefault, isTrue);

        await repo.saveAccount(
          account: acc2,
          credentials: const PasswordCredentials(password: 'test-pw-2'),
        );
        await repo.setDefaultAccount('acc-2');

        final defaultAccount = await repo.getDefaultAccount();
        expect(defaultAccount?.id, 'acc-2');

        final connected = await repo.reconnectAccount('acc-2');
        expect(connected.status, AccountConnectionStatus.connected);

        engine.shouldFailAuth = true;
        await expectLater(
          () => repo.reconnectAccount('acc-2'),
          throwsA(isA<AuthenticationFailure>()),
        );
        final afterAuthErr = await repo.getAccountById('acc-2');
        expect(afterAuthErr?.status, AccountConnectionStatus.authRequired);

        await repo.removeAccount('acc-2');
        expect(await vault.hasCredentials('key-acc-2'), isFalse);
        expect((await repo.getDefaultAccount())?.id, 'acc-1');
      },
    );
  });
}
