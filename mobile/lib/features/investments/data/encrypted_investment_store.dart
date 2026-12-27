import 'dart:io';

import 'package:sqlite3/sqlite3.dart' as raw_sqlite;

import '../../../core/finance/money.dart';
import '../../../core/storage/database_key_manager.dart';
import '../../../core/storage/encrypted_storage_errors.dart';
import '../../security/data/locked_access_guard.dart';
import '../domain/investment_models.dart';

class EncryptedInvestmentStore {
  EncryptedInvestmentStore._(this._db, this.cipherVersion, this._guard);

  final raw_sqlite.Database _db;
  final String cipherVersion;
  final LockedAccessGuard? _guard;
  bool _closed = false;

  static EncryptedInvestmentStore open({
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
      return EncryptedInvestmentStore._(db, cipherVersion, guard);
    } on EncryptedStorageException {
      db.close();
      rethrow;
    } on raw_sqlite.SqliteException {
      db.close();
      throw const EncryptedStorageException(
        EncryptedStorageErrorCode.decryptionFailed,
        'Unable to decrypt investments database with the provided key.',
      );
    }
  }

  static void _migrate(raw_sqlite.Database db) {
    db.execute('''
      CREATE TABLE IF NOT EXISTS investments (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        name TEXT NOT NULL,
        category TEXT NOT NULL,
        quantity INTEGER NOT NULL CHECK (quantity >= 0),
        cost_basis_minor_units INTEGER NOT NULL CHECK (cost_basis_minor_units >= 0),
        manual_current_value_minor_units INTEGER NOT NULL CHECK (manual_current_value_minor_units >= 0)
      );
    ''');
  }

  void close() {
    if (!_closed) {
      _closed = true;
      _db.close();
    }
  }

  void create(InvestmentHolding holding) {
    _guard?.requireUnlocked();
    _db.execute(
      'INSERT INTO investments (id, user_id, name, category, quantity, cost_basis_minor_units, manual_current_value_minor_units) '
      'VALUES (?, ?, ?, ?, ?, ?, ?) '
      'ON CONFLICT(id) DO UPDATE SET name=excluded.name, category=excluded.category, '
      'quantity=excluded.quantity, cost_basis_minor_units=excluded.cost_basis_minor_units, '
      'manual_current_value_minor_units=excluded.manual_current_value_minor_units '
      'WHERE user_id=excluded.user_id;',
      [
        holding.id,
        holding.userId,
        holding.name,
        holding.category.name,
        holding.quantity,
        holding.costBasis.minorUnits,
        holding.manualCurrentValue.minorUnits,
      ],
    );
  }

  List<InvestmentHolding> list(String userId) {
    _guard?.requireUnlocked();
    final rows = _db.select(
      'SELECT * FROM investments WHERE user_id = ? ORDER BY name, id;',
      [userId],
    );
    return rows
        .map(
          (r) => InvestmentHolding(
            id: r['id'] as String,
            userId: r['user_id'] as String,
            name: r['name'] as String,
            category: InvestmentCategory.values.byName(r['category'] as String),
            quantity: r['quantity'] as int,
            costBasis: Money.fromMinor(r['cost_basis_minor_units'] as int),
            manualCurrentValue: Money.fromMinor(
              r['manual_current_value_minor_units'] as int,
            ),
          ),
        )
        .toList(growable: false);
  }

  void update(InvestmentHolding holding) {
    _guard?.requireUnlocked();
    _db.execute(
      'UPDATE investments SET name = ?, category = ?, quantity = ?, '
      'cost_basis_minor_units = ?, manual_current_value_minor_units = ? '
      'WHERE id = ? AND user_id = ?;',
      [
        holding.name,
        holding.category.name,
        holding.quantity,
        holding.costBasis.minorUnits,
        holding.manualCurrentValue.minorUnits,
        holding.id,
        holding.userId,
      ],
    );
  }

  void delete(String userId, String id) {
    _guard?.requireUnlocked();
    _db.execute('DELETE FROM investments WHERE id = ? AND user_id = ?;', [
      id,
      userId,
    ]);
  }
}
