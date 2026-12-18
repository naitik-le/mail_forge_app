import 'package:sqflite/sqflite.dart';

import 'package:mail_forge/core/storage/mailforge_database.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_bulk_action.dart';
import 'package:mail_forge/features/sync/domain/entities/offline_queue_item.dart';

/// Persistence contract for queued offline message operations.
abstract interface class OfflineQueueDataSource {
  Future<OfflineQueueItem> enqueue(OfflineQueueItem item);

  Future<void> updateItem(OfflineQueueItem item);

  Future<List<OfflineQueueItem>> readAll({String? accountId});

  Future<List<OfflineQueueItem>> readEligiblePending({
    DateTime? now,
    String? accountId,
  });

  Future<int> recoverStuckProcessing();

  Future<void> deleteCompleted({String? accountId});

  Future<void> clearAccount(String accountId);
}

/// In-memory [OfflineQueueDataSource] for isolated unit tests.
class InMemoryOfflineQueueDataSource implements OfflineQueueDataSource {
  final Map<String, OfflineQueueItem> _items = <String, OfflineQueueItem>{};

  @override
  Future<OfflineQueueItem> enqueue(OfflineQueueItem item) async {
    final duplicate = _items.values.cast<OfflineQueueItem?>().firstWhere(
      (existing) =>
          existing != null &&
          (existing.status == OfflineOperationStatus.pending ||
              existing.status == OfflineOperationStatus.processing) &&
          existing.deduplicationKey == item.deduplicationKey,
      orElse: () => null,
    );
    if (duplicate != null) {
      return duplicate;
    }
    _items[item.id] = item;
    return item;
  }

  @override
  Future<void> updateItem(OfflineQueueItem item) async {
    _items[item.id] = item;
  }

  @override
  Future<List<OfflineQueueItem>> readAll({String? accountId}) async {
    final list = _items.values
        .where((i) => accountId == null || i.accountId == accountId)
        .toList(growable: false)
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return list;
  }

  @override
  Future<List<OfflineQueueItem>> readEligiblePending({
    DateTime? now,
    String? accountId,
  }) async {
    final reference = (now ?? DateTime.now()).toUtc();
    return _items.values
        .where(
          (i) =>
              (accountId == null || i.accountId == accountId) &&
              i.status == OfflineOperationStatus.pending &&
              (i.nextRetryAt == null || !i.nextRetryAt!.isAfter(reference)),
        )
        .toList(growable: false)
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  }

  @override
  Future<int> recoverStuckProcessing() async {
    var recovered = 0;
    for (final entry in _items.entries.toList()) {
      if (entry.value.status == OfflineOperationStatus.processing) {
        _items[entry.key] = entry.value.copyWith(
          status: OfflineOperationStatus.pending,
          updatedAt: DateTime.now().toUtc(),
        );
        recovered++;
      }
    }
    return recovered;
  }

  @override
  Future<void> deleteCompleted({String? accountId}) async {
    _items.removeWhere(
      (_, item) =>
          item.status == OfflineOperationStatus.completed &&
          (accountId == null || item.accountId == accountId),
    );
  }

  @override
  Future<void> clearAccount(String accountId) async {
    _items.removeWhere((_, item) => item.accountId == accountId);
  }
}

/// SQLite-backed [OfflineQueueDataSource] persisting operations across restarts.
class SqliteOfflineQueueDataSource implements OfflineQueueDataSource {
  SqliteOfflineQueueDataSource({required MailForgeDatabase database})
    : _database = database;

  final MailForgeDatabase _database;

