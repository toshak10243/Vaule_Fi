import 'dart:io';

import 'package:sqlite3/sqlite3.dart' as raw_sqlite;

import '../../../core/storage/database_key_manager.dart';
import '../../../core/storage/encrypted_storage_errors.dart';
import '../../security/data/locked_access_guard.dart';
import '../domain/workspace_models.dart';

class EncryptedWorkspaceStore {
  EncryptedWorkspaceStore._(this._db, this.cipherVersion, this._guard);

  final raw_sqlite.Database _db;
  final String cipherVersion;
  final LockedAccessGuard? _guard;
  bool _closed = false;

  static EncryptedWorkspaceStore open({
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
      return EncryptedWorkspaceStore._(db, cipherVersion, guard);
    } on EncryptedStorageException {
      db.close();
      rethrow;
    } on raw_sqlite.SqliteException {
      db.close();
      throw const EncryptedStorageException(
        EncryptedStorageErrorCode.decryptionFailed,
        'Unable to decrypt workspaces database with the provided key.',
      );
    }
  }

  static void _migrate(raw_sqlite.Database db) {
    db.execute('''
      CREATE TABLE IF NOT EXISTS workspaces (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        name TEXT NOT NULL,
        kind TEXT NOT NULL,
        is_default INTEGER NOT NULL DEFAULT 0
      );
    ''');
  }

  void close() {
    if (!_closed) {
      _closed = true;
      _db.close();
    }
  }

  /// Ensures a default personal workspace exists for [userId].
  WorkspaceRecord ensureDefaultPersonalWorkspace(String userId) {
    _guard?.requireUnlocked();
    final existing = _db.select(
      'SELECT * FROM workspaces WHERE user_id = ? AND is_default = 1 LIMIT 1;',
      [userId],
    );
    if (existing.isNotEmpty) {
      return _fromRow(existing.first);
    }
    final ws = WorkspaceRecord(
      id: 'ws_personal_$userId',
      userId: userId,
      name: 'Personal',
      kind: WorkspaceKind.personal,
      isDefault: true,
    );
    save(ws);
    return ws;
  }

  void save(WorkspaceRecord ws) {
    _guard?.requireUnlocked();
    _db.execute(
      'INSERT INTO workspaces (id, user_id, name, kind, is_default) '
      'VALUES (?, ?, ?, ?, ?) '
      'ON CONFLICT(id) DO UPDATE SET name=excluded.name, kind=excluded.kind, '
      'is_default=excluded.is_default WHERE user_id=excluded.user_id;',
      [ws.id, ws.userId, ws.name, ws.kind.name, ws.isDefault ? 1 : 0],
    );
  }

  List<WorkspaceRecord> listForUser(String userId) {
    _guard?.requireUnlocked();
    final rows = _db.select(
      'SELECT * FROM workspaces WHERE user_id = ? ORDER BY is_default DESC, name, id;',
      [userId],
    );
    return rows.map(_fromRow).toList(growable: false);
  }

  /// Verifies [workspaceId] belongs to [userId], rejecting cross-user or missing references.
  WorkspaceRecord requireOwned(String userId, String workspaceId) {
    _guard?.requireUnlocked();
    final rows = _db.select(
      'SELECT * FROM workspaces WHERE id = ? AND user_id = ? LIMIT 1;',
      [workspaceId, userId],
    );
    if (rows.isEmpty) {
      throw StateError('Workspace not found for user.');
    }
    return _fromRow(rows.first);
  }

  /// Rejects references where [sourceWorkspaceId] and [targetWorkspaceId] differ
  /// or where either workspace is not owned by [userId].
  void requireSameWorkspace({
    required String userId,
    required String sourceWorkspaceId,
    required String targetWorkspaceId,
  }) {
    requireOwned(userId, sourceWorkspaceId);
    requireOwned(userId, targetWorkspaceId);
    if (sourceWorkspaceId != targetWorkspaceId) {
      throw StateError('Cross-workspace reference rejected.');
    }
  }

  void delete(String userId, String workspaceId) {
    _guard?.requireUnlocked();
    _db.execute(
      'DELETE FROM workspaces WHERE id = ? AND user_id = ? AND is_default = 0;',
      [workspaceId, userId],
    );
  }

  static WorkspaceRecord _fromRow(raw_sqlite.Row r) => WorkspaceRecord(
    id: r['id'] as String,
    userId: r['user_id'] as String,
    name: r['name'] as String,
    kind: WorkspaceKind.values.byName(r['kind'] as String),
    isDefault: (r['is_default'] as int) != 0,
  );
}
