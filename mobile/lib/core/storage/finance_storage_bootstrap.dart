import 'dart:io';

import '../../features/budgets/data/encrypted_budget_goal_store.dart';
import '../../features/clients_projects/data/encrypted_client_project_store.dart';
import '../../features/pending_payments/data/encrypted_pending_payment_store.dart';
import '../../features/receipts/data/encrypted_receipt_blob_store.dart';
import '../../features/recurring/data/encrypted_recurring_transaction_store.dart';
import '../../features/reminders/data/encrypted_reminder_store.dart';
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
    required this.budgetGoalStore,
    required this.clientProjectStore,
    required this.pendingPaymentStore,
    required this.recurringStore,
    required this.reminderStore,
  });

  final EncryptedFinanceStore financeStore;
  final EncryptedTargetStore targetStore;
  final EncryptedReceiptStore receiptStore;
  final EncryptedReceiptBlobStore receiptBlobStore;
  final String receiptKeyHex;
  final EncryptedBankCardStore bankCardStore;
  final EncryptedBudgetGoalStore budgetGoalStore;
  final EncryptedClientProjectStore clientProjectStore;
  final EncryptedPendingPaymentStore pendingPaymentStore;
  final EncryptedRecurringTransactionStore recurringStore;
  final EncryptedReminderStore reminderStore;
  bool _closed = false;

  bool get isClosed => _closed;

  void close() {
    if (_closed) return;
    _closed = true;
    financeStore.close();
    targetStore.close();
    receiptStore.close();
    bankCardStore.close();
    budgetGoalStore.close();
    clientProjectStore.close();
    pendingPaymentStore.close();
    recurringStore.close();
    reminderStore.close();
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
  File get budgetsDbFile => File('${_directory.path}/budgets.db');
  File get clientsProjectsDbFile =>
      File('${_directory.path}/clients_projects.db');
  File get pendingPaymentsDbFile =>
      File('${_directory.path}/pending_payments.db');
  File get recurringDbFile => File('${_directory.path}/recurring.db');
  File get remindersDbFile => File('${_directory.path}/reminders.db');
  Directory get receiptBlobsDir =>
      Directory('${_directory.path}/receipt_blobs');

  Future<FinanceStorageSession> openSession() async {
    final existingAny =
        await financeDbFile.exists() ||
        await targetsDbFile.exists() ||
        await receiptsDbFile.exists() ||
        await vaultDbFile.exists() ||
        await budgetsDbFile.exists() ||
        await clientsProjectsDbFile.exists() ||
        await pendingPaymentsDbFile.exists() ||
        await recurringDbFile.exists() ||
        await remindersDbFile.exists();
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
    EncryptedBudgetGoalStore? budgetGoalStore;
    EncryptedClientProjectStore? clientProjectStore;
    EncryptedPendingPaymentStore? pendingPaymentStore;
    EncryptedRecurringTransactionStore? recurringStore;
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
      budgetGoalStore = EncryptedBudgetGoalStore.open(
        file: budgetsDbFile,
        keyHex: keyHex,
      );
      clientProjectStore = EncryptedClientProjectStore.open(
        file: clientsProjectsDbFile,
        keyHex: keyHex,
      );
      pendingPaymentStore = EncryptedPendingPaymentStore.open(
        file: pendingPaymentsDbFile,
        keyHex: keyHex,
      );
      recurringStore = EncryptedRecurringTransactionStore.open(
        file: recurringDbFile,
        keyHex: keyHex,
      );
      final reminderStore = EncryptedReminderStore.open(
        file: remindersDbFile,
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
        budgetGoalStore: budgetGoalStore,
        clientProjectStore: clientProjectStore,
        pendingPaymentStore: pendingPaymentStore,
        recurringStore: recurringStore,
        reminderStore: reminderStore,
      );
    } catch (_) {
      recurringStore?.close();
      pendingPaymentStore?.close();
      clientProjectStore?.close();
      budgetGoalStore?.close();
      bankCardStore?.close();
      receiptStore?.close();
      targetStore?.close();
      financeStore.close();
      rethrow;
    }
  }
}
