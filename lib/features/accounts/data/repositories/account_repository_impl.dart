import 'package:mail_forge/core/errors/email_failure.dart';
import 'package:mail_forge/core/validation/connection_validator.dart';
import 'package:mail_forge/features/accounts/data/datasources/account_local_datasource.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/accounts/domain/repositories/account_repository.dart';
import 'package:mail_forge/services/email/email_engine.dart';
import 'package:mail_forge/services/security/account_credentials.dart';
import 'package:mail_forge/services/security/credential_vault.dart';
import 'package:mail_forge/services/security/oauth_token_manager.dart';

/// Coordinates non-secret account metadata, [CredentialVault], and [EmailProtocolEngine].
class AccountRepositoryImpl implements AccountRepository {
  AccountRepositoryImpl({
    required AccountLocalDataSource localDataSource,
    required CredentialVault credentialVault,
    required AuthSessionCoordinator authSessionCoordinator,
    required EmailProtocolEngine emailEngine,
  }) : _localDataSource = localDataSource,
       _credentialVault = credentialVault,
       _authSessionCoordinator = authSessionCoordinator,
       _emailEngine = emailEngine;

  final AccountLocalDataSource _localDataSource;
  final CredentialVault _credentialVault;
  final AuthSessionCoordinator _authSessionCoordinator;
  final EmailProtocolEngine _emailEngine;

  @override
  Future<List<EmailAccount>> getAccounts() {
    return _localDataSource.readAll();
  }

  @override
  Future<EmailAccount?> getAccountById(String id) {
    return _localDataSource.readById(id);
  }

  @override
  Future<EmailAccount?> getDefaultAccount() async {
    final accounts = await _localDataSource.readAll();
    if (accounts.isEmpty) {
      return null;
    }
    for (final account in accounts) {
      if (account.isDefault) {
        return account;
      }
    }
    return accounts.first;
  }

  @override
  Future<EmailAccount> saveAccount({
    required EmailAccount account,
    required AccountCredentials credentials,
  }) async {
    ConnectionValidator.validateAccount(account);

    final existing = await _localDataSource.readAll();
    final shouldBeDefault = account.isDefault || existing.isEmpty;
    if (shouldBeDefault) {
      for (final other in existing) {
        if (other.id != account.id && other.isDefault) {
          await _localDataSource.upsert(other.copyWith(isDefault: false));
        }
      }
    }

    await _credentialVault.storeCredentials(
      credentialKey: account.authReference.credentialKey,
      credentials: credentials,
    );

    final normalized = account.copyWith(isDefault: shouldBeDefault);
    await _localDataSource.upsert(normalized);
    return normalized;
  }

  @override
  Future<EmailAccount> updateAccount(EmailAccount account) async {
    ConnectionValidator.validateAccount(account);
    final existing = await _localDataSource.readById(account.id);
    if (existing == null) {
      throw const ValidationFailure(message: 'Account not found.');
    }

    if (account.isDefault) {
      final all = await _localDataSource.readAll();
      for (final other in all) {
        if (other.id != account.id && other.isDefault) {
          await _localDataSource.upsert(other.copyWith(isDefault: false));
        }
      }
    }

    await _localDataSource.upsert(account);
    return account;
  }

  @override
  Future<void> setDefaultAccount(String accountId) async {
    final target = await _localDataSource.readById(accountId);
    if (target == null) {
      throw const ValidationFailure(message: 'Account not found.');
    }

    final all = await _localDataSource.readAll();
    for (final account in all) {
      final isTarget = account.id == accountId;
      if (account.isDefault != isTarget) {
        await _localDataSource.upsert(account.copyWith(isDefault: isTarget));
      }
    }
  }

  @override
  Future<EmailAccount> reconnectAccount(String accountId) async {
    final account = await _localDataSource.readById(accountId);
    if (account == null) {
      throw const ValidationFailure(message: 'Account not found.');
    }

    try {
      final credentials = await _authSessionCoordinator.resolveValidCredentials(
        account,
      );
      await _emailEngine.connect(account: account, credentials: credentials);
      final updated = account.copyWith(
        status: AccountConnectionStatus.connected,
        lastSyncedAt: DateTime.now().toUtc(),
        clearLastError: true,
      );
      await _localDataSource.upsert(updated);
      return updated;
    } on AuthenticationFailure catch (e) {
      final updated = account.copyWith(
        status: AccountConnectionStatus.authRequired,
        lastErrorMessage: e.message,
      );
      await _localDataSource.upsert(updated);
      rethrow;
    } on EmailFailure catch (e) {
      final updated = account.copyWith(
        status: AccountConnectionStatus.error,
        lastErrorMessage: e.message,
      );
      await _localDataSource.upsert(updated);
      rethrow;
    }
  }

  @override
  Future<void> removeAccount(String accountId) async {
    final account = await _localDataSource.readById(accountId);
    if (account == null) {
      return;
    }

    await _credentialVault.deleteCredentials(
      account.authReference.credentialKey,
    );
    await _localDataSource.delete(accountId);

    if (account.isDefault) {
      final remaining = await _localDataSource.readAll();
      if (remaining.isNotEmpty) {
        await _localDataSource.upsert(
          remaining.first.copyWith(isDefault: true),
        );
      }
    }
  }
}
