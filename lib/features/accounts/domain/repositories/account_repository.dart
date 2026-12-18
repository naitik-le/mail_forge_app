import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/services/security/account_credentials.dart';

/// Domain contract for managing configured email accounts and their lifecycle.
abstract interface class AccountRepository {
  Future<List<EmailAccount>> getAccounts();

  Future<EmailAccount?> getAccountById(String id);

  Future<EmailAccount?> getDefaultAccount();

  Future<EmailAccount> saveAccount({
    required EmailAccount account,
    required AccountCredentials credentials,
  });

  Future<EmailAccount> updateAccount(EmailAccount account);

  Future<void> setDefaultAccount(String accountId);

  Future<EmailAccount> reconnectAccount(String accountId);

  Future<void> removeAccount(String accountId);
}
