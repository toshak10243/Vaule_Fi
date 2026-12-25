import 'dart:io';

import 'package:sqlite3/sqlite3.dart' as raw_sqlite;

import '../../../core/finance/clock.dart';
import '../../../core/finance/money.dart';
import '../../../core/storage/database_key_manager.dart';
import '../../../core/storage/encrypted_storage_errors.dart';
import '../../security/data/locked_access_guard.dart';
import '../domain/loan_models.dart';

class EncryptedLoanStore {
  EncryptedLoanStore._(this._db, this.cipherVersion, this._guard);

  final raw_sqlite.Database _db;
  final String cipherVersion;
  final LockedAccessGuard? _guard;
  bool _closed = false;

  static EncryptedLoanStore open({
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
      return EncryptedLoanStore._(db, cipherVersion, guard);
    } on EncryptedStorageException {
      db.close();
      rethrow;
    } on raw_sqlite.SqliteException {
      db.close();
      throw const EncryptedStorageException(
        EncryptedStorageErrorCode.decryptionFailed,
        'Unable to decrypt loans database with the provided key.',
      );
    }
  }

  static void _migrate(raw_sqlite.Database db) {
    db.execute('''
      CREATE TABLE IF NOT EXISTS loans (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        kind TEXT NOT NULL,
        counterparty TEXT NOT NULL,
        principal_minor_units INTEGER NOT NULL CHECK (principal_minor_units > 0),
        repaid_minor_units INTEGER NOT NULL DEFAULT 0 CHECK (repaid_minor_units >= 0),
        annual_interest_bps INTEGER NOT NULL,
        duration_months INTEGER NOT NULL,
        start_date TEXT NOT NULL,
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

  void save(LoanRecord l) {
    _guard?.requireUnlocked();
    _db.execute(
      'INSERT INTO loans (id, user_id, kind, counterparty, principal_minor_units, repaid_minor_units, annual_interest_bps, duration_months, start_date, status) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?) '
      'ON CONFLICT(id) DO UPDATE SET kind=excluded.kind, counterparty=excluded.counterparty, '
      'principal_minor_units=excluded.principal_minor_units, repaid_minor_units=excluded.repaid_minor_units, '
      'annual_interest_bps=excluded.annual_interest_bps, duration_months=excluded.duration_months, '
      'start_date=excluded.start_date, status=excluded.status WHERE user_id=excluded.user_id;',
      [
        l.id,
        l.userId,
        l.kind.name,
        l.counterparty,
        l.principalAmount.minorUnits,
        l.repaidPrincipal.minorUnits,
        l.annualInterestBps,
        l.durationMonths,
        l.startDate.toIsoString(),
        l.status.name,
      ],
    );
  }

  List<LoanRecord> list(String userId) {
    _guard?.requireUnlocked();
    final rows = _db.select(
      'SELECT * FROM loans WHERE user_id = ? ORDER BY start_date DESC, id;',
      [userId],
    );
    return rows
        .map(
          (r) => LoanRecord(
            id: r['id'] as String,
            userId: r['user_id'] as String,
            kind: LoanKind.values.byName(r['kind'] as String),
            counterparty: r['counterparty'] as String,
            principalAmount: Money.fromMinor(r['principal_minor_units'] as int),
            repaidPrincipal: Money.fromMinor(r['repaid_minor_units'] as int),
            annualInterestBps: r['annual_interest_bps'] as int,
            durationMonths: r['duration_months'] as int,
            startDate: _parseDate(r['start_date'] as String),
            status: LoanStatus.values.byName(r['status'] as String),
          ),
        )
        .toList(growable: false);
  }

  static LocalDate _parseDate(String iso) {
    final p = iso.split('-');
    return LocalDate(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
  }
}
