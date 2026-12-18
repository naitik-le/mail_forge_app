import 'package:mail_forge/features/inbox/domain/entities/account_sync_state.dart';
import 'package:mail_forge/features/inbox/domain/entities/cached_email_message.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_search_filter.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_search_query.dart';
import 'package:mail_forge/features/sync/domain/entities/account_sync_settings.dart';
import 'package:mail_forge/features/sync/domain/entities/cached_email_body.dart';
import 'package:mail_forge/services/email/models/email_mailbox.dart';

/// Cache contract for account-isolated mailboxes, message previews, and sync state.
abstract interface class MailCacheDataSource {
  Future<void> saveMailboxes({
    required String accountId,
    required List<EmailMailbox> mailboxes,
  });

  Future<List<EmailMailbox>> readMailboxes(String accountId);

  Future<void> upsertMessages({
    required String accountId,
    required String mailboxPath,
    required List<CachedEmailMessage> messages,
  });

  Future<List<CachedEmailMessage>> readMessages({
    required String accountId,
    required String mailboxPath,
  });

  Future<List<CachedEmailMessage>> readUnifiedMessages({
    required List<String> accountIds,
    required String mailboxPath,
  });

  Future<void> updateMessageFlags({
    required String accountId,
    required String mailboxPath,
    required String messageKey,
    bool? isRead,
    bool? isStarred,
  });

  Future<void> updateMultipleMessageFlags({
    required String accountId,
    required String mailboxPath,
    required List<String> messageKeys,
    bool? isRead,
    bool? isStarred,
  });

  Future<void> moveMessages({
    required String accountId,
    required String sourceMailboxPath,
    required String targetMailboxPath,
    required List<String> messageKeys,
  });

  Future<void> deleteMessages({
    required String accountId,
    required String mailboxPath,
    required List<String> messageKeys,
  });

  Future<List<CachedEmailMessage>> searchMessages({
    required List<String> accountIds,
    required EmailSearchQuery query,
  });

  Future<void> saveSyncState(AccountSyncState syncState);

  Future<AccountSyncState?> readSyncState({
    required String accountId,
    required String mailboxPath,
  });

  Future<void> clearAccountCache(String accountId);

  Future<void> saveMessageBodies(List<CachedEmailBody> bodies);

  Future<CachedEmailBody?> readMessageBody({
    required String accountId,
    required String mailboxPath,
    required String messageKey,
  });

  Future<void> clearMessageBodies({String? accountId});

  Future<int> getCachedBodyCount({String? accountId});

  Future<void> saveSyncSettings(AccountSyncSettings settings);

  Future<AccountSyncSettings> readSyncSettings(String accountId);
}

/// In-memory [MailCacheDataSource] for isolated unit tests.
class InMemoryMailCacheDataSource implements MailCacheDataSource {
  final Map<String, List<EmailMailbox>> _mailboxes = {};
  final Map<String, Map<String, CachedEmailMessage>> _messagesByScope = {};
  final Map<String, AccountSyncState> _syncStates = {};
  final Map<String, CachedEmailBody> _bodies = {};
  final Map<String, AccountSyncSettings> _syncSettings = {};

  String _scopeKey(String accountId, String mailboxPath) =>
      '$accountId::$mailboxPath';

  @override
  Future<void> saveMailboxes({
    required String accountId,
    required List<EmailMailbox> mailboxes,
  }) async {
    _mailboxes[accountId] = List<EmailMailbox>.unmodifiable(mailboxes);
  }

  @override
  Future<List<EmailMailbox>> readMailboxes(String accountId) async {
    return _mailboxes[accountId] ?? const <EmailMailbox>[];
  }

  @override
  Future<void> upsertMessages({
    required String accountId,
    required String mailboxPath,
    required List<CachedEmailMessage> messages,
  }) async {
    final key = _scopeKey(accountId, mailboxPath);
    final bucket = _messagesByScope.putIfAbsent(
      key,
      () => <String, CachedEmailMessage>{},
    );
    for (final msg in messages) {
      if (msg.accountId == accountId && msg.mailboxPath == mailboxPath) {
        bucket[msg.messageKey] = msg;
      }
    }
  }

