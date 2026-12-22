import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/core/finance/clock.dart';
import 'package:valufi_app/core/finance/money.dart';
import 'package:valufi_app/features/transactions/data/encrypted_finance_store.dart';
import 'package:valufi_app/features/transactions/domain/finance_models.dart';

void main() {
  test(
    'account archival, category persistence, and atomic transfer edit survive SQLCipher reopen',
    () async {
      final dir = await Directory.systemTemp.createTemp('valufi_cpb_');
      addTearDown(() async {
        if (await dir.exists()) await dir.delete(recursive: true);
      });
      final file = File('${dir.path}/finance.db');
      final key = '0123456789abcdef' * 4;

      final store = EncryptedFinanceStore.open(file: file, keyHex: key);
      store.saveCategory(
        const FinanceCategory(
          id: 'cat-food',
          userId: 'u1',
          name: 'Groceries',
          kind: TransactionKind.expense,
        ),
      );
      store.saveAccount(
        FinanceAccount(
          id: 'bank-1',
          userId: 'u1',
          name: 'Bank',
          type: FinanceAccountType.bank,
          openingBalance: Money.fromMinor(100000),
        ),
      );
      store.saveAccount(
        FinanceAccount(
          id: 'cash-1',
          userId: 'u1',
          name: 'Cash',
          type: FinanceAccountType.cashWallet,
          openingBalance: Money.zero(),
        ),
      );
      store.saveTransaction(
        FinanceTransaction(
          id: 'trf-1',
          userId: 'u1',
          accountId: 'bank-1',
          destinationAccountId: 'cash-1',
          categoryId: 'cat-food',
          kind: TransactionKind.transfer,
          channel: PaymentChannel.cash,
          amount: Money.fromMinor(20000),
          date: LocalDate(2026, 12, 10),
        ),
      );

      // Edit transfer atomically from 200.00 -> 350.00.
      store.saveTransaction(
        FinanceTransaction(
          id: 'trf-1',
          userId: 'u1',
          accountId: 'bank-1',
          destinationAccountId: 'cash-1',
          categoryId: 'cat-food',
          kind: TransactionKind.transfer,
          channel: PaymentChannel.cash,
          amount: Money.fromMinor(35000),
          date: LocalDate(2026, 12, 10),
        ),
      );

      // Archive bank account — historical balance & transaction must remain intact.
      store.saveAccount(
        FinanceAccount(
          id: 'bank-1',
          userId: 'u1',
          name: 'Bank',
          type: FinanceAccountType.bank,
          openingBalance: Money.fromMinor(100000),
          isArchived: true,
        ),
      );
      store.close();

      final reopened = EncryptedFinanceStore.open(file: file, keyHex: key);
      addTearDown(reopened.close);
      final bank = reopened
          .listAccounts('u1')
          .firstWhere((a) => a.id == 'bank-1');
      expect(bank.isArchived, isTrue);
      expect(
        reopened.calculateAccountBalance('u1', 'bank-1').minorUnits,
        65000,
      );
      expect(
        reopened.calculateAccountBalance('u1', 'cash-1').minorUnits,
        35000,
      );
      expect(reopened.listCategories('u1').single.name, 'Groceries');
      expect(reopened.listCategories('u2'), isEmpty);
    },
  );
}
