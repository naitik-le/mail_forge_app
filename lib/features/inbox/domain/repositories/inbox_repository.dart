import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/inbox/domain/entities/account_sync_state.dart';
import 'package:mail_forge/features/inbox/domain/entities/cached_email_message.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_bulk_action.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_search_query.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_search_result.dart';
import 'package:mail_forge/features/sync/domain/entities/account_sync_settings.dart';
import 'package:mail_forge/features/sync/domain/entities/cached_email_body.dart';
import 'package:mail_forge/services/email/models/email_mailbox.dart';

/// Aggregated result of synchronizing one or more accounts.
class InboxSyncResult {
  const InboxSyncResult({
    required this.messages,
    required this.syncStates,
    this.mailboxes = const <EmailMailbox>[],
  });

  final List<CachedEmailMessage> messages;
  final Map<String, AccountSyncState> syncStates;
  final List<EmailMailbox> mailboxes;
}

/// Domain contract for account-isolated inbox caching and synchronization.
abstract interface class InboxRepository {
  Future<List<CachedEmailMessage>> getCachedMessages({
    String? accountId,
    required List<EmailAccount> accounts,
    String mailboxPath = 'INBOX',
  });

  Future<List<EmailMailbox>> getCachedMailboxes(String accountId);

  Future<InboxSyncResult> syncAccount({
    required EmailAccount account,
    String mailboxPath = 'INBOX',
    int page = 1,
    int pageSize = 25,
  });

  Future<InboxSyncResult> syncUnifiedInbox({
    required List<EmailAccount> accounts,
    String mailboxPath = 'INBOX',
    int page = 1,
    int pageSize = 25,
  });

  Future<CachedEmailMessage> updateMessageFlags({
    required EmailAccount account,
    required CachedEmailMessage message,
    bool? isRead,
    bool? isStarred,
  });

  Future<List<EmailMailbox>> refreshMailboxes(EmailAccount account);

  EmailMailbox? resolveMailboxByRole(
    List<EmailMailbox> mailboxes,
    MailboxRole role,
  );

  Future<EmailSearchResult> searchMessages({
    required EmailSearchQuery query,
    required List<EmailAccount> accounts,
  });

  Future<EmailFolderOperationResult> executeBulkAction({
    required List<EmailAccount> accounts,
    required List<CachedEmailMessage> messages,
    required EmailBulkAction action,
  });

  Future<void> clearAccountCache(String accountId);

  Future<CachedEmailBody?> readCachedBody({
    required String accountId,
    required String mailboxPath,
    required String messageKey,
  });

  Future<void> clearOfflineBodies({String? accountId});

  Future<int> getCachedBodyCount({String? accountId});

  Future<AccountSyncSettings> getSyncSettings(String accountId);

  Future<void> saveSyncSettings(AccountSyncSettings settings);
}
