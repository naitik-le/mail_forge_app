import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:mail_forge/core/network/network_checker.dart';
import 'package:mail_forge/core/storage/mailforge_database.dart';
import 'package:mail_forge/features/accounts/data/datasources/account_local_datasource.dart';
import 'package:mail_forge/features/accounts/data/datasources/sqlite_account_local_datasource.dart';
import 'package:mail_forge/features/accounts/data/repositories/account_repository_impl.dart';
import 'package:mail_forge/features/accounts/domain/repositories/account_repository.dart';
import 'package:mail_forge/features/inbox/data/datasources/mail_cache_datasource.dart';
import 'package:mail_forge/features/inbox/data/datasources/sqlite_mail_cache_datasource.dart';
import 'package:mail_forge/features/inbox/data/repositories/inbox_repository_impl.dart';
import 'package:mail_forge/features/inbox/domain/repositories/inbox_repository.dart';
import 'package:mail_forge/services/email/email_engine.dart';
import 'package:mail_forge/services/email/enough_mail_engine.dart';
import 'package:mail_forge/services/security/credential_vault.dart';
import 'package:mail_forge/services/security/oauth_token_manager.dart';
import 'package:mail_forge/services/security/secure_credential_vault.dart';

final mailForgeDatabaseProvider = Provider<MailForgeDatabase>(
  (ref) => MailForgeDatabase(),
);

final credentialVaultProvider = Provider<CredentialVault>(
  (ref) => SecureCredentialVault(),
);

final authSessionCoordinatorProvider = Provider<AuthSessionCoordinator>(
  (ref) => AuthSessionCoordinator(
    credentialVault: ref.watch(credentialVaultProvider),
  ),
);

final networkCheckerProvider = Provider<NetworkChecker>((ref) {
  final checker = NetworkChecker();
  ref.onDispose(checker.dispose);
  return checker;
});

final emailEngineFactoryProvider = Provider<EmailEngineFactory>(
  (ref) =>
      () => EnoughMailEngine(networkChecker: ref.watch(networkCheckerProvider)),
);

final emailProtocolEngineProvider = Provider<EmailProtocolEngine>(
  (ref) => ref.watch(emailEngineFactoryProvider)(),
);

final accountLocalDataSourceProvider = Provider<AccountLocalDataSource>(
  (ref) => SqliteAccountLocalDataSource(
    database: ref.watch(mailForgeDatabaseProvider),
  ),
);

final mailCacheDataSourceProvider = Provider<MailCacheDataSource>(
  (ref) => SqliteMailCacheDataSource(
    database: ref.watch(mailForgeDatabaseProvider),
    accountLocalDataSource: ref.watch(accountLocalDataSourceProvider),
  ),
);

final accountRepositoryProvider = Provider<AccountRepository>(
  (ref) => AccountRepositoryImpl(
    localDataSource: ref.watch(accountLocalDataSourceProvider),
    credentialVault: ref.watch(credentialVaultProvider),
    authSessionCoordinator: ref.watch(authSessionCoordinatorProvider),
    emailEngine: ref.watch(emailProtocolEngineProvider),
  ),
);

final inboxRepositoryProvider = Provider<InboxRepository>(
  (ref) => InboxRepositoryImpl(
    cacheDataSource: ref.watch(mailCacheDataSourceProvider),
    authSessionCoordinator: ref.watch(authSessionCoordinatorProvider),
    engineFactory: ref.watch(emailEngineFactoryProvider),
  ),
);
