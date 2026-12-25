import 'dart:io';

import 'package:sqlite3/sqlite3.dart' as raw_sqlite;

import '../../../core/storage/database_key_manager.dart';
import '../../../core/storage/encrypted_storage_errors.dart';

/// Supported durable financial operation categories.
enum OperationKind {
  pendingSettlement,
  recurringOccurrence,
  loanRepayment,
  emiPayment,
}

/// Lifecycle state for a durable financial operation.
enum OperationState { prepared, posted, finalized }

/// Immutable record stored in the encrypted operation journal.
class OperationJournalEntry {
  const OperationJournalEntry({
    required this.operationId,
    required this.userId,
    required this.kind,
    required this.state,
    required this.targetId,
    required this.amountMinor,
    required this.createdAtUtc,
    required this.updatedAtUtc,
  });

  final String operationId;
  final String userId;
  final OperationKind kind;
  final OperationState state;
  final String targetId;
  final int amountMinor;
  final DateTime createdAtUtc;
  final DateTime updatedAtUtc;

  /// Builds a deterministic operation key so retries cannot duplicate posting.
  static String buildOperationId({
    required OperationKind kind,
    required String targetId,
    String? discriminator,
  }) {
    final normalizedTarget = targetId.trim();
    if (normalizedTarget.isEmpty) {
      throw ArgumentError.value(targetId, 'targetId', 'Must not be empty.');
    }
    final normalizedDisc = discriminator?.trim();
    if (normalizedDisc == null || normalizedDisc.isEmpty) {
      return '${kind.name}:$normalizedTarget';
    }
    return '${kind.name}:$normalizedTarget:$normalizedDisc';
  }
}

/// SQLCipher-backed journal ensuring financial operations recover cleanly across
/// crashes or restarts without duplicate posting.
class EncryptedOperationJournal {
  EncryptedOperationJournal._(this._db, this.cipherVersion);

  final raw_sqlite.Database _db;
  final String cipherVersion;
  bool _closed = false;

  static EncryptedOperationJournal open({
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
      return EncryptedOperationJournal._(db, cipherVersion);
    } on EncryptedStorageException {
      db.close();
      rethrow;
    } on raw_sqlite.SqliteException {
      db.close();
      throw const EncryptedStorageException(
        EncryptedStorageErrorCode.decryptionFailed,
        'Unable to decrypt operation journal with the provided key.',
      );
    }
  }

  static void _migrate(raw_sqlite.Database db) {
    db.execute('''
      CREATE TABLE IF NOT EXISTS financial_operation_journal (
        operation_id TEXT NOT NULL,
        user_id TEXT NOT NULL,
        kind TEXT NOT NULL,
        state TEXT NOT NULL,
        target_id TEXT NOT NULL,
        amount_minor INTEGER NOT NULL CHECK (amount_minor > 0),
        created_at_utc TEXT NOT NULL,
        updated_at_utc TEXT NOT NULL,
        UNIQUE (user_id, operation_id)
      );
      CREATE INDEX IF NOT EXISTS idx_operation_journal_user_state
        ON financial_operation_journal (user_id, state, created_at_utc);
    ''');
  }

  void close() {
    if (!_closed) {
      _closed = true;
      _db.close();
    }
  }

  /// Idempotently prepares an operation in the journal.
  ///
  /// If `(userId, operationId)` already exists, returns the existing entry
  /// without mutating its state or creating a duplicate.
  OperationJournalEntry prepare({
    required String userId,
    required String operationId,
    required OperationKind kind,
    required String targetId,
    required int amountMinor,
    DateTime? nowUtc,
  }) {
    _requireNonEmpty(userId, 'userId');
    _requireNonEmpty(operationId, 'operationId');
    _requireNonEmpty(targetId, 'targetId');
    if (amountMinor <= 0) {
      throw ArgumentError.value(amountMinor, 'amountMinor', 'Must be > 0.');
    }

    final timestamp = (nowUtc ?? DateTime.now()).toUtc().toIso8601String();
    _db.execute(
      '''
      INSERT OR IGNORE INTO financial_operation_journal (
        operation_id,
        user_id,
        kind,
        state,
        target_id,
        amount_minor,
        created_at_utc,
        updated_at_utc
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?);
      ''',
      [
        operationId,
        userId,
        kind.name,
        OperationState.prepared.name,
        targetId,
        amountMinor,
        timestamp,
        timestamp,
      ],
    );

    final entry = getEntry(userId: userId, operationId: operationId);
    if (entry == null) {
      throw StateError(
        'Failed to read prepared operation $operationId for user $userId.',
      );
    }
    return entry;
  }

  /// Returns a single entry scoped to [userId], or null if not found.
  OperationJournalEntry? getEntry({
    required String userId,
    required String operationId,
  }) {
    final rows = _db.select(
      '''
      SELECT operation_id, user_id, kind, state, target_id, amount_minor,
             created_at_utc, updated_at_utc
      FROM financial_operation_journal
      WHERE user_id = ? AND operation_id = ?;
      ''',
      [userId, operationId],
    );
    if (rows.isEmpty) {
      return null;
    }
    return _rowToEntry(rows.first);
  }

