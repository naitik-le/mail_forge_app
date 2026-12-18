import 'package:mail_forge/core/errors/email_failure.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/accounts/domain/entities/server_endpoint.dart';

/// Validates email addresses, server hostnames, ports, and TLS policies.
abstract final class ConnectionValidator {
  static final RegExp _emailRegex = RegExp(
    r'^[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}$',
  );

  static final RegExp _hostnameRegex = RegExp(
    r'^(?=.{1,253}$)(?:[A-Za-z0-9](?:[A-Za-z0-9\-]{0,61}[A-Za-z0-9])?\.)+[A-Za-z]{2,63}$',
  );

  static final RegExp _ipv4Regex = RegExp(
    r'^(?:25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)(?:\.(?:25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)){3}$',
  );

  /// Validates an email address format. Throws [ValidationFailure] if invalid.
  static String validateEmailAddress(String email) {
    final trimmed = email.trim();
    if (trimmed.isEmpty) {
      throw const ValidationFailure(message: 'Email address is required.');
    }
    if (!_emailRegex.hasMatch(trimmed)) {
      throw const ValidationFailure(message: 'Enter a valid email address.');
    }
    return trimmed;
  }

  /// Validates a mail server hostname (not a URL with scheme or path).
  static String validateHostname(
    String hostname, {
    String fieldLabel = 'Server hostname',
  }) {
    final trimmed = hostname.trim();
    if (trimmed.isEmpty) {
      throw ValidationFailure(message: '$fieldLabel is required.');
    }
    if (trimmed.contains('://') ||
        trimmed.contains('/') ||
        trimmed.contains(' ')) {
      throw ValidationFailure(
        message:
            '$fieldLabel must be a valid hostname without scheme or spaces.',
      );
    }
    if (!_hostnameRegex.hasMatch(trimmed) &&
        !_ipv4Regex.hasMatch(trimmed) &&
        trimmed.toLowerCase() != 'localhost') {
      throw ValidationFailure(
        message: '$fieldLabel is not a valid domain name or IPv4 address.',
      );
    }
    return trimmed;
  }

  /// Validates a TCP port number (1-65535).
  static int validatePort(int port, {String fieldLabel = 'Port'}) {
    if (port < 1 || port > 65535) {
      throw ValidationFailure(
        message: '$fieldLabel must be between 1 and 65535.',
      );
    }
    return port;
  }

  /// Enforces TLS security policy: refuses unencrypted connections unless
  /// [allowInsecure] is explicitly true. Never silently downgrades TLS.
  static void validateTlsPolicy(
    TlsSecurityMode securityMode, {
    bool allowInsecure = false,
    String endpointLabel = 'mail server',
  }) {
    if (securityMode == TlsSecurityMode.none && !allowInsecure) {
      throw SecurityDowngradeFailure(
        message:
            'Unencrypted connections to $endpointLabel are disabled. Select SSL/TLS or STARTTLS.',
      );
    }
  }

  /// Validates a complete [ServerEndpointConfig].
  static void validateEndpoint(
    ServerEndpointConfig endpoint, {
    bool allowInsecure = false,
  }) {
    final label = endpoint.isOutgoing
        ? 'Outgoing SMTP server'
        : 'Incoming server';
    validateHostname(endpoint.hostname, fieldLabel: '$label hostname');
    validatePort(endpoint.port, fieldLabel: '$label port');
    validateTlsPolicy(
      endpoint.securityMode,
      allowInsecure: allowInsecure,
      endpointLabel: label,
    );
  }

  /// Validates a full [EmailAccount] configuration before connection or saving.
  static void validateAccount(
    EmailAccount account, {
    bool allowInsecure = false,
  }) {
    validateEmailAddress(account.emailAddress);
    if (account.username.trim().isEmpty) {
      throw const ValidationFailure(message: 'Username is required.');
    }
    if (account.incomingServer.isOutgoing) {
      throw const ValidationFailure(
        message: 'Incoming server configuration cannot be marked as outgoing.',
      );
    }
    if (!account.outgoingServer.isOutgoing) {
      throw const ValidationFailure(
        message: 'Outgoing server configuration must be marked as outgoing.',
      );
    }
    validateEndpoint(account.incomingServer, allowInsecure: allowInsecure);
    validateEndpoint(account.outgoingServer, allowInsecure: allowInsecure);
  }
}
