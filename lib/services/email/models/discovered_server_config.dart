import 'package:flutter/foundation.dart';

import 'package:mail_forge/features/accounts/domain/entities/auth_method.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_provider_info.dart';
import 'package:mail_forge/features/accounts/domain/entities/server_endpoint.dart';

/// Result of automatic provider settings discovery for an email address.
@immutable
class DiscoveredServerConfig {
  const DiscoveredServerConfig({
    required this.emailAddress,
    required this.providerInfo,
    required this.incomingServer,
    required this.outgoingServer,
    this.supportedAuthMethods = const <EmailAuthMethod>[
      EmailAuthMethod.password,
    ],
  });

  final String emailAddress;
  final EmailProviderInfo providerInfo;
  final ServerEndpointConfig incomingServer;
  final ServerEndpointConfig outgoingServer;
  final List<EmailAuthMethod> supportedAuthMethods;
}
