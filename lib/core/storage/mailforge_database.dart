import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// SQLite database manager for non-secret account metadata, mailboxes,
/// cached message previews, and synchronization state.
///
/// Credentials and OAuth tokens are never stored in this database; they
/// remain exclusively in [CredentialVault] (`flutter_secure_storage`).
class MailForgeDatabase {
  MailForgeDatabase({String databaseName = 'mailforge.db'})
    : _databaseName = databaseName;

  static const int _schemaVersion = 6;
  final String _databaseName;
  Database? _db;

  Future<Database> get database async {
    final existing = _db;
    if (existing != null && existing.isOpen) {
      return existing;
    }

    final dbDir = await getDatabasesPath();
    final dbPath = p.join(dbDir, _databaseName);
    final opened = await openDatabase(
      dbPath,
      version: _schemaVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE accounts (
            id TEXT PRIMARY KEY,
            is_default INTEGER NOT NULL DEFAULT 0,
            payload_json TEXT NOT NULL
          )
        ''');

        await db.execute('''
          CREATE TABLE mailboxes (
            account_id TEXT NOT NULL,
            encoded_path TEXT NOT NULL,
            name TEXT NOT NULL,
            role TEXT NOT NULL,
            unread_count INTEGER NOT NULL DEFAULT 0,
            total_count INTEGER NOT NULL DEFAULT 0,
            path_separator TEXT NOT NULL DEFAULT '/',
            has_children INTEGER NOT NULL DEFAULT 0,
            is_selectable INTEGER NOT NULL DEFAULT 1,
            uid_validity INTEGER,
            PRIMARY KEY (account_id, encoded_path),
            FOREIGN KEY (account_id) REFERENCES accounts(id) ON DELETE CASCADE
          )
        ''');

        await db.execute('''
          CREATE TABLE messages (
            account_id TEXT NOT NULL,
            mailbox_path TEXT NOT NULL,
            message_key TEXT NOT NULL,
            uid INTEGER,
            sequence_id INTEGER NOT NULL,
            subject TEXT NOT NULL,
            sender_name TEXT NOT NULL,
            sender_email TEXT NOT NULL,
            preview TEXT NOT NULL,
            received_at_ms INTEGER,
            is_read INTEGER NOT NULL DEFAULT 0,
            is_starred INTEGER NOT NULL DEFAULT 0,
            has_attachments INTEGER NOT NULL DEFAULT 0,
            recipients_text TEXT NOT NULL DEFAULT '',
            attachment_names_text TEXT NOT NULL DEFAULT '',
            message_id TEXT,
            in_reply_to TEXT,
            references_text TEXT NOT NULL DEFAULT '',
            headers_json TEXT NOT NULL DEFAULT '{}',
            PRIMARY KEY (account_id, mailbox_path, message_key),
            FOREIGN KEY (account_id) REFERENCES accounts(id) ON DELETE CASCADE
          )
        ''');

        await db.execute('''
          CREATE INDEX idx_messages_received_at
          ON messages (received_at_ms DESC)
        ''');

        await db.execute('''
          CREATE INDEX idx_messages_account_mailbox_time
          ON messages (account_id, mailbox_path, received_at_ms DESC)
        ''');

        await db.execute('''
          CREATE TABLE sync_states (
            account_id TEXT NOT NULL,
            mailbox_path TEXT NOT NULL,
            status TEXT NOT NULL,
            last_synced_at_ms INTEGER,
            error_message TEXT,
            has_more INTEGER NOT NULL DEFAULT 1,
            current_page INTEGER NOT NULL DEFAULT 1,
            PRIMARY KEY (account_id, mailbox_path),
            FOREIGN KEY (account_id) REFERENCES accounts(id) ON DELETE CASCADE
          )
        ''');

        await _createDraftsTable(db);
        await _createPhase6Tables(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await _createDraftsTable(db);
        }
        if (oldVersion < 3) {
          await _upgradeToV3(db);
        }
        if (oldVersion < 4) {
          await _createPhase6Tables(db);
        }
        if (oldVersion < 5) {
          await _upgradeToV5(db);
        }
        if (oldVersion < 6) {
          await _upgradeToV6(db);
        }
      },
    );

    _db = opened;
    return opened;
  }

  Future<void> _createDraftsTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS drafts (
        id TEXT PRIMARY KEY,
        account_id TEXT NOT NULL,
        updated_at_ms INTEGER NOT NULL,
        payload_json TEXT NOT NULL,
        FOREIGN KEY (account_id) REFERENCES accounts(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_drafts_account_updated
      ON drafts (account_id, updated_at_ms DESC)
    ''');
  }

