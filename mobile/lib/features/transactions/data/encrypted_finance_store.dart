import 'dart:io';

import 'package:sqlite3/sqlite3.dart' as raw_sqlite;

import '../../../core/finance/clock.dart';
import '../../../core/finance/currency.dart';
import '../../../core/finance/money.dart';
import '../../../core/storage/database_key_manager.dart';
import '../../../core/storage/encrypted_storage_errors.dart';
import '../domain/finance_models.dart';
import 'finance_repository.dart';

/// SQLCipher-encrypted local repository for accounts, categories, and transactions.
///
/// Mirrors the fail-closed key validation and `PRAGMA key = "x'...'"` pre-flight
/// established in `EncryptedProbeDatabase`. Uses exact integer minor units (`paise`).
/// Does NOT modify `EncryptedProbeDatabase`.
class EncryptedFinanceStore implements FinanceRepository {
  EncryptedFinanceStore._(this._db, this.cipherVersion);

  final raw_sqlite.Database _db;
  final String cipherVersion;
  bool _closed = false;

  static EncryptedFinanceStore open({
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
      db.execute('PRAGMA foreign_keys = ON;');
      _migrate(db);
      return EncryptedFinanceStore._(db, cipherVersion);
    } on EncryptedStorageException {
      db.close();
      rethrow;
    } on raw_sqlite.SqliteException {
      db.close();
      throw const EncryptedStorageException(
        EncryptedStorageErrorCode.decryptionFailed,
        'Unable to decrypt finance database with the provided key.',
      );
    }
  }

  static void _migrate(raw_sqlite.Database db) {
    db.execute('''
      CREATE TABLE IF NOT EXISTS finance_accounts (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        name TEXT NOT NULL,
        type TEXT NOT NULL,
        currency TEXT NOT NULL,
        opening_minor_units INTEGER NOT NULL,
        is_archived INTEGER NOT NULL DEFAULT 0
      );
      CREATE TABLE IF NOT EXISTS finance_categories (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        name TEXT NOT NULL,
        kind TEXT NOT NULL
      );
      CREATE TABLE IF NOT EXISTS finance_transactions (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        account_id TEXT NOT NULL,
        destination_account_id TEXT,
        category_id TEXT NOT NULL,
        kind TEXT NOT NULL,
        channel TEXT NOT NULL,
        currency TEXT NOT NULL,
        amount_minor_units INTEGER NOT NULL CHECK (amount_minor_units > 0),
        tx_date TEXT NOT NULL,
        remarks TEXT NOT NULL DEFAULT ''
      );
    ''');
    // Safe additive migration for existing encrypted databases without is_archived.
    try {
      db.execute(
        'ALTER TABLE finance_accounts ADD COLUMN is_archived INTEGER NOT NULL DEFAULT 0;',
      );
    } on raw_sqlite.SqliteException {
      // Column already exists.
    }
  }

  void close() {
    if (!_closed) {
      _closed = true;
      _db.close();
    }
  }

  @override
  List<FinanceAccount> listAccounts(String userId) {
    final rows = _db.select(
      'SELECT id, user_id, name, type, currency, opening_minor_units, is_archived '
      'FROM finance_accounts WHERE user_id = ? ORDER BY name;',
      [userId],
    );
    return rows
        .map(
          (r) => FinanceAccount(
            id: r['id'] as String,
            userId: r['user_id'] as String,
            name: r['name'] as String,
            type: FinanceAccountType.values.byName(r['type'] as String),
            openingBalance: Money.fromMinor(
              r['opening_minor_units'] as int,
              currency: _parseCurrency(r['currency'] as String),
            ),
            isArchived: (r['is_archived'] as int? ?? 0) != 0,
          ),
        )
        .toList(growable: false);
  }

  @override
  void saveAccount(FinanceAccount account) {
    _db.execute(
      'INSERT INTO finance_accounts (id, user_id, name, type, currency, opening_minor_units, is_archived) '
      'VALUES (?, ?, ?, ?, ?, ?, ?) '
      'ON CONFLICT(id) DO UPDATE SET name=excluded.name, type=excluded.type, '
      'opening_minor_units=excluded.opening_minor_units, is_archived=excluded.is_archived '
      'WHERE user_id=excluded.user_id;',
      [
        account.id,
        account.userId,
        account.name,
        account.type.name,
        account.openingBalance.currency.code,
        account.openingBalance.minorUnits,
        account.isArchived ? 1 : 0,
      ],
    );
  }

