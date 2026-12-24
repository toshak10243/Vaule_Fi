import 'dart:io';

import 'package:sqlite3/sqlite3.dart' as raw_sqlite;

import '../../../core/finance/clock.dart';
import '../../../core/finance/money.dart';
import '../../../core/storage/database_key_manager.dart';
import '../../../core/storage/encrypted_storage_errors.dart';
import '../../security/data/locked_access_guard.dart';
import '../../transactions/domain/finance_models.dart';
import '../domain/recurring_transaction_models.dart';

class EncryptedRecurringTransactionStore {
  EncryptedRecurringTransactionStore._(
    this._db,
    this.cipherVersion,
    this._guard,
  );

  final raw_sqlite.Database _db;
  final String cipherVersion;
  final LockedAccessGuard? _guard;
  bool _closed = false;

  static EncryptedRecurringTransactionStore open({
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
      return EncryptedRecurringTransactionStore._(db, cipherVersion, guard);
    } on EncryptedStorageException {
      db.close();
      rethrow;
    } on raw_sqlite.SqliteException {
      db.close();
      throw const EncryptedStorageException(
        EncryptedStorageErrorCode.decryptionFailed,
        'Unable to decrypt recurring transactions database with the provided key.',
      );
    }
  }

  static void _migrate(raw_sqlite.Database db) {
    db.execute('''
      CREATE TABLE IF NOT EXISTS recurring_rules (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        account_id TEXT NOT NULL,
        category_id TEXT NOT NULL,
        kind TEXT NOT NULL,
        channel TEXT NOT NULL,
        amount_minor_units INTEGER NOT NULL CHECK (amount_minor_units > 0),
        frequency TEXT NOT NULL,
        start_date TEXT NOT NULL,
        end_date TEXT,
        remarks TEXT NOT NULL DEFAULT '',
        is_paused INTEGER NOT NULL DEFAULT 0,
        is_archived INTEGER NOT NULL DEFAULT 0
      );
    ''');
  }

  void close() {
    if (!_closed) {
      _closed = true;
      _db.close();
    }
  }

  void saveRule(RecurringRule r) {
    _guard?.requireUnlocked();
    _db.execute(
      'INSERT INTO recurring_rules (id, user_id, account_id, category_id, kind, channel, amount_minor_units, frequency, start_date, end_date, remarks, is_paused, is_archived) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?) '
      'ON CONFLICT(id) DO UPDATE SET account_id=excluded.account_id, category_id=excluded.category_id, '
      'kind=excluded.kind, channel=excluded.channel, amount_minor_units=excluded.amount_minor_units, '
      'frequency=excluded.frequency, start_date=excluded.start_date, end_date=excluded.end_date, '
      'remarks=excluded.remarks, is_paused=excluded.is_paused, is_archived=excluded.is_archived '
      'WHERE user_id=excluded.user_id;',
      [
        r.id,
        r.userId,
        r.accountId,
        r.categoryId,
        r.kind.name,
        r.channel.name,
        r.amount.minorUnits,
        r.frequency.name,
        r.startDate.toIsoString(),
        r.endDate?.toIsoString(),
        r.remarks,
        r.isPaused ? 1 : 0,
        r.isArchived ? 1 : 0,
      ],
    );
  }

  List<RecurringRule> listRules(String userId) {
    _guard?.requireUnlocked();
    final rows = _db.select(
      'SELECT * FROM recurring_rules WHERE user_id = ? ORDER BY start_date, id;',
      [userId],
    );
    return rows
        .map(
          (r) => RecurringRule(
            id: r['id'] as String,
            userId: r['user_id'] as String,
            accountId: r['account_id'] as String,
            categoryId: r['category_id'] as String,
            kind: TransactionKind.values.byName(r['kind'] as String),
            channel: PaymentChannel.values.byName(r['channel'] as String),
            amount: Money.fromMinor(r['amount_minor_units'] as int),
            frequency: RecurrenceFrequency.values.byName(
              r['frequency'] as String,
            ),
            startDate: _parseDate(r['start_date'] as String),
            endDate: r['end_date'] == null
                ? null
                : _parseDate(r['end_date'] as String),
            remarks: r['remarks'] as String,
            isPaused: (r['is_paused'] as int) != 0,
            isArchived: (r['is_archived'] as int) != 0,
          ),
        )
        .toList(growable: false);
  }

  static LocalDate _parseDate(String iso) {
    final p = iso.split('-');
    return LocalDate(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
  }
}
