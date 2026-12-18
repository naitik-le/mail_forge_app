import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:mail_forge/core/errors/email_failure.dart';
import 'package:mail_forge/features/accounts/domain/entities/auth_method.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_provider_info.dart';
import 'package:mail_forge/features/accounts/domain/entities/server_endpoint.dart';
import 'package:mail_forge/features/accounts/presentation/providers/accounts_provider.dart';
import 'package:mail_forge/features/accounts/presentation/providers/email_core_providers.dart';
import 'package:mail_forge/services/security/account_credentials.dart';

/// Well-known provider presets for display and fallback configuration.
class KnownProviderPreset {
  const KnownProviderPreset({
    required this.providerInfo,
    required this.supportedAuthMethods,
    this.defaultImapHost = '',
    this.defaultImapPort = 993,
    this.defaultImapTls = TlsSecurityMode.sslTls,
    this.defaultSmtpHost = '',
    this.defaultSmtpPort = 465,
    this.defaultSmtpTls = TlsSecurityMode.sslTls,
  });

  final EmailProviderInfo providerInfo;
  final List<EmailAuthMethod> supportedAuthMethods;
  final String defaultImapHost;
  final int defaultImapPort;
  final TlsSecurityMode defaultImapTls;
  final String defaultSmtpHost;
  final int defaultSmtpPort;
  final TlsSecurityMode defaultSmtpTls;

  static KnownProviderPreset detectFromEmail(String emailAddress) {
    final parts = emailAddress.trim().toLowerCase().split('@');
    final domain = parts.length == 2 ? parts[1] : '';

    if (domain == 'gmail.com' || domain == 'googlemail.com') {
      return const KnownProviderPreset(
        providerInfo: EmailProviderInfo(
          providerId: 'google',
          displayName: 'Google / Gmail',
          supportsAppPasswords: true,
          supportsOAuth2: true,
          requiresOAuth2OrAppPassword: true,
          policyNote:
              'Gmail requires OAuth 2.0 or an App Password (with 2-Step Verification). Standard passwords are not accepted.',
        ),
        supportedAuthMethods: [
          EmailAuthMethod.appPassword,
          EmailAuthMethod.oauth2,
        ],
        defaultImapHost: 'imap.gmail.com',
        defaultImapPort: 993,
        defaultSmtpHost: 'smtp.gmail.com',
        defaultSmtpPort: 465,
      );
    }

    if (domain == 'outlook.com' ||
        domain == 'hotmail.com' ||
        domain == 'live.com' ||
        domain == 'office365.com') {
      return const KnownProviderPreset(
        providerInfo: EmailProviderInfo(
          providerId: 'microsoft',
          displayName: 'Outlook / Microsoft',
          supportsAppPasswords: false,
          supportsOAuth2: true,
          requiresOAuth2OrAppPassword: true,
          policyNote:
              'Microsoft / Outlook accounts require OAuth 2.0 modern authentication.',
        ),
        supportedAuthMethods: [EmailAuthMethod.oauth2],
        defaultImapHost: 'outlook.office365.com',
        defaultImapPort: 993,
        defaultSmtpHost: 'smtp.office365.com',
        defaultSmtpPort: 587,
        defaultSmtpTls: TlsSecurityMode.startTls,
      );
    }

    if (domain == 'yahoo.com' || domain == 'ymail.com') {
      return const KnownProviderPreset(
        providerInfo: EmailProviderInfo(
          providerId: 'yahoo',
          displayName: 'Yahoo Mail',
          supportsAppPasswords: true,
          supportsOAuth2: true,
          requiresOAuth2OrAppPassword: true,
          policyNote:
              'Yahoo Mail requires an App Password or OAuth 2.0 for IMAP/SMTP access.',
        ),
        supportedAuthMethods: [
          EmailAuthMethod.appPassword,
          EmailAuthMethod.oauth2,
        ],
        defaultImapHost: 'imap.mail.yahoo.com',
        defaultImapPort: 993,
        defaultSmtpHost: 'smtp.mail.yahoo.com',
        defaultSmtpPort: 465,
      );
    }

    if (domain == 'zoho.com' || domain == 'zohomail.com') {
      return const KnownProviderPreset(
        providerInfo: EmailProviderInfo(
          providerId: 'zoho',
          displayName: 'Zoho Mail',
          supportsAppPasswords: true,
          supportsOAuth2: true,
          policyNote:
              'Zoho Mail supports IMAP/SMTP with an App Password (when 2FA is enabled) or standard password.',
        ),
        supportedAuthMethods: [
          EmailAuthMethod.appPassword,
          EmailAuthMethod.password,
          EmailAuthMethod.oauth2,
        ],
        defaultImapHost: 'imap.zoho.com',
        defaultImapPort: 993,
        defaultSmtpHost: 'smtp.zoho.com',
        defaultSmtpPort: 465,
      );
    }

    return const KnownProviderPreset(
      providerInfo: EmailProviderInfo.custom,
      supportedAuthMethods: [
        EmailAuthMethod.password,
        EmailAuthMethod.appPassword,
        EmailAuthMethod.oauth2,
      ],
    );
  }
}

