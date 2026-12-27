import 'dart:io';

import 'package:sqlite3/sqlite3.dart' as raw_sqlite;

import '../../../core/finance/clock.dart';
import '../../../core/finance/money.dart';
import '../../../core/storage/database_key_manager.dart';
import '../../../core/storage/encrypted_storage_errors.dart';
import '../../security/data/locked_access_guard.dart';
import '../domain/emi_models.dart';

class EncryptedEmiStore {
  EncryptedEmiStore._(this._db, this.cipherVersion, this._guard);

  final raw_sqlite.Database _db;
  final String cipherVersion;
  final LockedAccessGuard? _guard;
  bool _closed = false;

  static EncryptedEmiStore open({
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
      return EncryptedEmiStore._(db, cipherVersion, guard);
    } on EncryptedStorageException {
      db.close();
      rethrow;
    } on raw_sqlite.SqliteException {
      db.close();
      throw const EncryptedStorageException(
        EncryptedStorageErrorCode.decryptionFailed,
        'Unable to decrypt EMI database with the provided key.',
      );
    }
  }

  static void _migrate(raw_sqlite.Database db) {
    db.execute('''
      CREATE TABLE IF NOT EXISTS emi_installments (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        loan_id TEXT NOT NULL,
        installment_number INTEGER NOT NULL CHECK (installment_number > 0),
        due_date TEXT NOT NULL,
        principal_minor_units INTEGER NOT NULL CHECK (principal_minor_units >= 0),
        interest_minor_units INTEGER NOT NULL CHECK (interest_minor_units >= 0),
        status TEXT NOT NULL,
        UNIQUE(user_id, loan_id, installment_number)
      );
    ''');
  }

  void close() {
    if (!_closed) {
      _closed = true;
      _db.close();
    }
  }

  void create(EmiInstallment installment) {
    _guard?.requireUnlocked();
    _db.execute(
      'INSERT INTO emi_installments (id, user_id, loan_id, installment_number, due_date, principal_minor_units, interest_minor_units, status) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?) '
      'ON CONFLICT(id) DO UPDATE SET loan_id=excluded.loan_id, '
      'installment_number=excluded.installment_number, due_date=excluded.due_date, '
      'principal_minor_units=excluded.principal_minor_units, '
      'interest_minor_units=excluded.interest_minor_units, '
      'status=excluded.status WHERE user_id=excluded.user_id;',
      [
        installment.id,
        installment.userId,
        installment.loanId,
        installment.installmentNumber,
        installment.dueDate.toIsoString(),
        installment.principalComponent.minorUnits,
        installment.interestComponent.minorUnits,
        installment.status.name,
      ],
    );
  }

  List<EmiInstallment> list(String userId, {String? loanId}) {
    _guard?.requireUnlocked();
    final rows = loanId == null
        ? _db.select(
            'SELECT * FROM emi_installments WHERE user_id = ? ORDER BY due_date, loan_id, installment_number;',
            [userId],
          )
        : _db.select(
            'SELECT * FROM emi_installments WHERE user_id = ? AND loan_id = ? ORDER BY installment_number;',
            [userId, loanId],
          );
    return rows
        .map(
          (r) => EmiInstallment(
            id: r['id'] as String,
            userId: r['user_id'] as String,
            loanId: r['loan_id'] as String,
            installmentNumber: r['installment_number'] as int,
            dueDate: _parseDate(r['due_date'] as String),
            principalComponent: Money.fromMinor(
              r['principal_minor_units'] as int,
            ),
            interestComponent: Money.fromMinor(
              r['interest_minor_units'] as int,
            ),
            status: EmiStatus.values.byName(r['status'] as String),
          ),
        )
        .toList(growable: false);
  }

  void markPaid(String userId, String id) {
    _guard?.requireUnlocked();
    _db.execute(
      'UPDATE emi_installments SET status = ? WHERE id = ? AND user_id = ?;',
      [EmiStatus.paid.name, id, userId],
    );
  }

  void delete(String userId, String id) {
    _guard?.requireUnlocked();
    _db.execute('DELETE FROM emi_installments WHERE id = ? AND user_id = ?;', [
      id,
      userId,
    ]);
  }

  static LocalDate _parseDate(String iso) {
    final p = iso.split('-');
    return LocalDate(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
  }
}
