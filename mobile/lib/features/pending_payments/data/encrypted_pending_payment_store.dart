import 'dart:io';

import 'package:sqlite3/sqlite3.dart' as raw_sqlite;

import '../../../core/finance/clock.dart';
import '../../../core/finance/money.dart';
import '../../../core/storage/database_key_manager.dart';
import '../../../core/storage/encrypted_storage_errors.dart';
import '../../security/data/locked_access_guard.dart';
import '../domain/pending_payment_models.dart';

class EncryptedPendingPaymentStore {
  EncryptedPendingPaymentStore._(this._db, this.cipherVersion, this._guard);

  final raw_sqlite.Database _db;
  final String cipherVersion;
  final LockedAccessGuard? _guard;
  bool _closed = false;

  static EncryptedPendingPaymentStore open({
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
      return EncryptedPendingPaymentStore._(db, cipherVersion, guard);
    } on EncryptedStorageException {
      db.close();
      rethrow;
    } on raw_sqlite.SqliteException {
      db.close();
      throw const EncryptedStorageException(
        EncryptedStorageErrorCode.decryptionFailed,
        'Unable to decrypt pending payments database with the provided key.',
      );
    }
  }

  static void _migrate(raw_sqlite.Database db) {
    db.execute('''
      CREATE TABLE IF NOT EXISTS pending_payments (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        kind TEXT NOT NULL,
        counterparty TEXT NOT NULL,
        original_minor_units INTEGER NOT NULL CHECK (original_minor_units > 0),
        settled_minor_units INTEGER NOT NULL DEFAULT 0 CHECK (settled_minor_units >= 0),
        due_date TEXT NOT NULL,
        category_id TEXT NOT NULL,
        project_id TEXT,
        remarks TEXT NOT NULL DEFAULT '',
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

  void savePayment(PendingPayment p) {
    _guard?.requireUnlocked();
    _db.execute(
      'INSERT INTO pending_payments (id, user_id, kind, counterparty, original_minor_units, settled_minor_units, due_date, category_id, project_id, remarks, is_archived) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?) '
      'ON CONFLICT(id) DO UPDATE SET kind=excluded.kind, counterparty=excluded.counterparty, '
      'original_minor_units=excluded.original_minor_units, settled_minor_units=excluded.settled_minor_units, '
      'due_date=excluded.due_date, category_id=excluded.category_id, project_id=excluded.project_id, '
      'remarks=excluded.remarks, is_archived=excluded.is_archived '
      'WHERE user_id=excluded.user_id;',
      [
        p.id,
        p.userId,
        p.kind.name,
        p.counterparty,
        p.originalAmount.minorUnits,
        p.settledAmount.minorUnits,
        p.dueDate.toIsoString(),
        p.categoryId,
        p.projectId,
        p.remarks,
        p.isArchived ? 1 : 0,
      ],
    );
  }

  List<PendingPayment> listPayments(String userId) {
    _guard?.requireUnlocked();
    final rows = _db.select(
      'SELECT * FROM pending_payments WHERE user_id = ? ORDER BY due_date, id;',
      [userId],
    );
    return rows
        .map(
          (r) => PendingPayment(
            id: r['id'] as String,
            userId: r['user_id'] as String,
            kind: PendingPaymentKind.values.byName(r['kind'] as String),
            counterparty: r['counterparty'] as String,
            originalAmount: Money.fromMinor(r['original_minor_units'] as int),
            settledAmount: Money.fromMinor(r['settled_minor_units'] as int),
            dueDate: _parseDate(r['due_date'] as String),
            categoryId: r['category_id'] as String,
            projectId: r['project_id'] as String?,
            remarks: r['remarks'] as String,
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
