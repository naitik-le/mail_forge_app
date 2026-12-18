import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import 'package:mail_forge/core/storage/mailforge_database.dart';
import 'package:mail_forge/features/accounts/data/datasources/account_local_datasource.dart';
import 'package:mail_forge/features/accounts/data/models/email_account_model.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';

/// SQLite-backed [AccountLocalDataSource] storing non-secret account metadata.
class SqliteAccountLocalDataSource implements AccountLocalDataSource {
  SqliteAccountLocalDataSource({required MailForgeDatabase database})
    : _database = database;

  final MailForgeDatabase _database;

  @override
  Future<List<EmailAccount>> readAll() async {
    final db = await _database.database;
    final rows = await db.query('accounts', orderBy: 'is_default DESC, id ASC');
    return rows
        .map(
          (row) => EmailAccountModel.fromJson(
            jsonDecode(row['payload_json']! as String) as Map<String, dynamic>,
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<EmailAccount?> readById(String id) async {
    final db = await _database.database;
    final rows = await db.query(
      'accounts',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return EmailAccountModel.fromJson(
      jsonDecode(rows.first['payload_json']! as String) as Map<String, dynamic>,
    );
  }

  @override
  Future<void> upsert(EmailAccount account) async {
    final db = await _database.database;
    await db.insert('accounts', <String, Object?>{
      'id': account.id,
      'is_default': account.isDefault ? 1 : 0,
      'payload_json': jsonEncode(EmailAccountModel.toJson(account)),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<void> delete(String id) async {
    final db = await _database.database;
    await db.delete('accounts', where: 'id = ?', whereArgs: [id]);
  }
}
