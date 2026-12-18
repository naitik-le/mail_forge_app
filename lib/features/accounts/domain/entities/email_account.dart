import 'package:flutter/foundation.dart';

import 'package:mail_forge/features/accounts/domain/entities/auth_method.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_provider_info.dart';
import 'package:mail_forge/features/accounts/domain/entities/server_endpoint.dart';

/// Connection lifecycle state for a configured email account.
enum AccountConnectionStatus {
  unverified,
  connected,
  authRequired,
  error,
  disconnected,
}

/// Provider-independent domain entity representing a user's email account.
///
/// Secrets (passwords, app passwords, OAuth tokens) are never stored on this
/// entity; it holds only an [EmailAuthReference] pointing to [CredentialVault].
@immutable
class EmailAccount {
  const EmailAccount({
    required this.id,
    required this.emailAddress,
    required this.displayName,
    required this.username,
    required this.incomingServer,
    required this.outgoingServer,
    required this.authReference,
    this.providerInfo = EmailProviderInfo.custom,
    this.status = AccountConnectionStatus.unverified,
    this.isDefault = false,
    this.lastSyncedAt,
    this.lastErrorMessage,
  });

  final String id;
  final String emailAddress;
  final String displayName;
  final String username;
  final ServerEndpointConfig incomingServer;
  final ServerEndpointConfig outgoingServer;
  final EmailAuthReference authReference;
  final EmailProviderInfo providerInfo;
  final AccountConnectionStatus status;
  final bool isDefault;
  final DateTime? lastSyncedAt;
  final String? lastErrorMessage;

  EmailAccount copyWith({
    String? id,
    String? emailAddress,
    String? displayName,
    String? username,
    ServerEndpointConfig? incomingServer,
    ServerEndpointConfig? outgoingServer,
    EmailAuthReference? authReference,
    EmailProviderInfo? providerInfo,
    AccountConnectionStatus? status,
    bool? isDefault,
    DateTime? lastSyncedAt,
    String? lastErrorMessage,
    bool clearLastError = false,
  }) {
    return EmailAccount(
      id: id ?? this.id,
      emailAddress: emailAddress ?? this.emailAddress,
      displayName: displayName ?? this.displayName,
      username: username ?? this.username,
      incomingServer: incomingServer ?? this.incomingServer,
      outgoingServer: outgoingServer ?? this.outgoingServer,
      authReference: authReference ?? this.authReference,
      providerInfo: providerInfo ?? this.providerInfo,
      status: status ?? this.status,
      isDefault: isDefault ?? this.isDefault,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      lastErrorMessage: clearLastError
          ? null
          : (lastErrorMessage ?? this.lastErrorMessage),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is EmailAccount &&
        other.id == id &&
        other.emailAddress == emailAddress &&
        other.displayName == displayName &&
        other.username == username &&
        other.incomingServer == incomingServer &&
        other.outgoingServer == outgoingServer &&
        other.authReference == authReference &&
        other.providerInfo == providerInfo &&
        other.status == status &&
        other.isDefault == isDefault &&
        other.lastSyncedAt == lastSyncedAt &&
        other.lastErrorMessage == lastErrorMessage;
  }

  @override
  int get hashCode => Object.hash(
    id,
    emailAddress,
    displayName,
    username,
    incomingServer,
    outgoingServer,
    authReference,
    providerInfo,
    status,
    isDefault,
    lastSyncedAt,
    lastErrorMessage,
  );
}
