import 'dart:io';

import 'package:sqlite3/sqlite3.dart' as raw_sqlite;

import '../../../core/finance/clock.dart';
import '../../../core/finance/money.dart';
import '../../../core/storage/database_key_manager.dart';
import '../../../core/storage/encrypted_storage_errors.dart';
import '../../security/data/locked_access_guard.dart';
import '../domain/client_project_models.dart';

class EncryptedClientProjectStore {
  EncryptedClientProjectStore._(this._db, this.cipherVersion, this._guard);

  final raw_sqlite.Database _db;
  final String cipherVersion;
  final LockedAccessGuard? _guard;
  bool _closed = false;

  static EncryptedClientProjectStore open({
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
      return EncryptedClientProjectStore._(db, cipherVersion, guard);
    } on EncryptedStorageException {
      db.close();
      rethrow;
    } on raw_sqlite.SqliteException {
      db.close();
      throw const EncryptedStorageException(
        EncryptedStorageErrorCode.decryptionFailed,
        'Unable to decrypt clients/projects database with the provided key.',
      );
    }
  }

  static void _migrate(raw_sqlite.Database db) {
    db.execute('''
      CREATE TABLE IF NOT EXISTS clients (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        name TEXT NOT NULL,
        email TEXT NOT NULL DEFAULT '',
        phone TEXT NOT NULL DEFAULT '',
        notes TEXT NOT NULL DEFAULT '',
        is_archived INTEGER NOT NULL DEFAULT 0
      );
      CREATE TABLE IF NOT EXISTS projects (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        client_id TEXT NOT NULL,
        name TEXT NOT NULL,
        description TEXT NOT NULL DEFAULT '',
        contract_minor_units INTEGER NOT NULL CHECK (contract_minor_units >= 0),
        start_date TEXT,
        deadline TEXT,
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

  void saveClient(ClientRecord c) {
    _guard?.requireUnlocked();
    _db.execute(
      'INSERT INTO clients (id, user_id, name, email, phone, notes, is_archived) '
      'VALUES (?, ?, ?, ?, ?, ?, ?) '
      'ON CONFLICT(id) DO UPDATE SET name=excluded.name, email=excluded.email, '
      'phone=excluded.phone, notes=excluded.notes, is_archived=excluded.is_archived '
      'WHERE user_id=excluded.user_id;',
      [c.id, c.userId, c.name, c.email, c.phone, c.notes, c.isArchived ? 1 : 0],
    );
  }

  List<ClientRecord> listClients(String userId) {
    _guard?.requireUnlocked();
    final rows = _db.select(
      'SELECT * FROM clients WHERE user_id = ? ORDER BY name;',
      [userId],
    );
    return rows
        .map(
          (r) => ClientRecord(
            id: r['id'] as String,
            userId: r['user_id'] as String,
            name: r['name'] as String,
            email: r['email'] as String,
            phone: r['phone'] as String,
            notes: r['notes'] as String,
            isArchived: (r['is_archived'] as int) != 0,
          ),
        )
        .toList(growable: false);
  }

  void saveProject(ProjectRecord p) {
    _guard?.requireUnlocked();
    _db.execute(
      'INSERT INTO projects (id, user_id, client_id, name, description, contract_minor_units, start_date, deadline, status) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?) '
      'ON CONFLICT(id) DO UPDATE SET client_id=excluded.client_id, name=excluded.name, '
      'description=excluded.description, contract_minor_units=excluded.contract_minor_units, '
      'start_date=excluded.start_date, deadline=excluded.deadline, status=excluded.status '
      'WHERE user_id=excluded.user_id;',
      [
        p.id,
        p.userId,
        p.clientId,
        p.name,
        p.description,
        p.contractValue.minorUnits,
        p.startDate?.toIsoString(),
        p.deadline?.toIsoString(),
        p.status.name,
      ],
    );
  }

  List<ProjectRecord> listProjects(String userId) {
    _guard?.requireUnlocked();
    final rows = _db.select(
      'SELECT * FROM projects WHERE user_id = ? ORDER BY name;',
      [userId],
    );
    return rows
        .map(
          (r) => ProjectRecord(
            id: r['id'] as String,
            userId: r['user_id'] as String,
            clientId: r['client_id'] as String,
            name: r['name'] as String,
            description: r['description'] as String,
            contractValue: Money.fromMinor(r['contract_minor_units'] as int),
            startDate: r['start_date'] == null
                ? null
                : _parseDate(r['start_date'] as String),
            deadline: r['deadline'] == null
                ? null
                : _parseDate(r['deadline'] as String),
            status: ProjectStatus.values.byName(r['status'] as String),
          ),
        )
        .toList(growable: false);
  }

  static LocalDate _parseDate(String iso) {
    final p = iso.split('-');
    return LocalDate(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
  }
}
