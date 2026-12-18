import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import 'package:mail_forge/core/storage/mailforge_database.dart';
import 'package:mail_forge/features/compose/data/datasources/draft_local_datasource.dart';
import 'package:mail_forge/features/compose/domain/entities/email_draft.dart';

/// SQLite-backed [DraftLocalDataSource] isolating drafts by `account_id`.
class SqliteDraftLocalDataSource implements DraftLocalDataSource {
  SqliteDraftLocalDataSource({required MailForgeDatabase database})
    : _database = database;

  final MailForgeDatabase _database;

  @override
  Future<void> upsertDraft(EmailDraft draft) async {
    final db = await _database.database;
    await db.insert('drafts', <String, Object?>{
      'id': draft.id,
      'account_id': draft.accountId,
      'updated_at_ms': draft.updatedAt.toUtc().millisecondsSinceEpoch,
      'payload_json': jsonEncode(draft.toJson()),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<List<EmailDraft>> readDraftsByAccount(String accountId) async {
    final db = await _database.database;
    final rows = await db.query(
      'drafts',
      where: 'account_id = ?',
      whereArgs: [accountId],
      orderBy: 'updated_at_ms DESC',
    );
    return rows
        .map(
          (row) => EmailDraft.fromJson(
            jsonDecode(row['payload_json']! as String) as Map<String, dynamic>,
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<EmailDraft?> readDraftById({
    required String accountId,
    required String draftId,
  }) async {
    final db = await _database.database;
    final rows = await db.query(
      'drafts',
      where: 'id = ? AND account_id = ?',
      whereArgs: [draftId, accountId],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return EmailDraft.fromJson(
      jsonDecode(rows.first['payload_json']! as String) as Map<String, dynamic>,
    );
  }

  @override
  Future<void> deleteDraft({
    required String accountId,
    required String draftId,
  }) async {
    final db = await _database.database;
    await db.delete(
      'drafts',
      where: 'id = ? AND account_id = ?',
      whereArgs: [draftId, accountId],
    );
  }
}
