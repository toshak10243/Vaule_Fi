import 'dart:io';

import 'package:sqlite3/sqlite3.dart' as raw_sqlite;

import '../../../core/finance/clock.dart';
import '../../../core/finance/money.dart';
import '../../../core/storage/database_key_manager.dart';
import '../../../core/storage/encrypted_storage_errors.dart';
import '../../security/data/locked_access_guard.dart';
import '../domain/budget_goal_models.dart';

class EncryptedBudgetGoalStore {
  EncryptedBudgetGoalStore._(this._db, this.cipherVersion, this._guard);

  final raw_sqlite.Database _db;
  final String cipherVersion;
  final LockedAccessGuard? _guard;
  bool _closed = false;

  static EncryptedBudgetGoalStore open({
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
      db.execute('PRAGMA foreign_keys = ON;');
      _migrate(db);
      return EncryptedBudgetGoalStore._(db, cipherVersion, guard);
    } on EncryptedStorageException {
      db.close();
      rethrow;
    } on raw_sqlite.SqliteException {
      db.close();
      throw const EncryptedStorageException(
        EncryptedStorageErrorCode.decryptionFailed,
        'Unable to decrypt budgets database with the provided key.',
      );
    }
  }

  static void _migrate(raw_sqlite.Database db) {
    db.execute('''
      CREATE TABLE IF NOT EXISTS monthly_budgets (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        year INTEGER NOT NULL,
        month INTEGER NOT NULL,
        category_id TEXT,
        limit_minor_units INTEGER NOT NULL CHECK (limit_minor_units >= 0),
        warning_threshold_bps INTEGER NOT NULL DEFAULT 8000,
        is_archived INTEGER NOT NULL DEFAULT 0
      );
      CREATE TABLE IF NOT EXISTS savings_goals (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        name TEXT NOT NULL,
        target_minor_units INTEGER NOT NULL CHECK (target_minor_units > 0),
        target_date TEXT,
        is_archived INTEGER NOT NULL DEFAULT 0
      );
      CREATE TABLE IF NOT EXISTS goal_contributions (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        goal_id TEXT NOT NULL,
        amount_minor_units INTEGER NOT NULL CHECK (amount_minor_units > 0),
        contribution_date TEXT NOT NULL,
        linked_transfer_id TEXT
      );
    ''');
  }

  void close() {
    if (!_closed) {
      _closed = true;
      _db.close();
    }
  }

  void saveBudget(MonthlyBudget b) {
    _guard?.requireUnlocked();
    _db.execute(
      'INSERT INTO monthly_budgets (id, user_id, year, month, category_id, limit_minor_units, warning_threshold_bps, is_archived) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?) '
      'ON CONFLICT(id) DO UPDATE SET year=excluded.year, month=excluded.month, '
      'category_id=excluded.category_id, limit_minor_units=excluded.limit_minor_units, '
      'warning_threshold_bps=excluded.warning_threshold_bps, is_archived=excluded.is_archived '
      'WHERE user_id=excluded.user_id;',
      [
        b.id,
        b.userId,
        b.year,
        b.month,
        b.categoryId,
        b.limitAmount.minorUnits,
        b.warningThresholdBps,
        b.isArchived ? 1 : 0,
      ],
    );
  }

  List<MonthlyBudget> listBudgets(String userId) {
    _guard?.requireUnlocked();
    final rows = _db.select(
      'SELECT * FROM monthly_budgets WHERE user_id = ? ORDER BY year DESC, month DESC, id;',
      [userId],
    );
    return rows
        .map(
          (r) => MonthlyBudget(
            id: r['id'] as String,
            userId: r['user_id'] as String,
            year: r['year'] as int,
            month: r['month'] as int,
            categoryId: r['category_id'] as String?,
            limitAmount: Money.fromMinor(r['limit_minor_units'] as int),
            warningThresholdBps: r['warning_threshold_bps'] as int,
            isArchived: (r['is_archived'] as int) != 0,
          ),
        )
        .toList(growable: false);
  }

  void saveGoal(SavingsGoal g) {
    _guard?.requireUnlocked();
    _db.execute(
      'INSERT INTO savings_goals (id, user_id, name, target_minor_units, target_date, is_archived) '
      'VALUES (?, ?, ?, ?, ?, ?) '
      'ON CONFLICT(id) DO UPDATE SET name=excluded.name, target_minor_units=excluded.target_minor_units, '
      'target_date=excluded.target_date, is_archived=excluded.is_archived '
      'WHERE user_id=excluded.user_id;',
      [
        g.id,
        g.userId,
        g.name,
        g.targetAmount.minorUnits,
        g.targetDate?.toIsoString(),
        g.isArchived ? 1 : 0,
      ],
    );
  }

  List<SavingsGoal> listGoals(String userId) {
    _guard?.requireUnlocked();
    final rows = _db.select(
      'SELECT * FROM savings_goals WHERE user_id = ? ORDER BY name;',
      [userId],
    );
    return rows
        .map(
          (r) => SavingsGoal(
            id: r['id'] as String,
            userId: r['user_id'] as String,
            name: r['name'] as String,
            targetAmount: Money.fromMinor(r['target_minor_units'] as int),
            targetDate: r['target_date'] == null
                ? null
                : _parseDate(r['target_date'] as String),
            isArchived: (r['is_archived'] as int) != 0,
          ),
        )
        .toList(growable: false);
  }

  void addContribution(GoalContribution c) {
    _guard?.requireUnlocked();
    _db.execute(
      'INSERT OR IGNORE INTO goal_contributions (id, user_id, goal_id, amount_minor_units, contribution_date, linked_transfer_id) '
      'VALUES (?, ?, ?, ?, ?, ?);',
      [
        c.id,
        c.userId,
        c.goalId,
        c.amount.minorUnits,
        c.date.toIsoString(),
        c.linkedTransferId,
      ],
    );
  }

  List<GoalContribution> listContributions(String userId, String goalId) {
    _guard?.requireUnlocked();
    final rows = _db.select(
      'SELECT * FROM goal_contributions WHERE user_id = ? AND goal_id = ? ORDER BY contribution_date DESC, id;',
      [userId, goalId],
    );
    return rows
        .map(
          (r) => GoalContribution(
            id: r['id'] as String,
            userId: r['user_id'] as String,
            goalId: r['goal_id'] as String,
            amount: Money.fromMinor(r['amount_minor_units'] as int),
            date: _parseDate(r['contribution_date'] as String),
            linkedTransferId: r['linked_transfer_id'] as String?,
          ),
        )
        .toList(growable: false);
  }

  static LocalDate _parseDate(String iso) {
    final p = iso.split('-');
    return LocalDate(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
  }
}
