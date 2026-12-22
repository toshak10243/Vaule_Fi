import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/core/finance/clock.dart';
import 'package:valufi_app/core/finance/money.dart';
import 'package:valufi_app/core/storage/encrypted_storage_errors.dart';
import 'package:valufi_app/features/transactions/data/encrypted_finance_store.dart';
import 'package:valufi_app/features/transactions/domain/finance_models.dart';

void main() {
  test(
    'EncryptedFinanceStore persists across reopen, enforces key and user isolation',
    () async {
      final dir = await Directory.systemTemp.createTemp('valufi_fin_test_');
      addTearDown(() async {
        if (await dir.exists()) await dir.delete(recursive: true);
      });
      final file = File('${dir.path}/finance.db');
      final key = '0123456789abcdef' * 4;
      final wrongKey = 'fedcba9876543210' * 4;

      final store = EncryptedFinanceStore.open(file: file, keyHex: key);
      store.saveAccount(
        FinanceAccount(
          id: 'bank-1',
          userId: 'u1',
          name: 'Primary Bank',
          type: FinanceAccountType.bank,
          openingBalance: Money.fromMinor(100000),
        ),
      );
      store.saveAccount(
        FinanceAccount(
          id: 'cash-1',
          userId: 'u1',
          name: 'Cash Wallet',
          type: FinanceAccountType.cashWallet,
          openingBalance: Money.fromMinor(10000),
        ),
      );
      store.saveTransaction(
        FinanceTransaction(
          id: 'tx-1',
          userId: 'u1',
          accountId: 'bank-1',
          categoryId: 'cat-salary',
          kind: TransactionKind.income,
          channel: PaymentChannel.digital,
          amount: Money.fromMinor(50000),
          date: LocalDate(2026, 12, 10),
          remarks: 'Salary',
        ),
      );
      store.saveTransaction(
        FinanceTransaction(
          id: 'tx-trf',
          userId: 'u1',
          accountId: 'bank-1',
          destinationAccountId: 'cash-1',
          categoryId: 'cat-trf',
          kind: TransactionKind.transfer,
          channel: PaymentChannel.cash,
          amount: Money.fromMinor(20000),
          date: LocalDate(2026, 12, 11),
        ),
      );
      store.close();

      // Wrong key MUST fail closed.
      expect(
        () => EncryptedFinanceStore.open(file: file, keyHex: wrongKey),
        throwsA(isA<EncryptedStorageException>()),
      );

      // Reopen with valid key and verify persistence + balances + isolation.
      final reopened = EncryptedFinanceStore.open(file: file, keyHex: key);
      addTearDown(reopened.close);
      expect(
        reopened.calculateAccountBalance('u1', 'bank-1').minorUnits,
        130000,
      );
      expect(
        reopened.calculateAccountBalance('u1', 'cash-1').minorUnits,
        30000,
      );
      expect(reopened.calculateTotalIncome('u1').minorUnits, 50000);
      expect(reopened.calculateTotalExpense('u1').minorUnits, 0);
      expect(reopened.listAccounts('u2'), isEmpty);
      expect(reopened.listTransactions('u2'), isEmpty);
    },
  );
}