  @override
  Future<List<CachedEmailMessage>> readMessages({
    required String accountId,
    required String mailboxPath,
  }) async {
    final bucket = _messagesByScope[_scopeKey(accountId, mailboxPath)];
    if (bucket == null) return const <CachedEmailMessage>[];
    final sorted = bucket.values.toList(growable: false)
      ..sort((a, b) => _compareNullableDateDesc(a.receivedAt, b.receivedAt));
    return sorted;
  }

  @override
  Future<List<CachedEmailMessage>> readUnifiedMessages({
    required List<String> accountIds,
    required String mailboxPath,
  }) async {
    final dedup = <String, CachedEmailMessage>{};
    for (final accountId in accountIds) {
      final bucket = _messagesByScope[_scopeKey(accountId, mailboxPath)];
      if (bucket == null) continue;
      for (final msg in bucket.values) {
        dedup[msg.globalUniqueKey] = msg;
      }
    }
    final sorted = dedup.values.toList(growable: false)
      ..sort((a, b) => _compareNullableDateDesc(a.receivedAt, b.receivedAt));
    return sorted;
  }

  @override
  Future<void> updateMessageFlags({
    required String accountId,
    required String mailboxPath,
    required String messageKey,
    bool? isRead,
    bool? isStarred,
  }) async {
    final bucket = _messagesByScope[_scopeKey(accountId, mailboxPath)];
    final existing = bucket?[messageKey];
    if (bucket != null && existing != null) {
      bucket[messageKey] = existing.copyWith(
        isRead: isRead,
        isStarred: isStarred,
      );
    }
  }

  @override
  Future<void> updateMultipleMessageFlags({
    required String accountId,
    required String mailboxPath,
    required List<String> messageKeys,
    bool? isRead,
    bool? isStarred,
  }) async {
    for (final key in messageKeys) {
      await updateMessageFlags(
        accountId: accountId,
        mailboxPath: mailboxPath,
        messageKey: key,
        isRead: isRead,
        isStarred: isStarred,
      );
    }
  }

  @override
  Future<void> moveMessages({
    required String accountId,
    required String sourceMailboxPath,
    required String targetMailboxPath,
    required List<String> messageKeys,
  }) async {
    if (sourceMailboxPath == targetMailboxPath) return;
    final srcBucket = _messagesByScope[_scopeKey(accountId, sourceMailboxPath)];
    if (srcBucket == null) return;
    final dstBucket = _messagesByScope.putIfAbsent(
      _scopeKey(accountId, targetMailboxPath),
      () => <String, CachedEmailMessage>{},
    );
    for (final key in messageKeys) {
      final msg = srcBucket.remove(key);
      if (msg != null) {
        dstBucket[key] = msg.copyWith(mailboxPath: targetMailboxPath);
      }
      final body = _bodies.remove('$accountId::$sourceMailboxPath::$key');
      if (body != null) {
        _bodies['$accountId::$targetMailboxPath::$key'] = CachedEmailBody(
          accountId: body.accountId,
          mailboxPath: targetMailboxPath,
          messageKey: body.messageKey,
          plainTextBody: body.plainTextBody,
          htmlBody: body.htmlBody,
          attachments: body.attachments,
          cachedAt: body.cachedAt,
        );
      }
    }
  }

  @override
  Future<void> deleteMessages({
    required String accountId,
    required String mailboxPath,
    required List<String> messageKeys,
  }) async {
    final bucket = _messagesByScope[_scopeKey(accountId, mailboxPath)];
    for (final key in messageKeys) {
      bucket?.remove(key);
      _bodies.remove('$accountId::$mailboxPath::$key');
    }
  }

  @override
  Future<List<CachedEmailMessage>> searchMessages({
    required List<String> accountIds,
    required EmailSearchQuery query,
  }) async {
    final allowedAccounts = accountIds.toSet();
    final filter = query.filter;
    final results = <CachedEmailMessage>[];
    for (final bucket in _messagesByScope.values) {
      for (final msg in bucket.values) {
        if (!allowedAccounts.contains(msg.accountId)) continue;
        if (filter.accountId != null && msg.accountId != filter.accountId) {
          continue;
        }
        if (filter.mailboxPath != null &&
            msg.mailboxPath != filter.mailboxPath) {
          continue;
        }
        if (matchesLocalSearchQuery(msg, query)) {
          results.add(msg);
        }
      }
    }
    results.sort(
      (a, b) => _compareNullableDateDesc(a.receivedAt, b.receivedAt),
    );
    return results;
  }

