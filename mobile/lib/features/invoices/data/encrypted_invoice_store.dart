import 'dart:io';

import 'package:sqlite3/sqlite3.dart' as raw_sqlite;

import '../../../core/finance/clock.dart';
import '../../../core/finance/money.dart';
import '../../../core/storage/database_key_manager.dart';
import '../../../core/storage/encrypted_storage_errors.dart';
import '../../security/data/locked_access_guard.dart';
import '../domain/invoice_models.dart';

class EncryptedInvoiceStore {
  EncryptedInvoiceStore._(this._db, this.cipherVersion, this._guard);

  final raw_sqlite.Database _db;
  final String cipherVersion;
  final LockedAccessGuard? _guard;
  bool _closed = false;

  static EncryptedInvoiceStore open({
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
      return EncryptedInvoiceStore._(db, cipherVersion, guard);
    } on EncryptedStorageException {
      db.close();
      rethrow;
    } on raw_sqlite.SqliteException {
      db.close();
      throw const EncryptedStorageException(
        EncryptedStorageErrorCode.decryptionFailed,
        'Unable to decrypt invoices database with the provided key.',
      );
    }
  }

  static void _migrate(raw_sqlite.Database db) {
    db.execute('''
      CREATE TABLE IF NOT EXISTS invoices (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        invoice_number TEXT NOT NULL,
        client_id TEXT NOT NULL,
        project_id TEXT,
        issue_date TEXT NOT NULL,
        due_date TEXT NOT NULL,
        subtotal_minor_units INTEGER NOT NULL CHECK (subtotal_minor_units >= 0),
        discount_minor_units INTEGER NOT NULL DEFAULT 0 CHECK (discount_minor_units >= 0),
        tax_minor_units INTEGER NOT NULL DEFAULT 0 CHECK (tax_minor_units >= 0),
        paid_minor_units INTEGER NOT NULL DEFAULT 0 CHECK (paid_minor_units >= 0),
        status TEXT NOT NULL,
        UNIQUE(user_id, invoice_number)
      );
    ''');
  }

  void close() {
    if (!_closed) {
      _closed = true;
      _db.close();
    }
  }

  void saveInvoice(InvoiceRecord inv) {
    _guard?.requireUnlocked();
    _db.execute(
      'INSERT INTO invoices (id, user_id, invoice_number, client_id, project_id, issue_date, due_date, subtotal_minor_units, discount_minor_units, tax_minor_units, paid_minor_units, status) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?) '
      'ON CONFLICT(id) DO UPDATE SET invoice_number=excluded.invoice_number, '
      'client_id=excluded.client_id, project_id=excluded.project_id, '
      'issue_date=excluded.issue_date, due_date=excluded.due_date, '
      'subtotal_minor_units=excluded.subtotal_minor_units, discount_minor_units=excluded.discount_minor_units, '
      'tax_minor_units=excluded.tax_minor_units, paid_minor_units=excluded.paid_minor_units, '
      'status=excluded.status WHERE user_id=excluded.user_id;',
      [
        inv.id,
        inv.userId,
        inv.invoiceNumber,
        inv.clientId,
        inv.projectId,
        inv.issueDate.toIsoString(),
        inv.dueDate.toIsoString(),
        inv.subtotal.minorUnits,
        inv.discount.minorUnits,
        inv.tax.minorUnits,
        inv.paidAmount.minorUnits,
        inv.status.name,
      ],
    );
  }

  List<InvoiceRecord> listInvoices(String userId) {
    _guard?.requireUnlocked();
    final rows = _db.select(
      'SELECT * FROM invoices WHERE user_id = ? ORDER BY issue_date DESC, id;',
      [userId],
    );
    return rows
        .map(
          (r) => InvoiceRecord(
            id: r['id'] as String,
            userId: r['user_id'] as String,
            invoiceNumber: r['invoice_number'] as String,
            clientId: r['client_id'] as String,
            projectId: r['project_id'] as String?,
            issueDate: _parseDate(r['issue_date'] as String),
            dueDate: _parseDate(r['due_date'] as String),
            items: [
              InvoiceLineItem(
                description: 'Invoice Total',
                quantity: 1,
                unitRate: Money.fromMinor(r['subtotal_minor_units'] as int),
              ),
            ],
            discount: Money.fromMinor(r['discount_minor_units'] as int),
            tax: Money.fromMinor(r['tax_minor_units'] as int),
            paidAmount: Money.fromMinor(r['paid_minor_units'] as int),
            status: InvoiceStatus.values.byName(r['status'] as String),
          ),
        )
        .toList(growable: false);
  }

  static LocalDate _parseDate(String iso) {
    final p = iso.split('-');
    return LocalDate(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
  }
}
