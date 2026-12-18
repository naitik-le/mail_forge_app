import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/accounts/presentation/providers/email_core_providers.dart';
import 'package:mail_forge/services/security/account_credentials.dart';

/// Manages the list of configured email accounts via Riverpod.
class AccountsNotifier extends AsyncNotifier<List<EmailAccount>> {
  @override
  Future<List<EmailAccount>> build() async {
    return ref.read(accountRepositoryProvider).getAccounts();
  }

  Future<void> reload() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() => ref.read(accountRepositoryProvider).getAccounts());
  }

  /// Verifies both IMAP and SMTP connections before saving the account.
  Future<EmailAccount> verifyAndSaveAccount({required EmailAccount account, required AccountCredentials credentials}) async {
    final engine = ref.read(emailEngineFactoryProvider)();
    await engine.verifyConnection(account: account, credentials: credentials);

    final connectedAccount = account.copyWith(status: AccountConnectionStatus.connected, lastSyncedAt: DateTime.now().toUtc(), clearLastError: true);

    final saved = await ref.read(accountRepositoryProvider).saveAccount(account: connectedAccount, credentials: credentials);

    final updatedList = await ref.read(accountRepositoryProvider).getAccounts();
    state = AsyncValue.data(updatedList);
    return saved;
  }

  Future<void> updateAccount(EmailAccount account) async {
    await ref.read(accountRepositoryProvider).updateAccount(account);
    final updatedList = await ref.read(accountRepositoryProvider).getAccounts();
    state = AsyncValue.data(updatedList);
  }

  Future<void> setDefaultAccount(String accountId) async {
    await ref.read(accountRepositoryProvider).setDefaultAccount(accountId);
    final updatedList = await ref.read(accountRepositoryProvider).getAccounts();
    state = AsyncValue.data(updatedList);
  }

  Future<EmailAccount> reconnectAccount(String accountId) async {
    try {
      final updated = await ref.read(accountRepositoryProvider).reconnectAccount(accountId);
      final updatedList = await ref.read(accountRepositoryProvider).getAccounts();
      state = AsyncValue.data(updatedList);
      return updated;
    } catch (e) {
      final updatedList = await ref.read(accountRepositoryProvider).getAccounts();
      state = AsyncValue.data(updatedList);
      rethrow;
    }
  }

  Future<void> removeAccount(String accountId) async {
    await ref.read(inboxRepositoryProvider).clearAccountCache(accountId);
    await ref.read(accountRepositoryProvider).removeAccount(accountId);
    final updatedList = await ref.read(accountRepositoryProvider).getAccounts();
    state = AsyncValue.data(updatedList);
  }
}

final accountsProvider = AsyncNotifierProvider<AccountsNotifier, List<EmailAccount>>(AccountsNotifier.new);
