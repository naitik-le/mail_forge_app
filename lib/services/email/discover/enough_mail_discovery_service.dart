import 'package:enough_mail/enough_mail.dart' as em;

import 'package:mail_forge/core/errors/email_failure.dart';
import 'package:mail_forge/core/validation/connection_validator.dart';
import 'package:mail_forge/features/accounts/domain/entities/auth_method.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_provider_info.dart';
import 'package:mail_forge/features/accounts/domain/entities/server_endpoint.dart';
import 'package:mail_forge/services/email/email_engine.dart';
import 'package:mail_forge/services/email/models/discovered_server_config.dart';

typedef EnoughMailDiscoverFn =
    Future<em.ClientConfig?> Function(String emailAddress);

/// Automatic provider settings discovery backed by `enough_mail`'s [em.Discover].
///
/// Never assumes MX records alone identify IMAP/SMTP hosts and never assumes
/// incoming and outgoing servers share a hostname.
class EnoughMailDiscoveryService implements ProviderDiscoveryService {
  EnoughMailDiscoveryService({EnoughMailDiscoverFn? discoverFn})
    : _discoverFn = discoverFn ?? _defaultDiscover;

  final EnoughMailDiscoverFn _discoverFn;

  static Future<em.ClientConfig?> _defaultDiscover(String emailAddress) =>
      em.Discover.discover(emailAddress);

  @override
  Future<DiscoveredServerConfig?> discover(String emailAddress) async {
    final normalizedEmail = ConnectionValidator.validateEmailAddress(
      emailAddress,
    );
    final domain = normalizedEmail.split('@').last.toLowerCase();

    try {
      final config = await _discoverFn(normalizedEmail);
      if (config == null || !config.isValid) {
        return null;
      }

      final incoming =
          config.preferredIncomingImapServer ?? config.preferredIncomingServer;
      final outgoing =
          config.preferredOutgoingSmtpServer ?? config.preferredOutgoingServer;

      if (incoming == null || outgoing == null) {
        return null;
      }

      final incomingEndpoint = _mapServerConfig(incoming, isOutgoing: false);
      final outgoingEndpoint = _mapServerConfig(outgoing, isOutgoing: true);

      if (incomingEndpoint == null || outgoingEndpoint == null) {
        return null;
      }

      ConnectionValidator.validateEndpoint(incomingEndpoint);
      ConnectionValidator.validateEndpoint(outgoingEndpoint);

      final providerPolicy = _resolveProviderPolicy(
        domain: domain,
        discoveredName: config.displayName,
      );

      return DiscoveredServerConfig(
        emailAddress: normalizedEmail,
        providerInfo: providerPolicy.providerInfo,
        incomingServer: incomingEndpoint,
        outgoingServer: outgoingEndpoint,
        supportedAuthMethods: providerPolicy.supportedAuthMethods,
      );
    } on EmailFailure {
      rethrow;
    } catch (_) {
      throw const DiscoveryFailure(
        message:
            'Automatic server discovery failed. Please configure IMAP and SMTP manually.',
      );
    }
  }

  ServerEndpointConfig? _mapServerConfig(
    em.ServerConfig server, {
    required bool isOutgoing,
  }) {
    final hostname = server.hostname;
    final port = server.port;
    if (hostname.trim().isEmpty) {
      return null;
    }

    final securityMode = switch (server.socketType) {
      em.SocketType.ssl => TlsSecurityMode.sslTls,
      em.SocketType.starttls => TlsSecurityMode.startTls,
      em.SocketType.plain ||
      em.SocketType.plainNoStartTls ||
      em.SocketType.unknown => TlsSecurityMode.none,
    };

    final IncomingProtocol? incomingProtocol = isOutgoing
        ? null
        : switch (server.type) {
            em.ServerType.pop => IncomingProtocol.pop3,
            em.ServerType.imap || _ => IncomingProtocol.imap,
          };

    return ServerEndpointConfig(
      hostname: hostname.trim(),
      port: port,
      securityMode: securityMode,
      isOutgoing: isOutgoing,
      incomingProtocol: incomingProtocol,
    );
  }

