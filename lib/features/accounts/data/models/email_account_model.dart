import 'package:mail_forge/features/accounts/domain/entities/auth_method.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_provider_info.dart';
import 'package:mail_forge/features/accounts/domain/entities/server_endpoint.dart';

/// JSON serialization adapter for [EmailAccount] metadata.
///
/// Passwords, app passwords, and OAuth tokens are never serialized here.
abstract final class EmailAccountModel {
  static Map<String, dynamic> toJson(EmailAccount account) {
    return <String, dynamic>{
      'id': account.id,
      'emailAddress': account.emailAddress,
      'displayName': account.displayName,
      'username': account.username,
      'incomingServer': _endpointToJson(account.incomingServer),
      'outgoingServer': _endpointToJson(account.outgoingServer),
      'authReference': _authRefToJson(account.authReference),
      'providerInfo': _providerToJson(account.providerInfo),
      'status': account.status.name,
      'isDefault': account.isDefault,
      if (account.lastSyncedAt != null)
        'lastSyncedAt': account.lastSyncedAt!.toUtc().toIso8601String(),
      if (account.lastErrorMessage != null)
        'lastErrorMessage': account.lastErrorMessage,
    };
  }

  static EmailAccount fromJson(Map<String, dynamic> json) {
    final lastSyncedRaw = json['lastSyncedAt'] as String?;
    return EmailAccount(
      id: json['id'] as String,
      emailAddress: json['emailAddress'] as String,
      displayName: json['displayName'] as String,
      username: json['username'] as String,
      incomingServer: _endpointFromJson(
        json['incomingServer'] as Map<String, dynamic>,
      ),
      outgoingServer: _endpointFromJson(
        json['outgoingServer'] as Map<String, dynamic>,
      ),
      authReference: _authRefFromJson(
        json['authReference'] as Map<String, dynamic>,
      ),
      providerInfo: json['providerInfo'] is Map<String, dynamic>
          ? _providerFromJson(json['providerInfo'] as Map<String, dynamic>)
          : EmailProviderInfo.custom,
      status: AccountConnectionStatus.values.firstWhere(
        (s) => s.name == json['status'],
        orElse: () => AccountConnectionStatus.unverified,
      ),
      isDefault: json['isDefault'] as bool? ?? false,
      lastSyncedAt: lastSyncedRaw != null
          ? DateTime.tryParse(lastSyncedRaw)
          : null,
      lastErrorMessage: json['lastErrorMessage'] as String?,
    );
  }

  static Map<String, dynamic> _endpointToJson(ServerEndpointConfig endpoint) {
    return <String, dynamic>{
      'hostname': endpoint.hostname,
      'port': endpoint.port,
      'securityMode': endpoint.securityMode.name,
      'isOutgoing': endpoint.isOutgoing,
      'allowUntrustedCertificate': endpoint.allowUntrustedCertificate,
      if (endpoint.incomingProtocol != null)
        'incomingProtocol': endpoint.incomingProtocol!.name,
    };
  }

  static ServerEndpointConfig _endpointFromJson(Map<String, dynamic> json) {
    final protocolName = json['incomingProtocol'] as String?;
    return ServerEndpointConfig(
      hostname: json['hostname'] as String,
      port: json['port'] as int,
      securityMode: TlsSecurityMode.values.firstWhere(
        (m) => m.name == json['securityMode'],
        orElse: () => TlsSecurityMode.sslTls,
      ),
      isOutgoing: json['isOutgoing'] as bool,
      allowUntrustedCertificate:
          json['allowUntrustedCertificate'] as bool? ?? false,
      incomingProtocol: protocolName != null
          ? IncomingProtocol.values.firstWhere(
              (p) => p.name == protocolName,
              orElse: () => IncomingProtocol.imap,
            )
          : null,
    );
  }

  static Map<String, dynamic> _authRefToJson(EmailAuthReference ref) {
    return <String, dynamic>{
      'credentialKey': ref.credentialKey,
      'method': ref.method.name,
      if (ref.oauthProviderId != null) 'oauthProviderId': ref.oauthProviderId,
      if (ref.tokenExpiresAt != null)
        'tokenExpiresAt': ref.tokenExpiresAt!.toUtc().toIso8601String(),
    };
  }

  static EmailAuthReference _authRefFromJson(Map<String, dynamic> json) {
    final expiresRaw = json['tokenExpiresAt'] as String?;
    return EmailAuthReference(
      credentialKey: json['credentialKey'] as String,
      method: EmailAuthMethod.values.firstWhere(
        (m) => m.name == json['method'],
        orElse: () => EmailAuthMethod.password,
      ),
      oauthProviderId: json['oauthProviderId'] as String?,
      tokenExpiresAt: expiresRaw != null ? DateTime.tryParse(expiresRaw) : null,
    );
  }

  static Map<String, dynamic> _providerToJson(EmailProviderInfo info) {
    return <String, dynamic>{
      'providerId': info.providerId,
      'displayName': info.displayName,
      'supportsAppPasswords': info.supportsAppPasswords,
      'supportsOAuth2': info.supportsOAuth2,
      'requiresOAuth2OrAppPassword': info.requiresOAuth2OrAppPassword,
      if (info.policyNote != null) 'policyNote': info.policyNote,
      if (info.documentationUrl != null)
        'documentationUrl': info.documentationUrl,
    };
  }

  static EmailProviderInfo _providerFromJson(Map<String, dynamic> json) {
    return EmailProviderInfo(
      providerId: json['providerId'] as String? ?? 'custom',
      displayName: json['displayName'] as String? ?? 'Custom IMAP / SMTP',
      supportsAppPasswords: json['supportsAppPasswords'] as bool? ?? false,
      supportsOAuth2: json['supportsOAuth2'] as bool? ?? false,
      requiresOAuth2OrAppPassword:
          json['requiresOAuth2OrAppPassword'] as bool? ?? false,
      policyNote: json['policyNote'] as String?,
      documentationUrl: json['documentationUrl'] as String?,
    );
  }
}