  @override
  Future<OfflineQueueItem> enqueue(OfflineQueueItem item) async {
    final db = await _database.database;
    final existing = await db.query(
      'offline_queue',
      where:
          'account_id = ? AND mailbox_path = ? AND message_key = ? AND action_type = ? AND status IN (?, ?)',
      whereArgs: [
        item.accountId,
        item.mailboxPath,
        item.messageKey,
        item.action.type.name,
        OfflineOperationStatus.pending.name,
        OfflineOperationStatus.processing.name,
      ],
    );
    for (final row in existing) {
      final mapped = _mapRow(row);
      if (mapped.deduplicationKey == item.deduplicationKey) {
        return mapped;
      }
    }

    await db.insert(
      'offline_queue',
      _toRow(item),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    return item;
  }

  @override
  Future<void> updateItem(OfflineQueueItem item) async {
    final db = await _database.database;
    await db.update(
      'offline_queue',
      _toRow(item),
      where: 'id = ?',
      whereArgs: [item.id],
    );
  }

  @override
  Future<List<OfflineQueueItem>> readAll({String? accountId}) async {
    final db = await _database.database;
    final rows = await db.query(
      'offline_queue',
      where: accountId != null ? 'account_id = ?' : null,
      whereArgs: accountId != null ? [accountId] : null,
      orderBy: 'created_at_ms ASC',
    );
    return rows.map(_mapRow).toList(growable: false);
  }

  @override
  Future<List<OfflineQueueItem>> readEligiblePending({
    DateTime? now,
    String? accountId,
  }) async {
    final db = await _database.database;
    final nowMs = (now ?? DateTime.now()).toUtc().millisecondsSinceEpoch;
    final where = accountId != null
        ? 'account_id = ? AND status = ? AND (next_retry_at_ms IS NULL OR next_retry_at_ms <= ?)'
        : 'status = ? AND (next_retry_at_ms IS NULL OR next_retry_at_ms <= ?)';
    final args = accountId != null
        ? <Object?>[accountId, OfflineOperationStatus.pending.name, nowMs]
        : <Object?>[OfflineOperationStatus.pending.name, nowMs];

    final rows = await db.query(
      'offline_queue',
      where: where,
      whereArgs: args,
      orderBy: 'created_at_ms ASC',
    );
    return rows.map(_mapRow).toList(growable: false);
  }

  @override
  Future<int> recoverStuckProcessing() async {
    final db = await _database.database;
    return db.update(
      'offline_queue',
      <String, Object?>{
        'status': OfflineOperationStatus.pending.name,
        'updated_at_ms': DateTime.now().toUtc().millisecondsSinceEpoch,
      },
      where: 'status = ?',
      whereArgs: [OfflineOperationStatus.processing.name],
    );
  }

  @override
  Future<void> deleteCompleted({String? accountId}) async {
    final db = await _database.database;
    if (accountId == null) {
      await db.delete(
        'offline_queue',
        where: 'status = ?',
        whereArgs: [OfflineOperationStatus.completed.name],
      );
    } else {
      await db.delete(
        'offline_queue',
        where: 'account_id = ? AND status = ?',
        whereArgs: [accountId, OfflineOperationStatus.completed.name],
      );
    }
  }

  @override
  Future<void> clearAccount(String accountId) async {
    final db = await _database.database;
    await db.delete(
      'offline_queue',
      where: 'account_id = ?',
      whereArgs: [accountId],
    );
  }

  Map<String, Object?> _toRow(OfflineQueueItem item) {
    return <String, Object?>{
      'id': item.id,
      'account_id': item.accountId,
      'mailbox_path': item.mailboxPath,
      'message_key': item.messageKey,
      'sequence_id': item.sequenceId,
      'uid': item.uid,
      'action_type': item.action.type.name,
      'target_mailbox_path': item.action.targetMailboxPath,
      'status': item.status.name,
      'retry_count': item.retryCount,
      'next_retry_at_ms': item.nextRetryAt?.toUtc().millisecondsSinceEpoch,
      'created_at_ms': item.createdAt.toUtc().millisecondsSinceEpoch,
      'updated_at_ms': item.updatedAt.toUtc().millisecondsSinceEpoch,
      'error_message': item.errorMessage,
      'conflict_note': item.conflictNote,
    };
  }

  OfflineQueueItem _mapRow(Map<String, Object?> row) {
    final actionType = EmailBulkActionType.values.firstWhere(
      (t) => t.name == row['action_type'],
      orElse: () => EmailBulkActionType.markRead,
    );
    final status = OfflineOperationStatus.values.firstWhere(
      (s) => s.name == row['status'],
      orElse: () => OfflineOperationStatus.pending,
    );
    final nextRetryMs = row['next_retry_at_ms'] as int?;
    return OfflineQueueItem(
      id: row['id']! as String,
      accountId: row['account_id']! as String,
      mailboxPath: row['mailbox_path']! as String,
      messageKey: row['message_key']! as String,
      sequenceId: row['sequence_id']! as int,
      uid: row['uid'] as int?,
      action: EmailBulkAction(
        type: actionType,
        targetMailboxPath: row['target_mailbox_path'] as String?,
      ),
      status: status,
      retryCount: row['retry_count'] as int? ?? 0,
      nextRetryAt: nextRetryMs != null
          ? DateTime.fromMillisecondsSinceEpoch(nextRetryMs, isUtc: true)
          : null,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        row['created_at_ms']! as int,
        isUtc: true,
      ),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        row['updated_at_ms']! as int,
        isUtc: true,
      ),
      errorMessage: row['error_message'] as String?,
      conflictNote: row['conflict_note'] as String?,
    );
  }
}
