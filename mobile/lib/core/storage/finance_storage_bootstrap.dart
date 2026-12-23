import 'dart:io';

import '../../features/pending_payments/data/encrypted_pending_payment_store.dart';
import '../../features/receipts/data/encrypted_receipt_blob_store.dart';
import '../../features/receipts/data/encrypted_receipt_store.dart';
import '../../features/targets/data/encrypted_target_store.dart';
import '../../features/transactions/data/encrypted_finance_store.dart';
import '../../features/vault/data/encrypted_bank_card_store.dart';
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
    required this.bankCardStore,
    required this.pendingPaymentStore,
  });

  final EncryptedFinanceStore financeStore;
  final EncryptedTargetStore targetStore;
  final EncryptedReceiptStore receiptStore;
  final EncryptedReceiptBlobStore receiptBlobStore;
  final String receiptKeyHex;
  final EncryptedBankCardStore bankCardStore;
  final EncryptedPendingPaymentStore pendingPaymentStore;
  bool _closed = false;

  bool get isClosed => _closed;

  void close() {
    if (_closed) return;
    _closed = true;
    financeStore.close();
    targetStore.close();
    receiptStore.close();
    bankCardStore.close();
    pendingPaymentStore.close();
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
  File get vaultDbFile => File('${_directory.path}/vault.db');
  File get pendingPaymentsDbFile =>
      File('${_directory.path}/pending_payments.db');
  Directory get receiptBlobsDir =>
      Directory('${_directory.path}/receipt_blobs');

  Future<FinanceStorageSession> openSession() async {
    final existingAny =
        await financeDbFile.exists() ||
        await targetsDbFile.exists() ||
        await receiptsDbFile.exists() ||
        await vaultDbFile.exists() ||
        await pendingPaymentsDbFile.exists();
    final keyHex = await _keyManager.getOrCreateKey(
      databaseExists: existingAny,
    );
    final financeStore = EncryptedFinanceStore.open(
      file: financeDbFile,
      keyHex: keyHex,
    );
    EncryptedTargetStore? targetStore;
    EncryptedReceiptStore? receiptStore;
    EncryptedBankCardStore? bankCardStore;
    try {
      targetStore = EncryptedTargetStore.open(
        file: targetsDbFile,
        keyHex: keyHex,
      );
      receiptStore = EncryptedReceiptStore.open(
        file: receiptsDbFile,
        keyHex: keyHex,
      );
      bankCardStore = EncryptedBankCardStore.open(
        file: vaultDbFile,
        keyHex: keyHex,
      );
      final pendingPaymentStore = EncryptedPendingPaymentStore.open(
        file: pendingPaymentsDbFile,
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
        bankCardStore: bankCardStore,
        pendingPaymentStore: pendingPaymentStore,
      );
    } catch (_) {
      bankCardStore?.close();
      receiptStore?.close();
      targetStore?.close();
      financeStore.close();
      rethrow;
    }
  }
}
