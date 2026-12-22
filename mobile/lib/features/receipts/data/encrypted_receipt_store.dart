import 'dart:io';

import 'package:sqlite3/sqlite3.dart' as raw_sqlite;

import '../../../core/storage/database_key_manager.dart';
import '../../../core/storage/encrypted_storage_errors.dart';
import '../domain/receipt_models.dart';
import 'receipt_repository.dart';

/// SQLCipher-encrypted local metadata repository for receipt attachments.
/// Mirrors the fail-closed key validation and `PRAGMA key` pre-flight
/// established in `EncryptedFinanceStore`.
class EncryptedReceiptStore implements ReceiptRepository {
  EncryptedReceiptStore._(this._db, this.cipherVersion);

  final raw_sqlite.Database _db;
  final String cipherVersion;
  bool _closed = false;

  static EncryptedReceiptStore open({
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
        CREATE TABLE IF NOT EXISTS receipt_attachments (
          id TEXT PRIMARY KEY,
          user_id TEXT NOT NULL,
          transaction_id TEXT NOT NULL,
          display_name TEXT NOT NULL,
          mime_type TEXT NOT NULL,
          size_bytes INTEGER NOT NULL CHECK (size_bytes > 0),
          created_at_utc TEXT NOT NULL,
          storage_ref TEXT NOT NULL
        );
      ''');
      db.execute('''
        CREATE TABLE IF NOT EXISTS pending_blob_deletes (
          attachment_id TEXT PRIMARY KEY,
          user_id TEXT NOT NULL,
          queued_at_utc TEXT NOT NULL
        );
      ''');
      return EncryptedReceiptStore._(db, cipherVersion);
    } on EncryptedStorageException {
      db.close();
      rethrow;
    } on raw_sqlite.SqliteException {
      db.close();
      throw const EncryptedStorageException(
        EncryptedStorageErrorCode.decryptionFailed,
        'Unable to decrypt receipts database with the provided key.',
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
  void saveAttachment(ReceiptAttachment attachment) {
    _db.execute(
      'INSERT INTO receipt_attachments '
      '(id, user_id, transaction_id, display_name, mime_type, size_bytes, created_at_utc, storage_ref) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?) '
      'ON CONFLICT(id) DO UPDATE SET display_name=excluded.display_name '
      'WHERE user_id=excluded.user_id;',
      [
        attachment.id,
        attachment.userId,
        attachment.transactionId,
        attachment.displayName,
        attachment.mimeType,
        attachment.sizeBytes,
        attachment.createdAtUtc.toUtc().toIso8601String(),
        attachment.storageRef,
      ],
    );
  }

  @override
  List<ReceiptAttachment> listForTransaction(
    String userId,
    String transactionId,
  ) {
    final rows = _db.select(
      'SELECT * FROM receipt_attachments WHERE user_id = ? AND transaction_id = ? ORDER BY created_at_utc DESC;',
      [userId, transactionId],
    );
    return rows.map(_rowToModel).toList(growable: false);
  }

  @override
  List<ReceiptAttachment> listForUser(String userId) {
    final rows = _db.select(
      'SELECT * FROM receipt_attachments WHERE user_id = ? ORDER BY created_at_utc DESC;',
      [userId],
    );
    return rows.map(_rowToModel).toList(growable: false);
  }

  @override
  void deleteAttachment(String userId, String attachmentId) {
    _db.execute(
      'DELETE FROM receipt_attachments WHERE id = ? AND user_id = ?;',
      [attachmentId, userId],
    );
  }

  @override
  void deleteForTransaction(String userId, String transactionId) {
    _db.execute(
      'DELETE FROM receipt_attachments WHERE user_id = ? AND transaction_id = ?;',
      [userId, transactionId],
    );
  }

  @override
  void queuePendingBlobDelete(String userId, String attachmentId) {
    _db.execute(
      'INSERT OR IGNORE INTO pending_blob_deletes (attachment_id, user_id, queued_at_utc) '
      'VALUES (?, ?, ?);',
      [attachmentId, userId, DateTime.now().toUtc().toIso8601String()],
    );
  }

  @override
  List<String> listPendingBlobDeletes(String userId) {
    final rows = _db.select(
      'SELECT attachment_id FROM pending_blob_deletes WHERE user_id = ?;',
      [userId],
    );
    return rows
        .map((r) => r['attachment_id'] as String)
        .toList(growable: false);
  }

  @override
  void removePendingBlobDelete(String userId, String attachmentId) {
    _db.execute(
      'DELETE FROM pending_blob_deletes WHERE attachment_id = ? AND user_id = ?;',
      [attachmentId, userId],
    );
  }

  static ReceiptAttachment _rowToModel(raw_sqlite.Row r) => ReceiptAttachment(
    id: r['id'] as String,
    userId: r['user_id'] as String,
    transactionId: r['transaction_id'] as String,
    displayName: r['display_name'] as String,
    mimeType: r['mime_type'] as String,
    sizeBytes: r['size_bytes'] as int,
    createdAtUtc: DateTime.parse(r['created_at_utc'] as String),
    storageRef: r['storage_ref'] as String,
  );
}