  @override
  List<FinanceCategory> listCategories(String userId) {
    final rows = _db.select(
      'SELECT id, user_id, name, kind FROM finance_categories WHERE user_id = ? ORDER BY name;',
      [userId],
    );
    return rows
        .map(
          (r) => FinanceCategory(
            id: r['id'] as String,
            userId: r['user_id'] as String,
            name: r['name'] as String,
            kind: TransactionKind.values.byName(r['kind'] as String),
          ),
        )
        .toList(growable: false);
  }

  @override
  void saveCategory(FinanceCategory category) {
    _db.execute(
      'INSERT INTO finance_categories (id, user_id, name, kind) VALUES (?, ?, ?, ?) '
      'ON CONFLICT(id) DO UPDATE SET name=excluded.name, kind=excluded.kind '
      'WHERE user_id=excluded.user_id;',
      [category.id, category.userId, category.name, category.kind.name],
    );
  }

  @override
  List<FinanceTransaction> listTransactions(
    String userId, {
    TransactionKind? kind,
    PaymentChannel? channel,
    DateRange? range,
  }) {
    final where = <String>['user_id = ?'];
    final args = <Object?>[userId];
    if (kind != null) {
      where.add('kind = ?');
      args.add(kind.name);
    }
    if (channel != null) {
      where.add('channel = ?');
      args.add(channel.name);
    }
    if (range != null) {
      where.add('tx_date >= ? AND tx_date < ?');
      args.add(range.startInclusive.toIsoString());
      args.add(range.endExclusive.toIsoString());
    }
    final rows = _db.select(
      'SELECT id, user_id, account_id, destination_account_id, category_id, kind, '
      'channel, currency, amount_minor_units, tx_date, remarks '
      'FROM finance_transactions WHERE ${where.join(' AND ')} ORDER BY tx_date DESC, id;',
      args,
    );
    return rows
        .map(
          (r) => FinanceTransaction(
            id: r['id'] as String,
            userId: r['user_id'] as String,
            accountId: r['account_id'] as String,
            destinationAccountId: r['destination_account_id'] as String?,
            categoryId: r['category_id'] as String,
            kind: TransactionKind.values.byName(r['kind'] as String),
            channel: PaymentChannel.values.byName(r['channel'] as String),
            amount: Money.fromMinor(
              r['amount_minor_units'] as int,
              currency: _parseCurrency(r['currency'] as String),
            ),
            date: _parseDate(r['tx_date'] as String),
            remarks: r['remarks'] as String,
          ),
        )
        .toList(growable: false);
  }

  @override
  void saveTransaction(FinanceTransaction tx) {
    if (tx.amount.minorUnits <= 0) {
      throw ArgumentError('Transaction amount must be positive.');
    }
    if (tx.kind == TransactionKind.transfer &&
        (tx.destinationAccountId == null ||
            tx.destinationAccountId == tx.accountId)) {
      throw ArgumentError('Transfer requires a distinct destination account.');
    }
    _db.execute('BEGIN IMMEDIATE;');
    try {
      if (tx.kind == TransactionKind.transfer &&
          tx.destinationAccountId != null) {
        final destRows = _db.select(
          'SELECT type FROM finance_accounts WHERE id = ? AND user_id = ?;',
          [tx.destinationAccountId, tx.userId],
        );
        if (destRows.isNotEmpty &&
            destRows.first['type'] ==
                FinanceAccountType.creditCardLiability.name) {
          final currentBal = calculateAccountBalance(
            tx.userId,
            tx.destinationAccountId!,
          );
          final priorRows = _db.select(
            'SELECT amount_minor_units, kind, destination_account_id '
            'FROM finance_transactions WHERE id = ? AND user_id = ?;',
            [tx.id, tx.userId],
          );
          var effectiveMinor = currentBal.minorUnits;
          if (priorRows.isNotEmpty) {
            final p = priorRows.first;
            if (p['kind'] == TransactionKind.transfer.name &&
                p['destination_account_id'] == tx.destinationAccountId) {
              effectiveMinor -= p['amount_minor_units'] as int;
            }
          }
          if (effectiveMinor + tx.amount.minorUnits > 0) {
            throw ArgumentError(
              'Repayment exceeds outstanding credit-card liability.',
            );
          }
        }
      }
      if (tx.kind == TransactionKind.expense) {
        final accRows = _db.select(
          'SELECT type FROM finance_accounts WHERE id = ? AND user_id = ?;',
          [tx.accountId, tx.userId],
        );
        if (accRows.isNotEmpty &&
            accRows.first['type'] ==
                FinanceAccountType.creditCardLiability.name) {
          final priorRows = _db.select(
            'SELECT amount_minor_units, kind, account_id '
            'FROM finance_transactions WHERE id = ? AND user_id = ?;',
            [tx.id, tx.userId],
          );
          if (priorRows.isNotEmpty &&
              priorRows.first['kind'] == TransactionKind.expense.name &&
              priorRows.first['account_id'] == tx.accountId) {
            final oldAmount = priorRows.first['amount_minor_units'] as int;
            final currentBal = calculateAccountBalance(tx.userId, tx.accountId);
            if (currentBal.minorUnits + oldAmount - tx.amount.minorUnits > 0) {
              throw ArgumentError(
                'Cannot reduce credit-card purchase below already repaid amount.',
              );
            }
          }
        }
      }
      _db.execute(
        'INSERT INTO finance_transactions '
        '(id, user_id, account_id, destination_account_id, category_id, kind, '
        'channel, currency, amount_minor_units, tx_date, remarks) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?) '
        'ON CONFLICT(id) DO UPDATE SET account_id=excluded.account_id, '
        'destination_account_id=excluded.destination_account_id, '
        'category_id=excluded.category_id, kind=excluded.kind, '
        'channel=excluded.channel, currency=excluded.currency, '
        'amount_minor_units=excluded.amount_minor_units, tx_date=excluded.tx_date, '
        'remarks=excluded.remarks WHERE user_id=excluded.user_id;',
        [
          tx.id,
          tx.userId,
          tx.accountId,
          tx.destinationAccountId,
          tx.categoryId,
          tx.kind.name,
          tx.channel.name,
          tx.amount.currency.code,
          tx.amount.minorUnits,
          tx.date.toIsoString(),
          tx.remarks,
        ],
      );
      _db.execute('COMMIT;');
    } catch (_) {
      _db.execute('ROLLBACK;');
      rethrow;
    }
  }

