import 'package:flutter_test/flutter_test.dart';
import 'package:mail_forge/features/accounts/data/models/email_account_model.dart';
import 'package:mail_forge/features/accounts/domain/entities/auth_method.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_provider_info.dart';
import 'package:mail_forge/features/accounts/domain/entities/server_endpoint.dart';
import 'package:mail_forge/services/security/account_credentials.dart';

void main() {
  group('EmailAccountModel & AccountCredentials', () {
    test('serializes and deserializes EmailAccount without secrets', () {
      final account = EmailAccount(
        id: 'acc-123',
        emailAddress: 'user@example.org',
        displayName: 'Test User',
        username: 'user@example.org',
        incomingServer: const ServerEndpointConfig(
          hostname: 'imap.example.org',
          port: 993,
          securityMode: TlsSecurityMode.sslTls,
          isOutgoing: false,
          incomingProtocol: IncomingProtocol.imap,
        ),
        outgoingServer: const ServerEndpointConfig(
          hostname: 'smtp.example.org',
          port: 587,
          securityMode: TlsSecurityMode.startTls,
          isOutgoing: true,
        ),
        authReference: const EmailAuthReference(
          credentialKey: 'cred-123',
          method: EmailAuthMethod.appPassword,
        ),
        providerInfo: const EmailProviderInfo(
          providerId: 'example',
          displayName: 'Example Mail',
          supportsAppPasswords: true,
        ),
        status: AccountConnectionStatus.connected,
        isDefault: true,
        lastSyncedAt: DateTime.utc(2026, 12, 8, 10, 0),
      );

      final json = EmailAccountModel.toJson(account);
      expect(json.containsKey('password'), isFalse);
      expect(json.containsKey('accessToken'), isFalse);
      expect(json.containsKey('refreshToken'), isFalse);

      final restored = EmailAccountModel.fromJson(json);
      expect(restored, account);
    });

    test('redacts sensitive fields in AccountCredentials.toString()', () {
      const pw = PasswordCredentials(
        password: 'super-secret-password',
        isAppPassword: true,
      );
      expect(pw.toString(), isNot(contains('super-secret-password')));
      expect(pw.toString(), contains('[REDACTED]'));

      final oauth = OAuth2Credentials(
        accessToken: 'secret-access-token',
        refreshToken: 'secret-refresh-token',
        expiresAt: DateTime.utc(2026, 12, 8, 12, 0),
      );
      expect(oauth.toString(), isNot(contains('secret-access-token')));
      expect(oauth.toString(), isNot(contains('secret-refresh-token')));
      expect(oauth.toString(), contains('[REDACTED]'));
    });

    test('detects OAuth2 token expiry and refresh window', () {
      final now = DateTime.utc(2026, 12, 8, 12, 0);
      final expiringSoon = OAuth2Credentials(
        accessToken: 'token-1',
        refreshToken: 'refresh-1',
        expiresAt: now.add(const Duration(minutes: 2)),
      );
      final validLonger = OAuth2Credentials(
        accessToken: 'token-2',
        refreshToken: 'refresh-2',
        expiresAt: now.add(const Duration(minutes: 30)),
      );

      expect(expiringSoon.isExpired(now: now), isFalse);
      expect(expiringSoon.needsRefresh(now: now), isTrue);
      expect(validLonger.needsRefresh(now: now), isFalse);
    });
  });
}