  @override
  Future<void> saveSyncState(AccountSyncState syncState) async {
    _syncStates[_scopeKey(syncState.accountId, syncState.mailboxPath)] =
        syncState;
  }

  @override
  Future<AccountSyncState?> readSyncState({
    required String accountId,
    required String mailboxPath,
  }) async {
    return _syncStates[_scopeKey(accountId, mailboxPath)];
  }

  @override
  Future<void> clearAccountCache(String accountId) async {
    _mailboxes.remove(accountId);
    _messagesByScope.removeWhere((key, _) => key.startsWith('$accountId::'));
    _syncStates.removeWhere((key, _) => key.startsWith('$accountId::'));
    _bodies.removeWhere((key, _) => key.startsWith('$accountId::'));
  }

  @override
  Future<void> saveMessageBodies(List<CachedEmailBody> bodies) async {
    for (final body in bodies) {
      _bodies['${body.accountId}::${body.mailboxPath}::${body.messageKey}'] =
          body;
    }
  }

  @override
  Future<CachedEmailBody?> readMessageBody({
    required String accountId,
    required String mailboxPath,
    required String messageKey,
  }) async {
    return _bodies['$accountId::$mailboxPath::$messageKey'];
  }

  @override
  Future<void> clearMessageBodies({String? accountId}) async {
    if (accountId == null) {
      _bodies.clear();
    } else {
      _bodies.removeWhere((key, _) => key.startsWith('$accountId::'));
    }
  }

  @override
  Future<int> getCachedBodyCount({String? accountId}) async {
    if (accountId == null) return _bodies.length;
    return _bodies.keys.where((k) => k.startsWith('$accountId::')).length;
  }

  @override
  Future<void> saveSyncSettings(AccountSyncSettings settings) async {
    _syncSettings[settings.accountId] = settings;
  }

  @override
  Future<AccountSyncSettings> readSyncSettings(String accountId) async {
    return _syncSettings[accountId] ??
        AccountSyncSettings(accountId: accountId);
  }
}

/// Evaluates whether a cached message satisfies [query] criteria.
bool matchesLocalSearchQuery(
  CachedEmailMessage message,
  EmailSearchQuery query,
) {
  final filter = query.filter;
  switch (filter.readStatus) {
    case ReadStatusFilter.all:
      break;
    case ReadStatusFilter.unread:
      if (message.isRead) return false;
    case ReadStatusFilter.read:
      if (!message.isRead) return false;
  }

  if (filter.starredOnly && !message.isStarred) return false;
  if (filter.hasAttachments && !message.hasAttachments) return false;

  final fromFilter = filter.from?.trim().toLowerCase();
  if (fromFilter != null && fromFilter.isNotEmpty) {
    final matchesFrom =
        (message.senderName ?? '').toLowerCase().contains(fromFilter) ||
        (message.senderEmail ?? '').toLowerCase().contains(fromFilter);
    if (!matchesFrom) return false;
  }

  final toFilter = filter.to?.trim().toLowerCase();
  if (toFilter != null && toFilter.isNotEmpty) {
    if (!message.recipientsText.toLowerCase().contains(toFilter)) {
      return false;
    }
  }

  final localDate = message.receivedAt?.toLocal();
  if (filter.dateFrom != null) {
    if (localDate == null) return false;
    final start = DateTime(
      filter.dateFrom!.year,
      filter.dateFrom!.month,
      filter.dateFrom!.day,
    );
    if (localDate.isBefore(start)) return false;
  }
  if (filter.dateTo != null) {
    if (localDate == null) return false;
    final endExclusive = DateTime(
      filter.dateTo!.year,
      filter.dateTo!.month,
      filter.dateTo!.day + 1,
    );
    if (!localDate.isBefore(endExclusive)) return false;
  }

  final text = query.text.trim().toLowerCase();
  if (text.isNotEmpty) {
    final haystack = [
      message.subject,
      message.senderName ?? '',
      message.senderEmail ?? '',
      message.preview,
      message.recipientsText,
      message.attachmentNamesText,
    ].join(' ').toLowerCase();
    if (!haystack.contains(text)) return false;
  }

  return true;
}

int _compareNullableDateDesc(DateTime? a, DateTime? b) {
  final epoch = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
  return (b ?? epoch).compareTo(a ?? epoch);
}
