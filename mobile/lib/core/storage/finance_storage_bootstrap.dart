import 'dart:io';

import '../../features/receipts/data/encrypted_receipt_blob_store.dart';
import '../../features/receipts/data/encrypted_receipt_store.dart';
import '../../features/targets/data/encrypted_target_store.dart';
import '../../features/transactions/data/encrypted_finance_store.dart';
import 'database_key_manager.dart';
import 'secure_key_store.dart';

/// Holds open SQLCipher-encrypted repository handles for the active session.
/// Call [close] on logout, account switching, or app shutdown.
class FinanceStorageSession {
  FinanceStorageSession({
    required this.financeStore,
    required this.targetStore,
    required this.receiptStore,
    required this.receiptBlobStore,
    required this.receiptKeyHex,
  });

  final EncryptedFinanceStore financeStore;
  final EncryptedTargetStore targetStore;
  final EncryptedReceiptStore receiptStore;
  final EncryptedReceiptBlobStore receiptBlobStore;
  final String receiptKeyHex;
  bool _closed = false;

  bool get isClosed => _closed;

  void close() {
    if (_closed) return;
    _closed = true;
    financeStore.close();
    targetStore.close();
    receiptStore.close();
  }
}

/// Production bootstrap that opens all SQLCipher-encrypted stores using
/// [DatabaseKeyManager]. Fails closed when an existing encrypted database is
/// missing its key — never regenerates keys or falls back to plaintext/memory.
class FinanceStorageBootstrap {
  FinanceStorageBootstrap({
    required SecureKeyStore keyStore,
    required Directory directory,
    DatabaseKeyManager? keyManager,
  }) : _directory = directory,
       _keyManager = keyManager ?? DatabaseKeyManager(keyStore: keyStore);

  final Directory _directory;
  final DatabaseKeyManager _keyManager;

  File get financeDbFile => File('${_directory.path}/finance.db');
  File get targetsDbFile => File('${_directory.path}/targets.db');
  File get receiptsDbFile => File('${_directory.path}/receipts.db');
  Directory get receiptBlobsDir =>
      Directory('${_directory.path}/receipt_blobs');

  Future<FinanceStorageSession> openSession() async {
    final existingAny =
        await financeDbFile.exists() ||
        await targetsDbFile.exists() ||
        await receiptsDbFile.exists();
    final keyHex = await _keyManager.getOrCreateKey(
      databaseExists: existingAny,
    );
    final financeStore = EncryptedFinanceStore.open(
      file: financeDbFile,
      keyHex: keyHex,
    );
    EncryptedTargetStore? targetStore;
    try {
      targetStore = EncryptedTargetStore.open(
        file: targetsDbFile,
        keyHex: keyHex,
      );
      final receiptStore = EncryptedReceiptStore.open(
        file: receiptsDbFile,
        keyHex: keyHex,
      );
      final receiptBlobStore = EncryptedReceiptBlobStore(
        directory: receiptBlobsDir,
      );
      return FinanceStorageSession(
        financeStore: financeStore,
        targetStore: targetStore,
        receiptStore: receiptStore,
        receiptBlobStore: receiptBlobStore,
        receiptKeyHex: keyHex,
      );
    } catch (_) {
      targetStore?.close();
      financeStore.close();
      rethrow;
    }
  }
}
