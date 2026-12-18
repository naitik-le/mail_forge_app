import 'package:mail_forge/services/security/account_credentials.dart';

/// Abstraction for secure storage of account passwords and OAuth2 tokens.
abstract interface class CredentialVault {
  Future<void> storeCredentials({
    required String credentialKey,
    required AccountCredentials credentials,
  });

  Future<AccountCredentials?> readCredentials(String credentialKey);

  Future<void> deleteCredentials(String credentialKey);

  Future<bool> hasCredentials(String credentialKey);
}