  _ProviderPolicy _resolveProviderPolicy({
    required String domain,
    String? discoveredName,
  }) {
    if (domain == 'gmail.com' || domain == 'googlemail.com') {
      return const _ProviderPolicy(
        providerInfo: EmailProviderInfo(
          providerId: 'google',
          displayName: 'Google / Gmail',
          supportsAppPasswords: true,
          supportsOAuth2: true,
          requiresOAuth2OrAppPassword: true,
          policyNote:
              'Gmail requires OAuth 2.0 or an App Password when 2-Step Verification is enabled. Standard account passwords are not accepted.',
        ),
        supportedAuthMethods: [
          EmailAuthMethod.oauth2,
          EmailAuthMethod.appPassword,
        ],
      );
    }

    if (domain == 'outlook.com' ||
        domain == 'hotmail.com' ||
        domain == 'live.com' ||
        domain == 'office365.com') {
      return const _ProviderPolicy(
        providerInfo: EmailProviderInfo(
          providerId: 'microsoft',
          displayName: 'Microsoft / Outlook',
          supportsAppPasswords: false,
          supportsOAuth2: true,
          requiresOAuth2OrAppPassword: true,
          policyNote:
              'Microsoft personal and Microsoft 365 accounts require OAuth 2.0 modern authentication.',
        ),
        supportedAuthMethods: [EmailAuthMethod.oauth2],
      );
    }

    if (domain == 'yahoo.com' || domain == 'ymail.com') {
      return const _ProviderPolicy(
        providerInfo: EmailProviderInfo(
          providerId: 'yahoo',
          displayName: 'Yahoo Mail',
          supportsAppPasswords: true,
          supportsOAuth2: true,
          requiresOAuth2OrAppPassword: true,
          policyNote:
              'Yahoo Mail requires an App Password or OAuth 2.0 for third-party IMAP/SMTP clients.',
        ),
        supportedAuthMethods: [
          EmailAuthMethod.appPassword,
          EmailAuthMethod.oauth2,
        ],
      );
    }

    if (domain == 'icloud.com' || domain == 'me.com' || domain == 'mac.com') {
      return const _ProviderPolicy(
        providerInfo: EmailProviderInfo(
          providerId: 'icloud',
          displayName: 'Apple iCloud Mail',
          supportsAppPasswords: true,
          supportsOAuth2: false,
          requiresOAuth2OrAppPassword: true,
          policyNote:
              'iCloud Mail requires an app-specific password generated from your Apple Account security settings.',
        ),
        supportedAuthMethods: [EmailAuthMethod.appPassword],
      );
    }

    if (domain == 'zoho.com' || domain == 'zohomail.com') {
      return const _ProviderPolicy(
        providerInfo: EmailProviderInfo(
          providerId: 'zoho',
          displayName: 'Zoho Mail',
          supportsAppPasswords: true,
          supportsOAuth2: true,
          requiresOAuth2OrAppPassword: false,
          policyNote:
              'Zoho Mail supports IMAP/SMTP with an App Password (when 2FA is enabled) or OAuth 2.0.',
        ),
        supportedAuthMethods: [
          EmailAuthMethod.appPassword,
          EmailAuthMethod.password,
          EmailAuthMethod.oauth2,
        ],
      );
    }

    return _ProviderPolicy(
      providerInfo: EmailProviderInfo(
        providerId: domain,
        displayName:
            (discoveredName != null && discoveredName.trim().isNotEmpty)
            ? discoveredName.trim()
            : domain,
        supportsAppPasswords: true,
        supportsOAuth2: false,
      ),
      supportedAuthMethods: const [
        EmailAuthMethod.password,
        EmailAuthMethod.appPassword,
      ],
    );
  }
}

class _ProviderPolicy {
  const _ProviderPolicy({
    required this.providerInfo,
    required this.supportedAuthMethods,
  });

  final EmailProviderInfo providerInfo;
  final List<EmailAuthMethod> supportedAuthMethods;
}