  Future<void> _upgradeToV3(Database db) async {
    await db.execute(
      "ALTER TABLE mailboxes ADD COLUMN path_separator TEXT NOT NULL DEFAULT '/'",
    );
    await db.execute(
      'ALTER TABLE mailboxes ADD COLUMN has_children INTEGER NOT NULL DEFAULT 0',
    );
    await db.execute(
      'ALTER TABLE mailboxes ADD COLUMN is_selectable INTEGER NOT NULL DEFAULT 1',
    );
    await db.execute('ALTER TABLE mailboxes ADD COLUMN uid_validity INTEGER');
    await db.execute(
      "ALTER TABLE messages ADD COLUMN recipients_text TEXT NOT NULL DEFAULT ''",
    );
    await db.execute(
      "ALTER TABLE messages ADD COLUMN attachment_names_text TEXT NOT NULL DEFAULT ''",
    );
  }

  Future<void> _upgradeToV5(Database db) async {
    await db.execute('ALTER TABLE messages ADD COLUMN message_id TEXT');
    await db.execute('ALTER TABLE messages ADD COLUMN in_reply_to TEXT');
    await db.execute(
      "ALTER TABLE messages ADD COLUMN references_text TEXT NOT NULL DEFAULT ''",
    );
  }

  Future<void> _upgradeToV6(Database db) async {
    await db.execute(
      "ALTER TABLE messages ADD COLUMN headers_json TEXT NOT NULL DEFAULT '{}'",
    );
  }

  Future<void> _createPhase6Tables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS offline_queue (
        id TEXT PRIMARY KEY,
        account_id TEXT NOT NULL,
        mailbox_path TEXT NOT NULL,
        message_key TEXT NOT NULL,
        sequence_id INTEGER NOT NULL,
        uid INTEGER,
        action_type TEXT NOT NULL,
        target_mailbox_path TEXT,
        status TEXT NOT NULL,
        retry_count INTEGER NOT NULL DEFAULT 0,
        next_retry_at_ms INTEGER,
        created_at_ms INTEGER NOT NULL,
        updated_at_ms INTEGER NOT NULL,
        error_message TEXT,
        conflict_note TEXT,
        FOREIGN KEY (account_id) REFERENCES accounts(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_offline_queue_account_status
      ON offline_queue (account_id, status, next_retry_at_ms)
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS message_bodies (
        account_id TEXT NOT NULL,
        mailbox_path TEXT NOT NULL,
        message_key TEXT NOT NULL,
        plain_text_body TEXT,
        html_body TEXT,
        attachments_json TEXT NOT NULL DEFAULT '[]',
        cached_at_ms INTEGER NOT NULL,
        PRIMARY KEY (account_id, mailbox_path, message_key),
        FOREIGN KEY (account_id) REFERENCES accounts(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_preferences (
        account_id TEXT PRIMARY KEY,
        payload_json TEXT NOT NULL,
        FOREIGN KEY (account_id) REFERENCES accounts(id) ON DELETE CASCADE
      )
    ''');
  }

  Future<void> close() async {
    final db = _db;
    _db = null;
    if (db != null && db.isOpen) {
      await db.close();
    }
  }
}
