import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'package:mail_forge/core/errors/email_failure.dart';
import 'package:mail_forge/services/security/account_credentials.dart';
import 'package:mail_forge/services/security/credential_vault.dart';

/// [CredentialVault] implementation backed by [FlutterSecureStorage]
/// (iOS Keychain / Android Keystore-encrypted storage).
class SecureCredentialVault implements CredentialVault {
  SecureCredentialVault({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const String _keyPrefix = 'mailforge.credentials.v1.';
  final FlutterSecureStorage _storage;

  String _namespacedKey(String credentialKey) {
    final trimmed = credentialKey.trim();
    if (trimmed.isEmpty) {
      throw const ValidationFailure(message: 'Credential key cannot be empty.');
    }
    return '$_keyPrefix$trimmed';
  }

  @override
  Future<void> storeCredentials({
    required String credentialKey,
    required AccountCredentials credentials,
  }) async {
    try {
      final payload = jsonEncode(credentials.toJson());
      await _storage.write(key: _namespacedKey(credentialKey), value: payload);
    } on EmailFailure {
      rethrow;
    } catch (_) {
      throw const StorageFailure(
        message: 'Unable to store account credentials securely.',
      );
    }
  }

  @override
  Future<AccountCredentials?> readCredentials(String credentialKey) async {
    try {
      final raw = await _storage.read(key: _namespacedKey(credentialKey));
      if (raw == null || raw.isEmpty) {
        return null;
      }
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return AccountCredentials.fromJson(decoded);
    } on EmailFailure {
      rethrow;
    } catch (_) {
      throw const StorageFailure(
        message: 'Unable to read stored account credentials.',
      );
    }
  }

  @override
  Future<void> deleteCredentials(String credentialKey) async {
    try {
      await _storage.delete(key: _namespacedKey(credentialKey));
    } on EmailFailure {
      rethrow;
    } catch (_) {
      throw const StorageFailure(
        message: 'Unable to delete stored account credentials.',
      );
    }
  }

  @override
  Future<bool> hasCredentials(String credentialKey) async {
    try {
      return await _storage.containsKey(key: _namespacedKey(credentialKey));
    } on EmailFailure {
      rethrow;
    } catch (_) {
      throw const StorageFailure(
        message: 'Unable to verify stored account credentials.',
      );
    }
  }
}
