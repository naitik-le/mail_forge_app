import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import 'package:mail_forge/core/storage/mailforge_database.dart';
import 'package:mail_forge/features/accounts/data/datasources/account_local_datasource.dart';
import 'package:mail_forge/features/inbox/data/datasources/mail_cache_datasource.dart';
import 'package:mail_forge/features/inbox/domain/entities/account_sync_state.dart';
import 'package:mail_forge/features/inbox/domain/entities/cached_email_message.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_search_query.dart';
import 'package:mail_forge/features/sync/domain/entities/account_sync_settings.dart';
import 'package:mail_forge/features/sync/domain/entities/cached_email_body.dart';
import 'package:mail_forge/services/email/models/email_mailbox.dart';
import 'package:mail_forge/services/email/models/email_message.dart';

/// SQLite-backed [MailCacheDataSource] isolating all cached data by `account_id`.
class SqliteMailCacheDataSource implements MailCacheDataSource {
  SqliteMailCacheDataSource({
    required MailForgeDatabase database,
    required AccountLocalDataSource accountLocalDataSource,
  }) : _database = database,
       _accountLocalDataSource = accountLocalDataSource;

  final MailForgeDatabase _database;
  final AccountLocalDataSource _accountLocalDataSource;

  @override
  Future<void> saveMailboxes({
    required String accountId,
    required List<EmailMailbox> mailboxes,
  }) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      await txn.delete(
        'mailboxes',
        where: 'account_id = ?',
        whereArgs: [accountId],
      );
      for (final mailbox in mailboxes) {
        await txn.insert('mailboxes', <String, Object?>{
          'account_id': accountId,
          'encoded_path': mailbox.encodedPath,
          'name': mailbox.name,
          'role': mailbox.role.name,
          'unread_count': mailbox.unreadCount,
          'total_count': mailbox.totalCount,
          'path_separator': mailbox.pathSeparator,
          'has_children': mailbox.hasChildren ? 1 : 0,
          'is_selectable': mailbox.isSelectable ? 1 : 0,
          'uid_validity': mailbox.uidValidity,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  @override
  Future<List<EmailMailbox>> readMailboxes(String accountId) async {
    final db = await _database.database;
    final rows = await db.query(
      'mailboxes',
      where: 'account_id = ?',
      whereArgs: [accountId],
      orderBy: 'name ASC',
    );
    return rows
        .map(
          (row) => EmailMailbox(
            name: row['name']! as String,
            encodedPath: row['encoded_path']! as String,
            role: MailboxRole.values.firstWhere(
              (r) => r.name == row['role'],
              orElse: () => MailboxRole.other,
            ),
            unreadCount: row['unread_count'] as int? ?? 0,
            totalCount: row['total_count'] as int? ?? 0,
            pathSeparator: row['path_separator'] as String? ?? '/',
            hasChildren: (row['has_children'] as int? ?? 0) == 1,
            isSelectable: (row['is_selectable'] as int? ?? 1) == 1,
            uidValidity: row['uid_validity'] as int?,
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<void> upsertMessages({
    required String accountId,
    required String mailboxPath,
    required List<CachedEmailMessage> messages,
  }) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      for (final msg in messages) {
        if (msg.accountId != accountId || msg.mailboxPath != mailboxPath) {
          continue;
        }
        await txn.insert('messages', <String, Object?>{
          'account_id': accountId,
          'mailbox_path': mailboxPath,
          'message_key': msg.messageKey,
          'uid': msg.uid,
          'sequence_id': msg.sequenceId,
          'subject': msg.subject,
          'sender_name': msg.senderName ?? '',
          'sender_email': msg.senderEmail ?? '',
          'preview': msg.preview,
          'received_at_ms': msg.receivedAt?.toUtc().millisecondsSinceEpoch ?? 0,
          'is_read': msg.isRead ? 1 : 0,
          'is_starred': msg.isStarred ? 1 : 0,
          'has_attachments': msg.hasAttachments ? 1 : 0,
          'recipients_text': msg.recipientsText,
          'attachment_names_text': msg.attachmentNamesText,
          'message_id': msg.messageId,
          'in_reply_to': msg.inReplyTo,
          'references_text': msg.references.join(' '),
          'headers_json': jsonEncode(<String, Object?>{
            'to': msg.to.map((p) => p.toJson()).toList(growable: false),
            'cc': msg.cc.map((p) => p.toJson()).toList(growable: false),
            'bcc': msg.bcc.map((p) => p.toJson()).toList(growable: false),
            'replyTo': msg.replyTo.map((p) => p.toJson()).toList(growable: false),
          }),
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  @override
  Future<List<CachedEmailMessage>> readMessages({
    required String accountId,
    required String mailboxPath,
  }) async {
    final account = await _accountLocalDataSource.readById(accountId);
    final db = await _database.database;
    final rows = await db.query(
      'messages',
      where: 'account_id = ? AND mailbox_path = ?',
      whereArgs: [accountId, mailboxPath],
      orderBy: 'received_at_ms DESC',
    );
    return rows
        .map(
          (row) => _mapMessageRow(
            row,
            accountEmail: account?.emailAddress ?? '',
            accountDisplayName: account?.displayName ?? '',
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<List<CachedEmailMessage>> readUnifiedMessages({
    required List<String> accountIds,
    required String mailboxPath,
  }) async {
    if (accountIds.isEmpty) {
      return const <CachedEmailMessage>[];
    }
    final accounts = await _accountLocalDataSource.readAll();
    final accountMap = {for (final a in accounts) a.id: a};

    final db = await _database.database;
    final placeholders = List.filled(accountIds.length, '?').join(', ');
    final rows = await db.query(
      'messages',
      where: 'mailbox_path = ? AND account_id IN ($placeholders)',
      whereArgs: [mailboxPath, ...accountIds],
      orderBy: 'received_at_ms DESC',
    );

    final dedup = <String, CachedEmailMessage>{};
    for (final row in rows) {
      final accountId = row['account_id']! as String;
      final account = accountMap[accountId];
      final msg = _mapMessageRow(
        row,
        accountEmail: account?.emailAddress ?? '',
        accountDisplayName: account?.displayName ?? '',
      );
      dedup[msg.globalUniqueKey] = msg;
    }
    return dedup.values.toList(growable: false);
  }

  @override
  Future<void> updateMessageFlags({
    required String accountId,
    required String mailboxPath,
    required String messageKey,
    bool? isRead,
    bool? isStarred,
  }) async {
    final updates = <String, Object?>{};
    if (isRead != null) updates['is_read'] = isRead ? 1 : 0;
    if (isStarred != null) updates['is_starred'] = isStarred ? 1 : 0;
    if (updates.isEmpty) return;

    final db = await _database.database;
    await db.update(
      'messages',
      updates,
      where: 'account_id = ? AND mailbox_path = ? AND message_key = ?',
      whereArgs: [accountId, mailboxPath, messageKey],
    );
  }

  @override
  Future<void> updateMultipleMessageFlags({
    required String accountId,
    required String mailboxPath,
    required List<String> messageKeys,
    bool? isRead,
    bool? isStarred,
  }) async {
    if (messageKeys.isEmpty) return;
    final updates = <String, Object?>{};
    if (isRead != null) updates['is_read'] = isRead ? 1 : 0;
    if (isStarred != null) updates['is_starred'] = isStarred ? 1 : 0;
    if (updates.isEmpty) return;

    final db = await _database.database;
    final placeholders = List.filled(messageKeys.length, '?').join(', ');
    await db.update(
      'messages',
      updates,
      where:
          'account_id = ? AND mailbox_path = ? AND message_key IN ($placeholders)',
      whereArgs: [accountId, mailboxPath, ...messageKeys],
    );
  }

  @override
  Future<void> moveMessages({
    required String accountId,
    required String sourceMailboxPath,
    required String targetMailboxPath,
    required List<String> messageKeys,
  }) async {
    if (messageKeys.isEmpty || sourceMailboxPath == targetMailboxPath) return;
    final db = await _database.database;
    final placeholders = List.filled(messageKeys.length, '?').join(', ');
    await db.transaction((txn) async {
      // Remove any colliding key in target before updating mailbox_path.
      await txn.delete(
        'messages',
        where:
            'account_id = ? AND mailbox_path = ? AND message_key IN ($placeholders)',
        whereArgs: [accountId, targetMailboxPath, ...messageKeys],
      );
      await txn.update(
        'messages',
        <String, Object?>{'mailbox_path': targetMailboxPath},
        where:
            'account_id = ? AND mailbox_path = ? AND message_key IN ($placeholders)',
        whereArgs: [accountId, sourceMailboxPath, ...messageKeys],
      );
      await txn.delete(
        'message_bodies',
        where:
            'account_id = ? AND mailbox_path = ? AND message_key IN ($placeholders)',
        whereArgs: [accountId, targetMailboxPath, ...messageKeys],
      );
      await txn.update(
        'message_bodies',
        <String, Object?>{'mailbox_path': targetMailboxPath},
        where:
            'account_id = ? AND mailbox_path = ? AND message_key IN ($placeholders)',
        whereArgs: [accountId, sourceMailboxPath, ...messageKeys],
      );
    });
  }

  @override
  Future<void> deleteMessages({
    required String accountId,
    required String mailboxPath,
    required List<String> messageKeys,
  }) async {
    if (messageKeys.isEmpty) return;
    final db = await _database.database;
    final placeholders = List.filled(messageKeys.length, '?').join(', ');
    await db.transaction((txn) async {
      await txn.delete(
        'messages',
        where:
            'account_id = ? AND mailbox_path = ? AND message_key IN ($placeholders)',
        whereArgs: [accountId, mailboxPath, ...messageKeys],
      );
      await txn.delete(
        'message_bodies',
        where:
            'account_id = ? AND mailbox_path = ? AND message_key IN ($placeholders)',
        whereArgs: [accountId, mailboxPath, ...messageKeys],
      );
    });
  }

  @override
  Future<List<CachedEmailMessage>> searchMessages({
    required List<String> accountIds,
    required EmailSearchQuery query,
  }) async {
    if (accountIds.isEmpty) return const <CachedEmailMessage>[];
    final accounts = await _accountLocalDataSource.readAll();
    final accountMap = {for (final a in accounts) a.id: a};

    final targetAccountId = query.filter.accountId;
    final scopedAccountIds = targetAccountId != null
        ? accountIds.where((id) => id == targetAccountId).toList(growable: false)
        : accountIds;
    if (scopedAccountIds.isEmpty) return const <CachedEmailMessage>[];

    final db = await _database.database;
    final placeholders = List.filled(scopedAccountIds.length, '?').join(', ');
    final whereClauses = <String>['account_id IN ($placeholders)'];
    final whereArgs = <Object?>[...scopedAccountIds];

    if (query.filter.mailboxPath != null &&
        query.filter.mailboxPath!.trim().isNotEmpty) {
      whereClauses.add('mailbox_path = ?');
      whereArgs.add(query.filter.mailboxPath);
    }

    final rows = await db.query(
      'messages',
      where: whereClauses.join(' AND '),
      whereArgs: whereArgs,
      orderBy: 'received_at_ms DESC',
    );

    final results = <CachedEmailMessage>[];
    for (final row in rows) {
      final accountId = row['account_id']! as String;
      final account = accountMap[accountId];
      final msg = _mapMessageRow(
        row,
        accountEmail: account?.emailAddress ?? '',
        accountDisplayName: account?.displayName ?? '',
      );
      if (matchesLocalSearchQuery(msg, query)) {
        results.add(msg);
      }
    }
    return results;
  }

  @override
  Future<void> saveSyncState(AccountSyncState syncState) async {
    final db = await _database.database;
    await db.insert('sync_states', <String, Object?>{
      'account_id': syncState.accountId,
      'mailbox_path': syncState.mailboxPath,
      'status': syncState.status.name,
      'last_synced_at_ms': syncState.lastSyncedAt
          ?.toUtc()
          .millisecondsSinceEpoch,
      'error_message': syncState.errorMessage,
      'has_more': syncState.hasMore ? 1 : 0,
      'current_page': syncState.currentPage,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<AccountSyncState?> readSyncState({
    required String accountId,
    required String mailboxPath,
  }) async {
    final db = await _database.database;
    final rows = await db.query(
      'sync_states',
      where: 'account_id = ? AND mailbox_path = ?',
      whereArgs: [accountId, mailboxPath],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    final lastSyncedMs = row['last_synced_at_ms'] as int?;
    return AccountSyncState(
      accountId: row['account_id']! as String,
      mailboxPath: row['mailbox_path']! as String,
      status: AccountSyncStatus.values.firstWhere(
        (s) => s.name == row['status'],
        orElse: () => AccountSyncStatus.idle,
      ),
      lastSyncedAt: lastSyncedMs != null
          ? DateTime.fromMillisecondsSinceEpoch(lastSyncedMs, isUtc: true)
          : null,
      errorMessage: row['error_message'] as String?,
      hasMore: (row['has_more'] as int? ?? 1) == 1,
      currentPage: row['current_page'] as int? ?? 1,
    );
  }

  @override
  Future<void> clearAccountCache(String accountId) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      await txn.delete(
        'mailboxes',
        where: 'account_id = ?',
        whereArgs: [accountId],
      );
      await txn.delete(
        'messages',
        where: 'account_id = ?',
        whereArgs: [accountId],
      );
      await txn.delete(
        'sync_states',
        where: 'account_id = ?',
        whereArgs: [accountId],
      );
      await txn.delete(
        'message_bodies',
        where: 'account_id = ?',
        whereArgs: [accountId],
      );
    });
  }

  @override
  Future<void> saveMessageBodies(List<CachedEmailBody> bodies) async {
    if (bodies.isEmpty) return;
    final db = await _database.database;
    await db.transaction((txn) async {
      for (final body in bodies) {
        await txn.insert('message_bodies', <String, Object?>{
          'account_id': body.accountId,
          'mailbox_path': body.mailboxPath,
          'message_key': body.messageKey,
          'plain_text_body': body.plainTextBody,
          'html_body': body.htmlBody,
          'attachments_json': CachedEmailBody.encodeAttachments(
            body.attachments,
          ),
          'cached_at_ms': body.cachedAt.toUtc().millisecondsSinceEpoch,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  @override
  Future<CachedEmailBody?> readMessageBody({
    required String accountId,
    required String mailboxPath,
    required String messageKey,
  }) async {
    final db = await _database.database;
    final rows = await db.query(
      'message_bodies',
      where: 'account_id = ? AND mailbox_path = ? AND message_key = ?',
      whereArgs: [accountId, mailboxPath, messageKey],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    return CachedEmailBody(
      accountId: row['account_id']! as String,
      mailboxPath: row['mailbox_path']! as String,
      messageKey: row['message_key']! as String,
      plainTextBody: row['plain_text_body'] as String?,
      htmlBody: row['html_body'] as String?,
      attachments: CachedEmailBody.decodeAttachments(
        row['attachments_json'] as String? ?? '[]',
      ),
      cachedAt: DateTime.fromMillisecondsSinceEpoch(
        row['cached_at_ms']! as int,
        isUtc: true,
      ),
    );
  }

  @override
  Future<void> clearMessageBodies({String? accountId}) async {
    final db = await _database.database;
    if (accountId == null) {
      await db.delete('message_bodies');
    } else {
      await db.delete(
        'message_bodies',
        where: 'account_id = ?',
        whereArgs: [accountId],
      );
    }
  }

  @override
  Future<int> getCachedBodyCount({String? accountId}) async {
    final db = await _database.database;
    final result = accountId == null
        ? await db.rawQuery('SELECT COUNT(*) AS cnt FROM message_bodies')
        : await db.rawQuery(
            'SELECT COUNT(*) AS cnt FROM message_bodies WHERE account_id = ?',
            [accountId],
          );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  @override
  Future<void> saveSyncSettings(AccountSyncSettings settings) async {
    final db = await _database.database;
    await db.insert('sync_preferences', <String, Object?>{
      'account_id': settings.accountId,
      'payload_json': settings.toJsonString(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<AccountSyncSettings> readSyncSettings(String accountId) async {
    final db = await _database.database;
    final rows = await db.query(
      'sync_preferences',
      where: 'account_id = ?',
      whereArgs: [accountId],
      limit: 1,
    );
    if (rows.isEmpty) {
      return AccountSyncSettings(accountId: accountId);
    }
    final decoded = jsonDecode(rows.first['payload_json']! as String);
    if (decoded is Map<String, Object?>) {
      return AccountSyncSettings.fromJson(decoded);
    }
    return AccountSyncSettings(accountId: accountId);
  }

  CachedEmailMessage _mapMessageRow(
    Map<String, Object?> row, {
    required String accountEmail,
    required String accountDisplayName,
  }) {
    final headersMap = _decodeHeadersJson(row['headers_json'] as String?);
    final rawSenderName = (row['sender_name'] as String?)?.trim();
    final rawSenderEmail = (row['sender_email'] as String?)?.trim();
    final receivedAtMs = row['received_at_ms'] as int?;

    return CachedEmailMessage(
      accountId: row['account_id']! as String,
      accountEmail: accountEmail,
      accountDisplayName: accountDisplayName,
      mailboxPath: row['mailbox_path']! as String,
      messageKey: row['message_key']! as String,
      uid: row['uid'] as int?,
      sequenceId: row['sequence_id']! as int,
      subject: row['subject']! as String,
      senderName: (rawSenderName != null && rawSenderName.isNotEmpty) ? rawSenderName : null,
      senderEmail: (rawSenderEmail != null && rawSenderEmail.isNotEmpty && rawSenderEmail != 'unknown@sender')
          ? rawSenderEmail
          : null,
      preview: row['preview']! as String,
      receivedAt: (receivedAtMs != null && receivedAtMs > 0)
          ? DateTime.fromMillisecondsSinceEpoch(receivedAtMs, isUtc: true)
          : null,
      isRead: (row['is_read'] as int? ?? 0) == 1,
      isStarred: (row['is_starred'] as int? ?? 0) == 1,
      hasAttachments: (row['has_attachments'] as int? ?? 0) == 1,
      recipientsText: row['recipients_text'] as String? ?? '',
      attachmentNamesText: row['attachment_names_text'] as String? ?? '',
      messageId: row['message_id'] as String?,
      inReplyTo: row['in_reply_to'] as String?,
      references: ((row['references_text'] as String?) ?? '')
          .split(RegExp(r'\s+'))
          .where((id) => id.trim().isNotEmpty)
          .toList(growable: false),
      to: _parseParticipantList(headersMap['to']),
      cc: _parseParticipantList(headersMap['cc']),
      bcc: _parseParticipantList(headersMap['bcc']),
      replyTo: _parseParticipantList(headersMap['replyTo']),
    );
  }

  Map<String, Object?> _decodeHeadersJson(String? raw) {
    if (raw == null || raw.trim().isEmpty || raw.trim() == '{}') {
      return const <String, Object?>{};
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, Object?>) return decoded;
      if (decoded is Map) {
        return decoded.map((k, v) => MapEntry(k.toString(), v));
      }
    } catch (_) {}
    return const <String, Object?>{};
  }

  List<EmailParticipant> _parseParticipantList(Object? rawList) {
    if (rawList is! List) return const <EmailParticipant>[];
    return rawList
        .whereType<Map>()
        .map((m) => EmailParticipant.fromJson(m.map((k, v) => MapEntry(k.toString(), v))))
        .where((p) => p.emailAddress.isNotEmpty)
        .toList(growable: false);
  }
}
