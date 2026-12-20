import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:sqlite3/sqlite3.dart' as raw_sqlite;

import 'database_key_manager.dart';
import 'encrypted_storage_errors.dart';

/// Minimal P0.04 encrypted Drift/SQLite probe database.
///
/// Contains NO financial tables, user PII, or authentication records.
/// Uses a synthetic `probe_entries` table strictly to prove native encryption,
/// fail-closed key enforcement, and persistence across close/reopen lifecycles.
class EncryptedProbeDatabase extends GeneratedDatabase {
  EncryptedProbeDatabase._(super.executor, this.cipherVersion);

  final String cipherVersion;
  bool _isClosed = false;

  bool get isOpen => !_isClosed;

  @override
  int get schemaVersion => 1;

  @override
  Iterable<TableInfo<Table, dynamic>> get allTables => const [];

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await customStatement(
        'CREATE TABLE IF NOT EXISTS probe_entries ('
        'id TEXT PRIMARY KEY, '
        'marker TEXT NOT NULL, '
        'created_at INTEGER NOT NULL'
        ');',
      );
    },
  );

  /// Opens (or initializes) an encrypted database at [file] using [keyHex].
  ///
  /// Security guarantees:
  /// - Validates [keyHex] strictly before touching disk.
  /// - Verifies the native encryption cipher is compiled and active.
  /// - Fails closed with [EncryptedStorageException] on wrong/missing keys or
  ///   corrupt files; NEVER deletes or overwrites an existing database file.
  static Future<EncryptedProbeDatabase> open({
    required File file,
    required String? keyHex,
  }) async {
    if (file.path.trim().isEmpty) {
      throw const EncryptedStorageException(
        EncryptedStorageErrorCode.invalidDatabasePath,
        'Database file path must not be empty.',
      );
    }

    final validKey = DatabaseKeyManager.validateKeyHex(keyHex);

    String? detectedCipherVersion;
    Object? setupError;

    // Pre-flight directly with raw sqlite3 so cipher activation and wrong-key
    // checks fail deterministically and synchronously before Drift wraps them.
    try {
      final probe = raw_sqlite.sqlite3.open(file.path);
      try {
        detectedCipherVersion = _readCipherVersion(probe);
        if (detectedCipherVersion == null || detectedCipherVersion.isEmpty) {
          throw const EncryptedStorageException(
            EncryptedStorageErrorCode.cipherUnavailable,
            'Native SQLite encryption cipher is not available. Refusing plaintext fallback.',
          );
        }

        // Apply SQLCipher raw 256-bit hex key (AES-256-CBC + HMAC-SHA512) before access.
        probe.execute("PRAGMA key = \"x'$validKey'\";");

        // Force immediate header/page decryption check so a wrong key fails closed.
        probe.select('SELECT count(*) FROM sqlite_master;');
      } on EncryptedStorageException {
        rethrow;
      } on raw_sqlite.SqliteException {
        throw const EncryptedStorageException(
          EncryptedStorageErrorCode.decryptionFailed,
          'Unable to decrypt database with the provided key. Existing file was not modified.',
        );
      } finally {
        probe.close();
      }
    } on EncryptedStorageException {
      rethrow;
    } on Exception {
      throw const EncryptedStorageException(
        EncryptedStorageErrorCode.databaseOpenFailed,
        'Unable to open encrypted database file.',
      );
    }

    final executor = NativeDatabase(
      file,
      setup: (rawDb) {
        try {
          final ver = _readCipherVersion(rawDb);
          if (ver == null || ver.isEmpty) {
            throw const EncryptedStorageException(
              EncryptedStorageErrorCode.cipherUnavailable,
              'Native SQLite encryption cipher is not available.',
            );
          }
          rawDb.execute("PRAGMA key = \"x'$validKey'\";");
          rawDb.select('SELECT count(*) FROM sqlite_master;');
        } catch (e) {
          setupError = e;
          rethrow;
        }
      },
    );

    final db = EncryptedProbeDatabase._(executor, detectedCipherVersion);
    try {
      await db.customStatement(
        'CREATE TABLE IF NOT EXISTS probe_entries ('
        'id TEXT PRIMARY KEY, '
        'marker TEXT NOT NULL, '
        'created_at INTEGER NOT NULL'
        ');',
      );
    } catch (_) {
      await db.close();
      if (setupError is EncryptedStorageException) {
        throw setupError! as EncryptedStorageException;
      }
      throw const EncryptedStorageException(
        EncryptedStorageErrorCode.decryptionFailed,
        'Encrypted database initialization failed. Existing file was not modified.',
      );
    }

    return db;
  }

  static String? _readCipherVersion(raw_sqlite.Database rawDb) {
    try {
      final rows = rawDb.select('PRAGMA cipher_version;');
      if (rows.isNotEmpty && rows.first.values.isNotEmpty) {
        final v = rows.first.values.first;
        if (v != null && v.toString().trim().isNotEmpty) {
          return v.toString().trim();
        }
      }
    } on raw_sqlite.SqliteException {
      return null;
    }

    return null;
  }

  Future<void> writeProbe({
    required String id,
    required String marker,
    DateTime? createdAt,
  }) async {
    _ensureOpen();
    final ts = (createdAt ?? DateTime.now().toUtc()).millisecondsSinceEpoch;
    await customInsert(
      'INSERT OR REPLACE INTO probe_entries (id, marker, created_at) VALUES (?, ?, ?);',
      variables: [
        Variable.withString(id),
        Variable.withString(marker),
        Variable.withInt(ts),
      ],
    );
  }

  Future<String?> readProbe(String id) async {
    _ensureOpen();
    final rows = await customSelect(
      'SELECT marker FROM probe_entries WHERE id = ?;',
      variables: [Variable.withString(id)],
    ).get();
    if (rows.isEmpty) {
      return null;
    }
    return rows.first.read<String>('marker');
  }

  @override
  Future<void> close() async {
    if (_isClosed) return;
    _isClosed = true;
    await super.close();
  }

  void _ensureOpen() {
    if (_isClosed) {
      throw const EncryptedStorageException(
        EncryptedStorageErrorCode.databaseClosed,
        'Encrypted database connection is already closed.',
      );
    }
  }
}
