import 'package:flutter/foundation.dart';

import 'package:mail_forge/features/accounts/domain/entities/auth_method.dart';

/// Secret credentials stored in [CredentialVault], strictly separated from
/// ordinary account and email metadata.
///
/// Implementations intentionally redact sensitive fields in [toString].
@immutable
sealed class AccountCredentials {
  const AccountCredentials();

  EmailAuthMethod get authMethod;

  Map<String, dynamic> toJson();

  factory AccountCredentials.fromJson(Map<String, dynamic> json) {
    final type = json['type'] as String?;
    switch (type) {
      case 'password':
      case 'appPassword':
        return PasswordCredentials(
          password: json['password'] as String? ?? '',
          isAppPassword: type == 'appPassword',
        );
      case 'oauth2':
        final expiresRaw = json['expiresAt'] as String?;
        return OAuth2Credentials(
          accessToken: json['accessToken'] as String? ?? '',
          refreshToken: json['refreshToken'] as String?,
          expiresAt: expiresRaw != null ? DateTime.tryParse(expiresRaw) : null,
          scopes:
              (json['scopes'] as List<dynamic>?)
                  ?.whereType<String>()
                  .toList() ??
              const <String>[],
        );
      default:
        throw FormatException('Unsupported credential type: $type');
    }
  }
}

/// Username/password or provider-issued App Password credentials.
@immutable
final class PasswordCredentials extends AccountCredentials {
  const PasswordCredentials({
    required this.password,
    this.isAppPassword = false,
  });

  final String password;
  final bool isAppPassword;

  @override
  EmailAuthMethod get authMethod =>
      isAppPassword ? EmailAuthMethod.appPassword : EmailAuthMethod.password;

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'type': isAppPassword ? 'appPassword' : 'password',
    'password': password,
  };

  @override
  String toString() =>
      'PasswordCredentials(isAppPassword: $isAppPassword, password: [REDACTED])';

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is PasswordCredentials &&
        other.password == password &&
        other.isAppPassword == isAppPassword;
  }

  @override
  int get hashCode => Object.hash(password, isAppPassword);
}

/// OAuth 2.0 access and refresh token credentials.
@immutable
final class OAuth2Credentials extends AccountCredentials {
  const OAuth2Credentials({
    required this.accessToken,
    this.refreshToken,
    this.expiresAt,
    this.scopes = const <String>[],
  });

  final String accessToken;
  final String? refreshToken;
  final DateTime? expiresAt;
  final List<String> scopes;

  @override
  EmailAuthMethod get authMethod => EmailAuthMethod.oauth2;

  /// Returns true if [expiresAt] is known and already in the past.
  bool isExpired({DateTime? now}) {
    final expiry = expiresAt;
    if (expiry == null) return false;
    return !(now ?? DateTime.now().toUtc()).isBefore(expiry.toUtc());
  }

  /// Returns true if the token is expired or within [leeway] of expiration.
  bool needsRefresh({
    Duration leeway = const Duration(minutes: 5),
    DateTime? now,
  }) {
    final expiry = expiresAt;
    if (expiry == null) return false;
    final checkTime = (now ?? DateTime.now().toUtc()).add(leeway);
    return !checkTime.isBefore(expiry.toUtc());
  }

  OAuth2Credentials copyWith({
    String? accessToken,
    String? refreshToken,
    DateTime? expiresAt,
    List<String>? scopes,
  }) {
    return OAuth2Credentials(
      accessToken: accessToken ?? this.accessToken,
      refreshToken: refreshToken ?? this.refreshToken,
      expiresAt: expiresAt ?? this.expiresAt,
      scopes: scopes ?? this.scopes,
    );
  }

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'type': 'oauth2',
    'accessToken': accessToken,
    if (refreshToken != null) 'refreshToken': refreshToken,
    if (expiresAt != null) 'expiresAt': expiresAt!.toUtc().toIso8601String(),
    if (scopes.isNotEmpty) 'scopes': scopes,
  };

  @override
  String toString() =>
      'OAuth2Credentials(accessToken: [REDACTED], hasRefreshToken: ${refreshToken != null && refreshToken!.isNotEmpty}, expiresAt: $expiresAt)';

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is OAuth2Credentials &&
        other.accessToken == accessToken &&
        other.refreshToken == refreshToken &&
        other.expiresAt == expiresAt &&
        listEquals(other.scopes, scopes);
  }

  @override
  int get hashCode =>
      Object.hash(accessToken, refreshToken, expiresAt, Object.hashAll(scopes));
}
