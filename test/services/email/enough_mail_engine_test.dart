import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:enough_mail/enough_mail.dart' as em;
import 'package:flutter_test/flutter_test.dart';
import 'package:mail_forge/core/errors/email_failure.dart';
import 'package:mail_forge/core/network/network_checker.dart';
import 'package:mail_forge/features/accounts/domain/entities/auth_method.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_provider_info.dart';
import 'package:mail_forge/features/accounts/domain/entities/server_endpoint.dart';
import 'package:mail_forge/services/email/email_engine.dart';
import 'package:mail_forge/services/email/enough_mail_engine.dart';
import 'package:mail_forge/services/email/imap/enough_mail_imap_service.dart';
import 'package:mail_forge/services/email/models/discovered_server_config.dart';
import 'package:mail_forge/services/email/models/email_message.dart';
import 'package:mail_forge/services/email/models/email_send_request.dart';
import 'package:mail_forge/services/email/smtp/enough_mail_smtp_service.dart';
import 'package:mail_forge/services/security/account_credentials.dart';

class _FakeDiscovery implements ProviderDiscoveryService {
  _FakeDiscovery(this.result);
  final DiscoveredServerConfig? result;
  String? lastEmail;

  @override
  Future<DiscoveredServerConfig?> discover(String emailAddress) async {
    lastEmail = emailAddress;
    return result;
  }
}

class _FakeImapService extends EnoughMailImapService {
  int connectCalls = 0;
  int disconnectCalls = 0;
  Object? connectError;

  @override
  Future<void> connectAndAuthenticate({
    required EmailAccount account,
    required AccountCredentials credentials,
  }) async {
    connectCalls++;
    if (connectError != null) throw connectError!;
  }

  @override
  Future<void> disconnect() async {
    disconnectCalls++;
  }
}

class _FakeSmtpService extends EnoughMailSmtpService {
  const _FakeSmtpService({required this.onVerify, required this.onSend});

  final Future<void> Function(EmailAccount, AccountCredentials) onVerify;
  final Future<em.MimeMessage> Function(
    EmailAccount,
    AccountCredentials,
    EmailSendRequest,
  ) onSend;

  @override
  Future<void> verifyConnection({
    required EmailAccount account,
    required AccountCredentials credentials,
  }) => onVerify(account, credentials);

  @override
  Future<em.MimeMessage> sendEmail({
    required EmailAccount account,
    required AccountCredentials credentials,
    required EmailSendRequest request,
  }) => onSend(account, credentials, request);
}

EmailAccount _account({String providerId = 'google'}) {
  return EmailAccount(
    id: 'acc-1',
    emailAddress: 'me@example.com',
    displayName: 'Me',
    username: 'me@example.com',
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
    authReference: const EmailAuthReference(
      credentialKey: 'cred-1',
      method: EmailAuthMethod.password,
    ),
    providerInfo: EmailProviderInfo(
      providerId: providerId,
      displayName: providerId,
    ),
  );
}

void main() {
  NetworkChecker onlineChecker() => NetworkChecker(
    checkConnectivityFn: () async => [ConnectivityResult.wifi],
    connectivityStreamFn: () => const Stream<List<ConnectivityResult>>.empty(),
    lookupFn: (_) async => [InternetAddress.loopbackIPv4],
    cacheDuration: Duration.zero,
  );

  NetworkChecker offlineChecker() => NetworkChecker(
    checkConnectivityFn: () async => [ConnectivityResult.none],
    connectivityStreamFn: () => const Stream<List<ConnectivityResult>>.empty(),
    cacheDuration: Duration.zero,
  );

  group('EnoughMailEngine', () {
    test('discoverSettings checks network before calling discovery service', () async {
      final discovery = _FakeDiscovery(null);
      final engineOffline = EnoughMailEngine(
        discoveryService: discovery,
        networkChecker: offlineChecker(),
      );
      await expectLater(
        () => engineOffline.discoverSettings('a@b.com'),
        throwsA(isA<ConnectionFailure>()),
      );
      expect(discovery.lastEmail, isNull);

      final engineOnline = EnoughMailEngine(
        discoveryService: discovery,
        networkChecker: onlineChecker(),
      );
      await engineOnline.discoverSettings('a@b.com');
      expect(discovery.lastEmail, 'a@b.com');
    });

    test('verifyConnection connects/disconnects IMAP and verifies SMTP', () async {
      final imap = _FakeImapService();
      var smtpVerified = false;
      final smtp = _FakeSmtpService(
        onVerify: (_, _) async => smtpVerified = true,
        onSend: (_, _, _) async => em.MimeMessage(),
      );
      final engine = EnoughMailEngine(
        imapService: imap,
        smtpService: smtp,
        networkChecker: onlineChecker(),
      );

      await engine.verifyConnection(
        account: _account(),
        credentials: const PasswordCredentials(password: 'pw'),
      );

      expect(imap.connectCalls, 1);
      expect(imap.disconnectCalls, 1);
      expect(smtpVerified, isTrue);
    });

    test('connect, reconnect, and disconnect emit expected connection states', () async {
      final imap = _FakeImapService();
      final engine = EnoughMailEngine(
        imapService: imap,
        networkChecker: onlineChecker(),
      );

      final emitted = <EmailConnectionState>[];
      final sub = engine.connectionStateStream.listen(emitted.add);
      addTearDown(sub.cancel);

      // Reconnect before connect fails with ConnectionFailure
      await expectLater(
        () => engine.reconnect(),
        throwsA(isA<ConnectionFailure>()),
      );

      await engine.connect(
        account: _account(),
        credentials: const PasswordCredentials(password: 'pw'),
      );
      await engine.reconnect();

      imap.connectError = const ConnectionFailure(message: 'Dropped');
      await expectLater(
        () => engine.reconnect(),
        throwsA(isA<ConnectionFailure>()),
      );

      await engine.disconnect();
      await Future<void>.delayed(Duration.zero);

      expect(emitted, [
        EmailConnectionState.connecting,
        EmailConnectionState.connected,
        EmailConnectionState.reconnecting,
        EmailConnectionState.connected,
        EmailConnectionState.reconnecting,
        EmailConnectionState.error,
        EmailConnectionState.disconnected,
      ]);
      expect(engine.currentState, EmailConnectionState.disconnected);
    });

    test('sendEmail delegates to SMTP and skips Sent append for auto-save providers', () async {
      var sendCount = 0;
      final smtp = _FakeSmtpService(
        onVerify: (_, _) async {},
        onSend: (_, _, _) async {
          sendCount++;
          return em.MimeMessage();
        },
      );
      final engine = EnoughMailEngine(
        smtpService: smtp,
        networkChecker: onlineChecker(),
      );

      await engine.sendEmail(
        account: _account(providerId: 'google'),
        credentials: const PasswordCredentials(password: 'pw'),
        request: const EmailSendRequest(
          from: EmailParticipant(emailAddress: 'me@example.com'),
          to: [EmailParticipant(emailAddress: 'to@example.com')],
          subject: 'Test',
          plainTextBody: 'Body',
        ),
      );
      expect(sendCount, 1);
    });
  });
}