  @override
  void deleteTransaction(String userId, String txId) {
    _db.execute('BEGIN IMMEDIATE;');
    try {
      final rows = _db.select(
        'SELECT account_id, destination_account_id, kind, amount_minor_units '
        'FROM finance_transactions WHERE id = ? AND user_id = ?;',
        [txId, userId],
      );
      if (rows.isNotEmpty) {
        final r = rows.first;
        if (r['kind'] == TransactionKind.expense.name) {
          final accId = r['account_id'] as String;
          final accRows = _db.select(
            'SELECT type FROM finance_accounts WHERE id = ? AND user_id = ?;',
            [accId, userId],
          );
          if (accRows.isNotEmpty &&
              accRows.first['type'] ==
                  FinanceAccountType.creditCardLiability.name) {
            final currentBal = calculateAccountBalance(userId, accId);
            final removedAmount = r['amount_minor_units'] as int;
            if (currentBal.minorUnits + removedAmount > 0) {
              throw StateError(
                'Cannot delete credit-card purchase that would leave a positive liability balance.',
              );
            }
          }
        }
      }
      _db.execute(
        'DELETE FROM finance_transactions WHERE id = ? AND user_id = ?;',
        [txId, userId],
      );
      _db.execute('COMMIT;');
    } catch (_) {
      _db.execute('ROLLBACK;');
      rethrow;
    }
  }

  @override
  Money calculateAccountBalance(String userId, String accountId) {
    final accRows = _db.select(
      'SELECT opening_minor_units, currency FROM finance_accounts WHERE id = ? AND user_id = ?;',
      [accountId, userId],
    );
    if (accRows.isEmpty) {
      throw StateError('Account not found for user.');
    }
    final currency = _parseCurrency(accRows.first['currency'] as String);
    var balance = Money.fromMinor(
      accRows.first['opening_minor_units'] as int,
      currency: currency,
    );
    for (final tx in listTransactions(userId)) {
      if (tx.kind == TransactionKind.income && tx.accountId == accountId) {
        balance = balance + tx.amount;
      } else if (tx.kind == TransactionKind.expense &&
          tx.accountId == accountId) {
        balance = balance - tx.amount;
      } else if (tx.kind == TransactionKind.transfer) {
        if (tx.accountId == accountId) {
          balance = balance - tx.amount;
        } else if (tx.destinationAccountId == accountId) {
          balance = balance + tx.amount;
        }
      }
    }
    return balance;
  }

  @override
  Money calculateTotalIncome(String userId, {DateRange? range}) {
    var total = Money.zero();
    for (final tx in listTransactions(
      userId,
      kind: TransactionKind.income,
      range: range,
    )) {
      total = total + tx.amount;
    }
    return total;
  }

  @override
  Money calculateTotalExpense(String userId, {DateRange? range}) {
    var total = Money.zero();
    for (final tx in listTransactions(
      userId,
      kind: TransactionKind.expense,
      range: range,
    )) {
      total = total + tx.amount;
    }
    return total;
  }

  static LocalDate _parseDate(String iso) {
    final parts = iso.split('-');
    return LocalDate(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
    );
  }

  static Currency _parseCurrency(String code) => Currency.inr;
}
