import 'package:enough_mail/enough_mail.dart' as em;
import 'package:flutter_test/flutter_test.dart';
import 'package:mail_forge/features/accounts/domain/entities/auth_method.dart';
import 'package:mail_forge/features/accounts/domain/entities/server_endpoint.dart';
import 'package:mail_forge/services/email/discover/enough_mail_discovery_service.dart';

void main() {
  group('EnoughMailDiscoveryService', () {
    test(
      'maps discovered IMAP and SMTP endpoints and provider policy',
      () async {
        final service = EnoughMailDiscoveryService(
          discoverFn: (_) async => em.ClientConfig(
            emailProviders: [
              em.ConfigEmailProvider(
                id: 'gmail',
                displayName: 'Google Mail',
                incomingServers: [
                  em.ServerConfig(
                    type: em.ServerType.imap,
                    hostname: 'imap.gmail.com',
                    port: 993,
                    socketType: em.SocketType.ssl,
                    authentication: em.Authentication.oauth2,
                    usernameType: em.UsernameType.emailAddress,
                  ),
                ],
                outgoingServers: [
                  em.ServerConfig(
                    type: em.ServerType.smtp,
                    hostname: 'smtp.gmail.com',
                    port: 465,
                    socketType: em.SocketType.ssl,
                    authentication: em.Authentication.oauth2,
                    usernameType: em.UsernameType.emailAddress,
                  ),
                ],
              ),
            ],
          ),
        );

        final result = await service.discover('user@gmail.com');
        expect(result, isNotNull);
        expect(result!.incomingServer.hostname, 'imap.gmail.com');
        expect(result.incomingServer.port, 993);
        expect(result.incomingServer.securityMode, TlsSecurityMode.sslTls);
        expect(result.outgoingServer.hostname, 'smtp.gmail.com');
        expect(result.outgoingServer.port, 465);
        expect(result.providerInfo.requiresOAuth2OrAppPassword, isTrue);
        expect(result.supportedAuthMethods, contains(EmailAuthMethod.oauth2));
      },
    );

    test('returns null when discovery fails to find valid servers', () async {
      final service = EnoughMailDiscoveryService(discoverFn: (_) async => null);

      final result = await service.discover('user@custom-domain.example');
      expect(result, isNull);
    });
  });
}