  /// Transitions an entry from `prepared` to `posted`.
  ///
  /// Calling this on an already `posted` or `finalized` entry is a no-op and
  /// returns the current entry without regressing state.
  OperationJournalEntry markPosted({
    required String userId,
    required String operationId,
    DateTime? nowUtc,
  }) {
    final existing = getEntry(userId: userId, operationId: operationId);
    if (existing == null) {
      throw StateError('Operation $operationId not found for user $userId.');
    }
    if (existing.state != OperationState.prepared) {
      return existing;
    }
    final timestamp = (nowUtc ?? DateTime.now()).toUtc().toIso8601String();
    _db.execute(
      '''
      UPDATE financial_operation_journal
      SET state = ?, updated_at_utc = ?
      WHERE user_id = ? AND operation_id = ? AND state = ?;
      ''',
      [
        OperationState.posted.name,
        timestamp,
        userId,
        operationId,
        OperationState.prepared.name,
      ],
    );
    return getEntry(userId: userId, operationId: operationId)!;
  }

  /// Transitions an entry from `posted` to `finalized`.
  ///
  /// Calling this on an already `finalized` entry is a no-op. Throws if the
  /// entry does not exist for [userId] or has not yet been posted.
  OperationJournalEntry markFinalized({
    required String userId,
    required String operationId,
    DateTime? nowUtc,
  }) {
    final existing = getEntry(userId: userId, operationId: operationId);
    if (existing == null) {
      throw StateError('Operation $operationId not found for user $userId.');
    }
    if (existing.state == OperationState.finalized) {
      return existing;
    }
    if (existing.state == OperationState.prepared) {
      throw StateError(
        'Cannot finalize operation $operationId before it is posted.',
      );
    }
    final timestamp = (nowUtc ?? DateTime.now()).toUtc().toIso8601String();
    _db.execute(
      '''
      UPDATE financial_operation_journal
      SET state = ?, updated_at_utc = ?
      WHERE user_id = ? AND operation_id = ? AND state = ?;
      ''',
      [
        OperationState.finalized.name,
        timestamp,
        userId,
        operationId,
        OperationState.posted.name,
      ],
    );
    return getEntry(userId: userId, operationId: operationId)!;
  }

  /// Lists all non-finalized operations for [userId] in creation order.
  List<OperationJournalEntry> listIncomplete(String userId) {
    final rows = _db.select(
      '''
      SELECT operation_id, user_id, kind, state, target_id, amount_minor,
             created_at_utc, updated_at_utc
      FROM financial_operation_journal
      WHERE user_id = ? AND state != ?
      ORDER BY created_at_utc ASC, operation_id ASC;
      ''',
      [userId, OperationState.finalized.name],
    );
    return rows.map(_rowToEntry).toList(growable: false);
  }

  /// Reconciles incomplete operations for [userId].
  ///
  /// - `prepared` entries run [postHandler]. If it returns `true`, the entry is
  ///   marked `posted`, then [finalizeHandler] runs and it is marked
  ///   `finalized`.
  /// - `posted` entries skip [postHandler] to prevent duplicate posting, run
  ///   [finalizeHandler], and are marked `finalized`.
  List<OperationJournalEntry> reconcile({
    required String userId,
    required bool Function(OperationJournalEntry entry) postHandler,
    required void Function(OperationJournalEntry entry) finalizeHandler,
    DateTime? nowUtc,
  }) {
    final incomplete = listIncomplete(userId);
    final reconciled = <OperationJournalEntry>[];

    for (final entry in incomplete) {
      OperationJournalEntry current = entry;
      if (current.state == OperationState.prepared) {
        final postedOk = postHandler(current);
        if (!postedOk) {
          continue;
        }
        current = markPosted(
          userId: userId,
          operationId: current.operationId,
          nowUtc: nowUtc,
        );
      }
      if (current.state == OperationState.posted) {
        finalizeHandler(current);
        current = markFinalized(
          userId: userId,
          operationId: current.operationId,
          nowUtc: nowUtc,
        );
        reconciled.add(current);
      }
    }

    return reconciled;
  }

  static void _requireNonEmpty(String value, String field) {
    if (value.trim().isEmpty) {
      throw ArgumentError.value(value, field, 'Must not be empty.');
    }
  }

  static OperationJournalEntry _rowToEntry(raw_sqlite.Row row) {
    return OperationJournalEntry(
      operationId: row['operation_id'] as String,
      userId: row['user_id'] as String,
      kind: OperationKind.values.byName(row['kind'] as String),
      state: OperationState.values.byName(row['state'] as String),
      targetId: row['target_id'] as String,
      amountMinor: row['amount_minor'] as int,
      createdAtUtc: DateTime.parse(row['created_at_utc'] as String).toUtc(),
      updatedAtUtc: DateTime.parse(row['updated_at_utc'] as String).toUtc(),
    );
  }
}
