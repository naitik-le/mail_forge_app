import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';

/// Local persistence contract for non-secret [EmailAccount] metadata.
abstract interface class AccountLocalDataSource {
  Future<List<EmailAccount>> readAll();

  Future<EmailAccount?> readById(String id);

  Future<void> upsert(EmailAccount account);

  Future<void> delete(String id);
}

/// In-memory [AccountLocalDataSource] used for Phase 2 core wiring and tests.
///
/// Can be replaced by SQLite/Drift in a subsequent persistence phase without
/// changing repository or domain contracts.
class InMemoryAccountLocalDataSource implements AccountLocalDataSource {
  final Map<String, EmailAccount> _accounts = <String, EmailAccount>{};

  @override
  Future<List<EmailAccount>> readAll() async {
    return _accounts.values.toList(growable: false);
  }

  @override
  Future<EmailAccount?> readById(String id) async {
    return _accounts[id];
  }

  @override
  Future<void> upsert(EmailAccount account) async {
    _accounts[account.id] = account;
  }

  @override
  Future<void> delete(String id) async {
    _accounts.remove(id);
  }
}
