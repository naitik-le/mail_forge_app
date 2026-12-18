import 'package:mail_forge/core/errors/email_failure.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/services/security/account_credentials.dart';
import 'package:mail_forge/services/security/credential_vault.dart';

/// Contract for refreshing expired OAuth 2.0 access tokens for a given provider.
abstract interface class OAuthTokenRefresher {
  Future<OAuth2Credentials> refreshToken({
    required String providerId,
    required OAuth2Credentials currentCredentials,
  });
}

/// Coordinates credential retrieval and OAuth 2.0 token refresh without
/// exposing secrets to UI or logging layers.
class AuthSessionCoordinator {
  AuthSessionCoordinator({
    required CredentialVault credentialVault,
    OAuthTokenRefresher? oauthTokenRefresher,
  }) : _credentialVault = credentialVault,
       _oauthTokenRefresher = oauthTokenRefresher;

  final CredentialVault _credentialVault;
  final OAuthTokenRefresher? _oauthTokenRefresher;

  /// Resolves active credentials for [account], refreshing OAuth2 tokens if
  /// they are expired or close to expiry.
  Future<AccountCredentials> resolveValidCredentials(
    EmailAccount account, {
    DateTime? now,
  }) async {
    final stored = await _credentialVault.readCredentials(
      account.authReference.credentialKey,
    );

    if (stored == null) {
      throw const AuthenticationFailure(
        message: 'No credentials found for this account. Please sign in again.',
      );
    }

    if (stored is! OAuth2Credentials) {
      if (stored is PasswordCredentials && stored.password.isEmpty) {
        throw const AuthenticationFailure(
          message: 'Stored password is empty. Please update your credentials.',
        );
      }
      return stored;
    }

    if (!stored.needsRefresh(now: now)) {
      return stored;
    }

    final refreshToken = stored.refreshToken;
    final refresher = _oauthTokenRefresher;
    if (refreshToken == null || refreshToken.isEmpty || refresher == null) {
      throw const AuthenticationFailure(
        message:
            'Your session has expired. Please re-authenticate with OAuth2.',
        requiresOAuth2: true,
      );
    }

    final providerId =
        account.authReference.oauthProviderId ??
        account.providerInfo.providerId;
    final refreshed = await refresher.refreshToken(
      providerId: providerId,
      currentCredentials: stored,
    );

    await _credentialVault.storeCredentials(
      credentialKey: account.authReference.credentialKey,
      credentials: refreshed,
    );

    return refreshed;
  }
}
