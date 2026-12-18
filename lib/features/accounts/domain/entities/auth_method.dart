import 'package:flutter/foundation.dart';

/// Supported authentication mechanisms for mail servers.
enum EmailAuthMethod {
  /// Standard username and password authentication.
  password,

  /// Provider-issued App Password (e.g. Yahoo, iCloud, or legacy Gmail with 2FA).
  appPassword,

  /// OAuth 2.0 bearer/XOAUTH2 token authentication.
  oauth2,
}

/// Non-secret authentication metadata stored alongside an [EmailAccount].
///
/// Actual passwords, app passwords, and OAuth tokens are stored exclusively
/// in [CredentialVault] and never placed in this reference.
@immutable
class EmailAuthReference {
  const EmailAuthReference({
    required this.credentialKey,
    required this.method,
    this.oauthProviderId,
    this.tokenExpiresAt,
  });

  /// Reference key used to look up secrets in [CredentialVault].
  final String credentialKey;
  final EmailAuthMethod method;
  final String? oauthProviderId;
  final DateTime? tokenExpiresAt;

  EmailAuthReference copyWith({
    String? credentialKey,
    EmailAuthMethod? method,
    String? oauthProviderId,
    DateTime? tokenExpiresAt,
  }) {
    return EmailAuthReference(
      credentialKey: credentialKey ?? this.credentialKey,
      method: method ?? this.method,
      oauthProviderId: oauthProviderId ?? this.oauthProviderId,
      tokenExpiresAt: tokenExpiresAt ?? this.tokenExpiresAt,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is EmailAuthReference &&
        other.credentialKey == credentialKey &&
        other.method == method &&
        other.oauthProviderId == oauthProviderId &&
        other.tokenExpiresAt == tokenExpiresAt;
  }

  @override
  int get hashCode =>
      Object.hash(credentialKey, method, oauthProviderId, tokenExpiresAt);
}