/// Immutable state for the Add Account setup flow (zero `setState()`).
@immutable
class AddAccountFlowState {
  const AddAccountFlowState({
    this.emailAddress = '',
    this.displayName = '',
    this.username = '',
    this.secret = '',
    this.obscureSecret = true,
    this.authMethod = EmailAuthMethod.password,
    this.providerInfo = EmailProviderInfo.custom,
    this.supportedAuthMethods = const [
      EmailAuthMethod.password,
      EmailAuthMethod.appPassword,
      EmailAuthMethod.oauth2,
    ],
    this.imapHost = '',
    this.imapPort = '993',
    this.imapTls = TlsSecurityMode.sslTls,
    this.imapAllowUntrustedCert = false,
    this.smtpHost = '',
    this.smtpPort = '465',
    this.smtpTls = TlsSecurityMode.sslTls,
    this.smtpAllowUntrustedCert = false,
    this.isDiscovering = false,
    this.discoveryNote,
    this.isVerifyingAndSaving = false,
    this.errorMessage,
  });

  final String emailAddress;
  final String displayName;
  final String username;
  final String secret;
  final bool obscureSecret;
  final EmailAuthMethod authMethod;
  final EmailProviderInfo providerInfo;
  final List<EmailAuthMethod> supportedAuthMethods;
  final String imapHost;
  final String imapPort;
  final TlsSecurityMode imapTls;
  final bool imapAllowUntrustedCert;
  final String smtpHost;
  final String smtpPort;
  final TlsSecurityMode smtpTls;
  final bool smtpAllowUntrustedCert;
  final bool isDiscovering;
  final String? discoveryNote;
  final bool isVerifyingAndSaving;
  final String? errorMessage;

