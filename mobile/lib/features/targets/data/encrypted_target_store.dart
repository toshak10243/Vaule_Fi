import 'dart:io';

import 'package:sqlite3/sqlite3.dart' as raw_sqlite;

import '../../../core/finance/currency.dart';
import '../../../core/finance/money.dart';
import '../../../core/storage/database_key_manager.dart';
import '../../../core/storage/encrypted_storage_errors.dart';
import '../domain/monthly_target_models.dart';
import 'target_repository.dart';

/// SQLCipher-encrypted local repository for monthly income targets.
/// Does NOT create a duplicate transaction table.
class EncryptedTargetStore implements TargetRepository {
  EncryptedTargetStore._(this._db, this.cipherVersion);

  final raw_sqlite.Database _db;
  final String cipherVersion;
  bool _closed = false;

  static EncryptedTargetStore open({
    required File file,
    required String? keyHex,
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
      db.execute('''
        CREATE TABLE IF NOT EXISTS monthly_income_targets (
          user_id TEXT NOT NULL,
          currency TEXT NOT NULL,
          year INTEGER NOT NULL,
          month INTEGER NOT NULL CHECK (month BETWEEN 1 AND 12),
          target_minor_units INTEGER NOT NULL CHECK (target_minor_units >= 0),
          PRIMARY KEY (user_id, currency, year, month)
        );
      ''');
      return EncryptedTargetStore._(db, cipherVersion);
    } on EncryptedStorageException {
      db.close();
      rethrow;
    } on raw_sqlite.SqliteException {
      db.close();
      throw const EncryptedStorageException(
        EncryptedStorageErrorCode.decryptionFailed,
        'Unable to decrypt target database with the provided key.',
      );
    }
  }

  void close() {
    if (!_closed) {
      _closed = true;
      _db.close();
    }
  }

  @override
  void saveTarget(MonthlyIncomeTarget target) {
    if (target.targetAmount.minorUnits < 0) {
      throw ArgumentError('Target amount cannot be negative.');
    }
    _db.execute(
      'INSERT INTO monthly_income_targets (user_id, currency, year, month, target_minor_units) '
      'VALUES (?, ?, ?, ?, ?) '
      'ON CONFLICT(user_id, currency, year, month) DO UPDATE SET '
      'target_minor_units=excluded.target_minor_units;',
      [
        target.userId,
        target.targetAmount.currency.code,
        target.year,
        target.month,
        target.targetAmount.minorUnits,
      ],
    );
  }

  @override
  MonthlyIncomeTarget? getTarget(String userId, int year, int month) {
    final rows = _db.select(
      'SELECT user_id, currency, year, month, target_minor_units '
      'FROM monthly_income_targets WHERE user_id = ? AND year = ? AND month = ? LIMIT 1;',
      [userId, year, month],
    );
    if (rows.isEmpty) return null;
    final r = rows.first;
    return MonthlyIncomeTarget(
      userId: r['user_id'] as String,
      year: r['year'] as int,
      month: r['month'] as int,
      targetAmount: Money.fromMinor(
        r['target_minor_units'] as int,
        currency: Currency.inr,
      ),
    );
  }

  @override
  List<MonthlyIncomeTarget> listTargets(String userId) {
    final rows = _db.select(
      'SELECT user_id, currency, year, month, target_minor_units '
      'FROM monthly_income_targets WHERE user_id = ? ORDER BY year DESC, month DESC;',
      [userId],
    );
    return rows
        .map(
          (r) => MonthlyIncomeTarget(
            userId: r['user_id'] as String,
            year: r['year'] as int,
            month: r['month'] as int,
            targetAmount: Money.fromMinor(
              r['target_minor_units'] as int,
              currency: Currency.inr,
            ),
          ),
        )
        .toList(growable: false);
  }
}
