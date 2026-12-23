import 'dart:io';

import 'package:sqlite3/sqlite3.dart' as raw_sqlite;

import '../../../core/storage/database_key_manager.dart';
import '../../../core/storage/encrypted_storage_errors.dart';
import '../domain/bank_card_models.dart';
import 'bank_card_repository.dart';

/// SQLCipher-encrypted repository for masked bank account references and
/// card metadata (last-4 digits only; never PAN/CVV/PIN/OTP).
class EncryptedBankCardStore implements BankCardRepository {
  EncryptedBankCardStore._(this._db, this.cipherVersion);

  final raw_sqlite.Database _db;
  final String cipherVersion;
  bool _closed = false;

  static EncryptedBankCardStore open({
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
        CREATE TABLE IF NOT EXISTS bank_account_refs (
          id TEXT PRIMARY KEY,
          user_id TEXT NOT NULL,
          finance_account_id TEXT NOT NULL,
          bank_name TEXT NOT NULL,
          holder_display_name TEXT NOT NULL,
          account_type TEXT NOT NULL,
          last4 TEXT NOT NULL CHECK (length(last4) = 4),
          ifsc TEXT,
          is_archived INTEGER NOT NULL DEFAULT 0
        );
      ''');
      db.execute('''
        CREATE TABLE IF NOT EXISTS card_records (
          id TEXT PRIMARY KEY,
          user_id TEXT NOT NULL,
          linked_account_id TEXT,
          kind TEXT NOT NULL,
          nickname TEXT NOT NULL,
          issuer TEXT NOT NULL,
          network TEXT NOT NULL,
          last4 TEXT NOT NULL CHECK (length(last4) = 4),
          is_archived INTEGER NOT NULL DEFAULT 0
        );
      ''');
      return EncryptedBankCardStore._(db, cipherVersion);
    } on EncryptedStorageException {
      db.close();
      rethrow;
    } on raw_sqlite.SqliteException {
      db.close();
      throw const EncryptedStorageException(
        EncryptedStorageErrorCode.decryptionFailed,
        'Unable to decrypt bank/card vault database with the provided key.',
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
  void saveBankReference(BankAccountReference ref) {
    final validLast4 = VaultValidation.validateLast4(ref.last4);
    final validIfsc = VaultValidation.validateOptionalIfsc(ref.ifsc);
    final existing = _db.select(
      'SELECT user_id FROM bank_account_refs WHERE id = ?;',
      [ref.id],
    );
    if (existing.isNotEmpty && existing.first['user_id'] != ref.userId) {
      throw const VaultValidationException(
        'FORBIDDEN',
        'Cannot modify another user bank reference.',
      );
    }
    _db.execute(
      'INSERT INTO bank_account_refs '
      '(id, user_id, finance_account_id, bank_name, holder_display_name, account_type, last4, ifsc, is_archived) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?) '
      'ON CONFLICT(id) DO UPDATE SET '
      'bank_name=excluded.bank_name, holder_display_name=excluded.holder_display_name, '
      'account_type=excluded.account_type, last4=excluded.last4, ifsc=excluded.ifsc, '
      'is_archived=excluded.is_archived WHERE user_id=excluded.user_id;',
      [
        ref.id,
        ref.userId,
        ref.financeAccountId,
        ref.bankName.trim(),
        ref.holderDisplayName.trim(),
        ref.accountType.trim(),
        validLast4,
        validIfsc,
        ref.isArchived ? 1 : 0,
      ],
    );
  }

  @override
  List<BankAccountReference> listBankReferences(
    String userId, {
    bool includeArchived = false,
  }) {
    final sql = includeArchived
        ? 'SELECT * FROM bank_account_refs WHERE user_id = ? ORDER BY bank_name;'
        : 'SELECT * FROM bank_account_refs WHERE user_id = ? AND is_archived = 0 ORDER BY bank_name;';
    return _db
        .select(sql, [userId])
        .map(
          (r) => BankAccountReference(
            id: r['id'] as String,
            userId: r['user_id'] as String,
            financeAccountId: r['finance_account_id'] as String,
            bankName: r['bank_name'] as String,
            holderDisplayName: r['holder_display_name'] as String,
            accountType: r['account_type'] as String,
            last4: r['last4'] as String,
            ifsc: r['ifsc'] as String?,
            isArchived: (r['is_archived'] as int) == 1,
          ),
        )
        .toList(growable: false);
  }

  @override
  void archiveBankReference(String userId, String id) {
    _db.execute(
      'UPDATE bank_account_refs SET is_archived = 1 WHERE id = ? AND user_id = ?;',
      [id, userId],
    );
  }

  @override
  void saveCard(CardRecord card) {
    final validLast4 = VaultValidation.validateLast4(card.last4);
    final existing = _db.select(
      'SELECT user_id FROM card_records WHERE id = ?;',
      [card.id],
    );
    if (existing.isNotEmpty && existing.first['user_id'] != card.userId) {
      throw const VaultValidationException(
        'FORBIDDEN',
        'Cannot modify another user card record.',
      );
    }
    _db.execute(
      'INSERT INTO card_records '
      '(id, user_id, linked_account_id, kind, nickname, issuer, network, last4, is_archived) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?) '
      'ON CONFLICT(id) DO UPDATE SET '
      'linked_account_id=excluded.linked_account_id, kind=excluded.kind, '
      'nickname=excluded.nickname, issuer=excluded.issuer, network=excluded.network, '
      'last4=excluded.last4, is_archived=excluded.is_archived WHERE user_id=excluded.user_id;',
      [
        card.id,
        card.userId,
        card.linkedAccountId,
        card.kind.name,
        card.nickname.trim(),
        card.issuer.trim(),
        card.network.trim(),
        validLast4,
        card.isArchived ? 1 : 0,
      ],
    );
  }

  @override
  List<CardRecord> listCards(String userId, {bool includeArchived = false}) {
    final sql = includeArchived
        ? 'SELECT * FROM card_records WHERE user_id = ? ORDER BY nickname;'
        : 'SELECT * FROM card_records WHERE user_id = ? AND is_archived = 0 ORDER BY nickname;';
    return _db
        .select(sql, [userId])
        .map(
          (r) => CardRecord(
            id: r['id'] as String,
            userId: r['user_id'] as String,
            linkedAccountId: r['linked_account_id'] as String?,
            kind: CardKind.values.byName(r['kind'] as String),
            nickname: r['nickname'] as String,
            issuer: r['issuer'] as String,
            network: r['network'] as String,
            last4: r['last4'] as String,
            isArchived: (r['is_archived'] as int) == 1,
          ),
        )
        .toList(growable: false);
  }

  @override
  void archiveCard(String userId, String id) {
    _db.execute(
      'UPDATE card_records SET is_archived = 1 WHERE id = ? AND user_id = ?;',
      [id, userId],
    );
  }
}
