import 'package:flutter_test/flutter_test.dart';
import 'package:mail_forge/core/errors/email_failure.dart';
import 'package:mail_forge/core/validation/connection_validator.dart';
import 'package:mail_forge/features/accounts/domain/entities/auth_method.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/accounts/domain/entities/server_endpoint.dart';

void main() {
  group('ConnectionValidator', () {
    test('validates well-formed email addresses and rejects invalid ones', () {
      expect(
        ConnectionValidator.validateEmailAddress('  user@example.com '),
        'user@example.com',
      );
      expect(
        () => ConnectionValidator.validateEmailAddress(''),
        throwsA(isA<ValidationFailure>()),
      );
      expect(
        () => ConnectionValidator.validateEmailAddress('invalid-email'),
        throwsA(isA<ValidationFailure>()),
      );
    });

    test('validates hostnames and rejects URL schemes or spaces', () {
      expect(
        ConnectionValidator.validateHostname('imap.example.com'),
        'imap.example.com',
      );
      expect(ConnectionValidator.validateHostname('127.0.0.1'), '127.0.0.1');
      expect(
        () => ConnectionValidator.validateHostname('https://imap.example.com'),
        throwsA(isA<ValidationFailure>()),
      );
      expect(
        () => ConnectionValidator.validateHostname('imap example.com'),
        throwsA(isA<ValidationFailure>()),
      );
    });

    test('validates port range 1..65535', () {
      expect(ConnectionValidator.validatePort(993), 993);
      expect(ConnectionValidator.validatePort(587), 587);
      expect(
        () => ConnectionValidator.validatePort(0),
        throwsA(isA<ValidationFailure>()),
      );
      expect(
        () => ConnectionValidator.validatePort(65536),
        throwsA(isA<ValidationFailure>()),
      );
    });

    test('blocks unencrypted TLS mode unless explicitly allowed', () {
      expect(
        () => ConnectionValidator.validateTlsPolicy(TlsSecurityMode.none),
        throwsA(isA<SecurityDowngradeFailure>()),
      );
      expect(
        () => ConnectionValidator.validateTlsPolicy(
          TlsSecurityMode.none,
          allowInsecure: true,
        ),
        returnsNormally,
      );
    });

    test(
      'validates full account with distinct incoming and outgoing hosts',
      () {
        const account = EmailAccount(
          id: 'acc-1',
          emailAddress: 'alex@example.com',
          displayName: 'Alex',
          username: 'alex@example.com',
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

        expect(
          () => ConnectionValidator.validateAccount(account),
          returnsNormally,
        );
      },
    );
  });
}
