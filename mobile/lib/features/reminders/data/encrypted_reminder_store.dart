import 'dart:io';

import 'package:sqlite3/sqlite3.dart' as raw_sqlite;

import '../../../core/finance/clock.dart';
import '../../../core/storage/database_key_manager.dart';
import '../../../core/storage/encrypted_storage_errors.dart';
import '../../security/data/locked_access_guard.dart';
import '../domain/reminder_models.dart';

class EncryptedReminderStore {
  EncryptedReminderStore._(this._db, this.cipherVersion, this._guard);

  final raw_sqlite.Database _db;
  final String cipherVersion;
  final LockedAccessGuard? _guard;
  bool _closed = false;

  static EncryptedReminderStore open({
    required File file,
    required String? keyHex,
    LockedAccessGuard? guard,
  }) {
    if (file.path.trim().isEmpty) {
      throw const EncryptedStorageException(
        EncryptedStorageErrorCode.invalidDatabasePath,
        'Database file path must not be empty.',
      );
    }
    final validKey = DatabaseKeyManager.validateKeyHex(keyHex);
    final db = raw_sqlite.sqlite3.open(file.path);
    try {
      final versionRows = db.select('PRAGMA cipher_version;');
      final cipherVersion = versionRows.isEmpty
          ? null
          : versionRows.first.values.first?.toString();
      if (cipherVersion == null || cipherVersion.isEmpty) {
        throw const EncryptedStorageException(
          EncryptedStorageErrorCode.cipherUnavailable,
          'Native SQLite encryption cipher is not available.',
        );
      }
      db.execute("PRAGMA key = \"x'$validKey'\";");
      db.select('SELECT count(*) FROM sqlite_master;');
      _migrate(db);
      return EncryptedReminderStore._(db, cipherVersion, guard);
    } on EncryptedStorageException {
      db.close();
      rethrow;
    } on raw_sqlite.SqliteException {
      db.close();
      throw const EncryptedStorageException(
        EncryptedStorageErrorCode.decryptionFailed,
        'Unable to decrypt reminders database with the provided key.',
      );
    }
  }

  static void _migrate(raw_sqlite.Database db) {
    db.execute('''
      CREATE TABLE IF NOT EXISTS reminders (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        title TEXT NOT NULL,
        due_date TEXT NOT NULL,
        due_minute_of_day INTEGER NOT NULL,
        linked_pending_payment_id TEXT,
        linked_recurring_rule_id TEXT,
        show_sensitive_amount INTEGER NOT NULL DEFAULT 0,
        status TEXT NOT NULL
      );
    ''');
  }

  void close() {
    if (!_closed) {
      _closed = true;
      _db.close();
    }
  }

  void save(ReminderItem r) {
    _guard?.requireUnlocked();
    _db.execute(
      'INSERT INTO reminders (id, user_id, title, due_date, due_minute_of_day, linked_pending_payment_id, linked_recurring_rule_id, show_sensitive_amount, status) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?) '
      'ON CONFLICT(id) DO UPDATE SET title=excluded.title, due_date=excluded.due_date, '
      'due_minute_of_day=excluded.due_minute_of_day, linked_pending_payment_id=excluded.linked_pending_payment_id, '
      'linked_recurring_rule_id=excluded.linked_recurring_rule_id, show_sensitive_amount=excluded.show_sensitive_amount, '
      'status=excluded.status WHERE user_id=excluded.user_id;',
      [
        r.id,
        r.userId,
        r.title,
        r.dueDate.toIsoString(),
        r.dueMinuteOfDay,
        r.linkedPendingPaymentId,
        r.linkedRecurringRuleId,
        r.showSensitiveAmount ? 1 : 0,
        r.status.name,
      ],
    );
  }

  List<ReminderItem> list(String userId) {
    _guard?.requireUnlocked();
    final rows = _db.select(
      'SELECT * FROM reminders WHERE user_id = ? ORDER BY due_date, due_minute_of_day;',
      [userId],
    );
    return rows
        .map(
          (r) => ReminderItem(
            id: r['id'] as String,
            userId: r['user_id'] as String,
            title: r['title'] as String,
            dueDate: _parseDate(r['due_date'] as String),
            dueMinuteOfDay: r['due_minute_of_day'] as int,
            linkedPendingPaymentId: r['linked_pending_payment_id'] as String?,
            linkedRecurringRuleId: r['linked_recurring_rule_id'] as String?,
            showSensitiveAmount: (r['show_sensitive_amount'] as int) != 0,
            status: ReminderStatus.values.byName(r['status'] as String),
          ),
        )
        .toList(growable: false);
  }

  void delete(String userId, String id) {
    _guard?.requireUnlocked();
    _db.execute('DELETE FROM reminders WHERE id = ? AND user_id = ?;', [
      id,
      userId,
    ]);
  }

  static LocalDate _parseDate(String iso) {
    final p = iso.split('-');
    return LocalDate(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
  }
}
