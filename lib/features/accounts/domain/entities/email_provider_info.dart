import 'package:flutter/foundation.dart';

/// Provider metadata and authentication policy notes for an email domain.
@immutable
class EmailProviderInfo {
  const EmailProviderInfo({
    required this.providerId,
    required this.displayName,
    this.supportsAppPasswords = false,
    this.supportsOAuth2 = false,
    this.requiresOAuth2OrAppPassword = false,
    this.policyNote,
    this.documentationUrl,
  });

  final String providerId;
  final String displayName;
  final bool supportsAppPasswords;
  final bool supportsOAuth2;
  final bool requiresOAuth2OrAppPassword;
  final String? policyNote;
  final String? documentationUrl;

  static const EmailProviderInfo custom = EmailProviderInfo(
    providerId: 'custom',
    displayName: 'Custom IMAP / SMTP',
  );

  EmailProviderInfo copyWith({
    String? providerId,
    String? displayName,
    bool? supportsAppPasswords,
    bool? supportsOAuth2,
    bool? requiresOAuth2OrAppPassword,
    String? policyNote,
    String? documentationUrl,
  }) {
    return EmailProviderInfo(
      providerId: providerId ?? this.providerId,
      displayName: displayName ?? this.displayName,
      supportsAppPasswords: supportsAppPasswords ?? this.supportsAppPasswords,
      supportsOAuth2: supportsOAuth2 ?? this.supportsOAuth2,
      requiresOAuth2OrAppPassword:
          requiresOAuth2OrAppPassword ?? this.requiresOAuth2OrAppPassword,
      policyNote: policyNote ?? this.policyNote,
      documentationUrl: documentationUrl ?? this.documentationUrl,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is EmailProviderInfo &&
        other.providerId == providerId &&
        other.displayName == displayName &&
        other.supportsAppPasswords == supportsAppPasswords &&
        other.supportsOAuth2 == supportsOAuth2 &&
        other.requiresOAuth2OrAppPassword == requiresOAuth2OrAppPassword &&
        other.policyNote == policyNote &&
        other.documentationUrl == documentationUrl;
  }

  @override
  int get hashCode => Object.hash(
    providerId,
    displayName,
    supportsAppPasswords,
    supportsOAuth2,
    requiresOAuth2OrAppPassword,
    policyNote,
    documentationUrl,
  );
}