  AddAccountFlowState copyWith({
    String? emailAddress,
    String? displayName,
    String? username,
    String? secret,
    bool? obscureSecret,
    EmailAuthMethod? authMethod,
    EmailProviderInfo? providerInfo,
    List<EmailAuthMethod>? supportedAuthMethods,
    String? imapHost,
    String? imapPort,
    TlsSecurityMode? imapTls,
    bool? imapAllowUntrustedCert,
    String? smtpHost,
    String? smtpPort,
    TlsSecurityMode? smtpTls,
    bool? smtpAllowUntrustedCert,
    bool? isDiscovering,
    String? discoveryNote,
    bool clearDiscoveryNote = false,
    bool? isVerifyingAndSaving,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AddAccountFlowState(
      emailAddress: emailAddress ?? this.emailAddress,
      displayName: displayName ?? this.displayName,
      username: username ?? this.username,
      secret: secret ?? this.secret,
      obscureSecret: obscureSecret ?? this.obscureSecret,
      authMethod: authMethod ?? this.authMethod,
      providerInfo: providerInfo ?? this.providerInfo,
      supportedAuthMethods: supportedAuthMethods ?? this.supportedAuthMethods,
      imapHost: imapHost ?? this.imapHost,
      imapPort: imapPort ?? this.imapPort,
      imapTls: imapTls ?? this.imapTls,
      imapAllowUntrustedCert:
          imapAllowUntrustedCert ?? this.imapAllowUntrustedCert,
      smtpHost: smtpHost ?? this.smtpHost,
      smtpPort: smtpPort ?? this.smtpPort,
      smtpTls: smtpTls ?? this.smtpTls,
      smtpAllowUntrustedCert:
          smtpAllowUntrustedCert ?? this.smtpAllowUntrustedCert,
      isDiscovering: isDiscovering ?? this.isDiscovering,
      discoveryNote: clearDiscoveryNote
          ? null
          : (discoveryNote ?? this.discoveryNote),
      isVerifyingAndSaving: isVerifyingAndSaving ?? this.isVerifyingAndSaving,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class AddAccountFlowNotifier extends Notifier<AddAccountFlowState> {
  @override
  AddAccountFlowState build() => const AddAccountFlowState();

  void updateEmail(String value) {
    final trimmed = value.trim();
    final preset = KnownProviderPreset.detectFromEmail(trimmed);
    final nextAuth = preset.supportedAuthMethods.contains(state.authMethod)
        ? state.authMethod
        : preset.supportedAuthMethods.first;

    state = state.copyWith(
      emailAddress: value,
      username:
          state.username.isEmpty || state.username == state.emailAddress.trim()
          ? trimmed
          : state.username,
      providerInfo: preset.providerInfo,
      supportedAuthMethods: preset.supportedAuthMethods,
      authMethod: nextAuth,
      imapHost: state.imapHost.isEmpty
          ? preset.defaultImapHost
          : state.imapHost,
      imapPort: state.imapHost.isEmpty
          ? preset.defaultImapPort.toString()
          : state.imapPort,
      imapTls: state.imapHost.isEmpty ? preset.defaultImapTls : state.imapTls,
      smtpHost: state.smtpHost.isEmpty
          ? preset.defaultSmtpHost
          : state.smtpHost,
      smtpPort: state.smtpHost.isEmpty
          ? preset.defaultSmtpPort.toString()
          : state.smtpPort,
      smtpTls: state.smtpHost.isEmpty ? preset.defaultSmtpTls : state.smtpTls,
      clearError: true,
    );
  }

  void updateDisplayName(String value) =>
      state = state.copyWith(displayName: value, clearError: true);

  void updateUsername(String value) =>
      state = state.copyWith(username: value, clearError: true);

  void updateSecret(String value) =>
      state = state.copyWith(secret: value, clearError: true);

  void toggleSecretVisibility() =>
      state = state.copyWith(obscureSecret: !state.obscureSecret);

  void selectAuthMethod(EmailAuthMethod method) =>
      state = state.copyWith(authMethod: method, clearError: true);

  void updateImapHost(String value) =>
      state = state.copyWith(imapHost: value, clearError: true);

  void updateImapPort(String value) =>
      state = state.copyWith(imapPort: value, clearError: true);

  void updateImapTls(TlsSecurityMode mode) =>
      state = state.copyWith(imapTls: mode, clearError: true);

  void setImapAllowUntrustedCert(bool value) =>
      state = state.copyWith(imapAllowUntrustedCert: value, clearError: true);

  void updateSmtpHost(String value) =>
      state = state.copyWith(smtpHost: value, clearError: true);

  void updateSmtpPort(String value) =>
      state = state.copyWith(smtpPort: value, clearError: true);

  void updateSmtpTls(TlsSecurityMode mode) =>
      state = state.copyWith(smtpTls: mode, clearError: true);

  void setSmtpAllowUntrustedCert(bool value) =>
      state = state.copyWith(smtpAllowUntrustedCert: value, clearError: true);

  /// Runs provider settings discovery and applies detected IMAP/SMTP defaults.
  Future<void> discoverSettings() async {
    final email = state.emailAddress.trim();
    if (email.isEmpty) {
      state = state.copyWith(errorMessage: 'Enter your email address first.');
      return;
    }

    state = state.copyWith(
      isDiscovering: true,
      clearError: true,
      clearDiscoveryNote: true,
    );

    try {
      final engine = ref.read(emailEngineFactoryProvider)();
      final discovered = await engine.discoverSettings(email);
      if (discovered != null) {
        final nextAuth =
            discovered.supportedAuthMethods.contains(state.authMethod)
            ? state.authMethod
            : discovered.supportedAuthMethods.first;
        state = state.copyWith(
          isDiscovering: false,
          providerInfo: discovered.providerInfo,
          supportedAuthMethods: discovered.supportedAuthMethods,
          authMethod: nextAuth,
          imapHost: discovered.incomingServer.hostname,
          imapPort: discovered.incomingServer.port.toString(),
          imapTls: discovered.incomingServer.securityMode,
          smtpHost: discovered.outgoingServer.hostname,
          smtpPort: discovered.outgoingServer.port.toString(),
          smtpTls: discovered.outgoingServer.securityMode,
          discoveryNote:
              'Settings discovered for ${discovered.providerInfo.displayName}. Verify and test connection.',
        );
        return;
      }

      final preset = KnownProviderPreset.detectFromEmail(email);
      state = state.copyWith(
        isDiscovering: false,
        providerInfo: preset.providerInfo,
        supportedAuthMethods: preset.supportedAuthMethods,
        imapHost: preset.defaultImapHost.isNotEmpty
            ? preset.defaultImapHost
            : state.imapHost,
        imapPort: preset.defaultImapHost.isNotEmpty
            ? preset.defaultImapPort.toString()
            : state.imapPort,
        imapTls: preset.defaultImapHost.isNotEmpty
            ? preset.defaultImapTls
            : state.imapTls,
        smtpHost: preset.defaultSmtpHost.isNotEmpty
            ? preset.defaultSmtpHost
            : state.smtpHost,
        smtpPort: preset.defaultSmtpHost.isNotEmpty
            ? preset.defaultSmtpPort.toString()
            : state.smtpPort,
        smtpTls: preset.defaultSmtpHost.isNotEmpty
            ? preset.defaultSmtpTls
            : state.smtpTls,
        discoveryNote: preset.defaultImapHost.isNotEmpty
            ? 'Applied ${preset.providerInfo.displayName} defaults. Review and test connection.'
            : 'Automatic discovery did not find settings. Enter IMAP and SMTP details manually.',
      );
    } on EmailFailure catch (e) {
      state = state.copyWith(isDiscovering: false, errorMessage: e.message);
    } catch (_) {
      state = state.copyWith(
        isDiscovering: false,
        errorMessage: 'Discovery failed. Enter IMAP and SMTP details manually.',
      );
    }
  }

  /// Validates configuration, tests IMAP + SMTP connectivity, and saves account.
  Future<EmailAccount?> testAndSaveAccount() async {
    final imapPort = int.tryParse(state.imapPort.trim());
    final smtpPort = int.tryParse(state.smtpPort.trim());
    if (imapPort == null || smtpPort == null) {
      state = state.copyWith(
        errorMessage: 'Enter valid numeric IMAP and SMTP ports.',
      );
      return null;
    }

    if (state.secret.trim().isEmpty) {
      state = state.copyWith(
        errorMessage: state.authMethod == EmailAuthMethod.oauth2
            ? 'Enter an OAuth2 access token or complete provider OAuth sign-in.'
            : 'Password / App Password is required.',
      );
      return null;
    }

    state = state.copyWith(isVerifyingAndSaving: true, clearError: true);

    final email = state.emailAddress.trim();
    final accountId = 'acc_${DateTime.now().microsecondsSinceEpoch}';
    final credentialKey = 'cred_$accountId';

    final account = EmailAccount(
      id: accountId,
      emailAddress: email,
      displayName: state.displayName.trim().isEmpty
          ? email
          : state.displayName.trim(),
      username: state.username.trim().isEmpty ? email : state.username.trim(),
      incomingServer: ServerEndpointConfig(
        hostname: state.imapHost.trim(),
        port: imapPort,
        securityMode: state.imapTls,
        isOutgoing: false,
        incomingProtocol: IncomingProtocol.imap,
        allowUntrustedCertificate: state.imapAllowUntrustedCert,
      ),
      outgoingServer: ServerEndpointConfig(
        hostname: state.smtpHost.trim(),
        port: smtpPort,
        securityMode: state.smtpTls,
        isOutgoing: true,
        allowUntrustedCertificate: state.smtpAllowUntrustedCert,
      ),
      authReference: EmailAuthReference(
        credentialKey: credentialKey,
        method: state.authMethod,
        oauthProviderId: state.authMethod == EmailAuthMethod.oauth2
            ? state.providerInfo.providerId
            : null,
      ),
      providerInfo: state.providerInfo,
    );

    final AccountCredentials credentials = switch (state.authMethod) {
      EmailAuthMethod.password => PasswordCredentials(
        password: state.secret,
        isAppPassword: false,
      ),
      EmailAuthMethod.appPassword => PasswordCredentials(
        password: state.secret,
        isAppPassword: true,
      ),
      EmailAuthMethod.oauth2 => OAuth2Credentials(
        accessToken: state.secret.trim(),
      ),
    };

    try {
      final saved = await ref
          .read(accountsProvider.notifier)
          .verifyAndSaveAccount(account: account, credentials: credentials);
      state = state.copyWith(isVerifyingAndSaving: false);
      return saved;
    } on EmailFailure catch (e) {
      state = state.copyWith(
        isVerifyingAndSaving: false,
        errorMessage: e.message,
      );
      return null;
    } catch (_) {
      state = state.copyWith(
        isVerifyingAndSaving: false,
        errorMessage: 'Connection verification failed. Check server settings.',
      );
      return null;
    }
  }
}

final addAccountFlowProvider =
    NotifierProvider.autoDispose<AddAccountFlowNotifier, AddAccountFlowState>(
      AddAccountFlowNotifier.new,
    );
