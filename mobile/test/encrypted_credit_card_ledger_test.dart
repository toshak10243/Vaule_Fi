import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/core/finance/clock.dart';
import 'package:valufi_app/core/finance/money.dart';
import 'package:valufi_app/features/transactions/data/encrypted_finance_store.dart';
import 'package:valufi_app/features/transactions/domain/finance_models.dart';

void main() {
  test(
    'EncryptedFinanceStore persists creditCardLiability scenario across SQLCipher reopen',
    () async {
      final dir = await Directory.systemTemp.createTemp('valufi_cc_ledger_');
      addTearDown(() async {
        if (await dir.exists()) await dir.delete(recursive: true);
      });
      final dbFile = File('${dir.path}/finance.db');
      const keyHex =
          '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';

      final store1 = EncryptedFinanceStore.open(file: dbFile, keyHex: keyHex);
      store1.saveAccount(
        FinanceAccount(
          id: 'bank-1',
          userId: 'u1',
          name: 'HDFC Bank',
          type: FinanceAccountType.bank,
          openingBalance: Money.fromMinor(5000000),
        ),
      );
      store1.saveAccount(
        FinanceAccount(
          id: 'cc-1',
          userId: 'u1',
          name: 'Travel Credit Card',
          type: FinanceAccountType.creditCardLiability,
          openingBalance: Money.zero(),
        ),
      );
      // Credit-card purchase: Rs. 10,000 expense on liability account
      store1.saveTransaction(
        FinanceTransaction(
          id: 'tx-purchase',
          userId: 'u1',
          accountId: 'cc-1',
          categoryId: 'cat-shopping',
          kind: TransactionKind.expense,
          channel: PaymentChannel.digital,
          amount: Money.fromMinor(1000000),
          date: LocalDate(2026, 12, 10),
        ),
      );
      // Partial repayment: Rs. 4,000 transfer from bank to liability
      store1.saveTransaction(
        FinanceTransaction(
          id: 'tx-repay',
          userId: 'u1',
          accountId: 'bank-1',
          destinationAccountId: 'cc-1',
          categoryId: 'cat-transfer',
          kind: TransactionKind.transfer,
          channel: PaymentChannel.digital,
          amount: Money.fromMinor(400000),
          date: LocalDate(2026, 12, 12),
        ),
      );
      store1.close();

      // Reopen encrypted SQLCipher database and verify persisted balances
      final store2 = EncryptedFinanceStore.open(file: dbFile, keyHex: keyHex);
      addTearDown(store2.close);

      final bankBalance = store2.calculateAccountBalance('u1', 'bank-1');
      final ccBalance = store2.calculateAccountBalance('u1', 'cc-1');
      final expenses = store2
          .listTransactions('u1')
          .where((t) => t.kind == TransactionKind.expense)
          .fold<int>(0, (sum, t) => sum + t.amount.minorUnits);

      expect(bankBalance.toDecimalString(), '46000.00');
      expect(ccBalance.toDecimalString(), '-6000.00');
      expect(Money.fromMinor(expenses).toDecimalString(), '10000.00');
      expect(
        Money.fromMinor(
          bankBalance.minorUnits + ccBalance.minorUnits,
        ).toDecimalString(),
        '40000.00',
      );

      // Overpayment of Rs. 7,000 when only Rs. 6,000 is owed must be rejected atomically
      expect(
        () => store2.saveTransaction(
          FinanceTransaction(
            id: 'tx-overpay',
            userId: 'u1',
            accountId: 'bank-1',
            destinationAccountId: 'cc-1',
            categoryId: 'cat-transfer',
            kind: TransactionKind.transfer,
            channel: PaymentChannel.digital,
            amount: Money.fromMinor(700000),
            date: LocalDate(2026, 12, 13),
          ),
        ),
        throwsArgumentError,
      );
      expect(
        store2.calculateAccountBalance('u1', 'bank-1').toDecimalString(),
        '46000.00',
      );
      expect(
        store2.calculateAccountBalance('u1', 'cc-1').toDecimalString(),
        '-6000.00',
      );

      // Exact remaining repayment of Rs. 6,000 succeeds and clears liability to 0.00
      store2.saveTransaction(
        FinanceTransaction(
          id: 'tx-repay-final',
          userId: 'u1',
          accountId: 'bank-1',
          destinationAccountId: 'cc-1',
          categoryId: 'cat-transfer',
          kind: TransactionKind.transfer,
          channel: PaymentChannel.digital,
          amount: Money.fromMinor(600000),
          date: LocalDate(2026, 12, 14),
        ),
      );
      expect(
        store2.calculateAccountBalance('u1', 'bank-1').toDecimalString(),
        '40000.00',
      );
      expect(
        store2.calculateAccountBalance('u1', 'cc-1').toDecimalString(),
        '0.00',
      );
    },
  );

  test(
    'updating an existing credit-card repayment does not double-count against overpayment limit',
    () async {
      final dir = await Directory.systemTemp.createTemp('valufi_cc_update_');
      addTearDown(() async {
        if (await dir.exists()) await dir.delete(recursive: true);
      });
      final dbFile = File('${dir.path}/finance.db');
      const keyHex =
          '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';

      final store = EncryptedFinanceStore.open(file: dbFile, keyHex: keyHex);
      addTearDown(store.close);

      store.saveAccount(
        FinanceAccount(
          id: 'bank-1',
          userId: 'u1',
          name: 'HDFC Bank',
          type: FinanceAccountType.bank,
          openingBalance: Money.fromMinor(2000000),
        ),
      );
      store.saveAccount(
        FinanceAccount(
          id: 'cc-1',
          userId: 'u1',
          name: 'Credit Card',
          type: FinanceAccountType.creditCardLiability,
          openingBalance: Money.zero(),
        ),
      );
      store.saveTransaction(
        FinanceTransaction(
          id: 'tx-purchase',
          userId: 'u1',
          accountId: 'cc-1',
          categoryId: 'cat-shopping',
          kind: TransactionKind.expense,
          channel: PaymentChannel.digital,
          amount: Money.fromMinor(1000000),
          date: LocalDate(2026, 12, 10),
        ),
      );
      store.saveTransaction(
        FinanceTransaction(
          id: 'tx-repay',
          userId: 'u1',
          accountId: 'bank-1',
          destinationAccountId: 'cc-1',
          categoryId: 'cat-transfer',
          kind: TransactionKind.transfer,
          channel: PaymentChannel.digital,
          amount: Money.fromMinor(400000),
          date: LocalDate(2026, 12, 12),
        ),
      );

      // Updating the same repayment from Rs. 4,000 to Rs. 10,000 must succeed
      // because the prior Rs. 4,000 is subtracted before checking the limit.
      store.saveTransaction(
        FinanceTransaction(
          id: 'tx-repay',
          userId: 'u1',
          accountId: 'bank-1',
          destinationAccountId: 'cc-1',
          categoryId: 'cat-transfer',
          kind: TransactionKind.transfer,
          channel: PaymentChannel.digital,
          amount: Money.fromMinor(1000000),
          date: LocalDate(2026, 12, 12),
        ),
      );
      expect(
        store.calculateAccountBalance('u1', 'cc-1').toDecimalString(),
        '0.00',
      );
      expect(
        store.calculateAccountBalance('u1', 'bank-1').toDecimalString(),
        '10000.00',
      );

      // Updating the same repayment to Rs. 10,000.01 must be rejected atomically.
      expect(
        () => store.saveTransaction(
          FinanceTransaction(
            id: 'tx-repay',
            userId: 'u1',
            accountId: 'bank-1',
            destinationAccountId: 'cc-1',
            categoryId: 'cat-transfer',
            kind: TransactionKind.transfer,
            channel: PaymentChannel.digital,
            amount: Money.fromMinor(1000001),
            date: LocalDate(2026, 12, 12),
          ),
        ),
        throwsArgumentError,
      );
      expect(
        store.calculateAccountBalance('u1', 'cc-1').toDecimalString(),
        '0.00',
      );
    },
  );

  test(
    'deleting repaid purchase is rejected, deleting repayment restores liability, and repayments are excluded from expenses',
    () async {
      final dir = await Directory.systemTemp.createTemp('valufi_cc_delete_');
      addTearDown(() async {
        if (await dir.exists()) await dir.delete(recursive: true);
      });
      final dbFile = File('${dir.path}/finance.db');
      const keyHex =
          '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';

      final store = EncryptedFinanceStore.open(file: dbFile, keyHex: keyHex);
      addTearDown(store.close);

      store.saveAccount(
        FinanceAccount(
          id: 'bank-1',
          userId: 'u1',
          name: 'HDFC Bank',
          type: FinanceAccountType.bank,
          openingBalance: Money.fromMinor(2000000),
        ),
      );
      store.saveAccount(
        FinanceAccount(
          id: 'cc-1',
          userId: 'u1',
          name: 'Credit Card',
          type: FinanceAccountType.creditCardLiability,
          openingBalance: Money.zero(),
        ),
      );
      store.saveTransaction(
        FinanceTransaction(
          id: 'tx-purchase',
          userId: 'u1',
          accountId: 'cc-1',
          categoryId: 'cat-shopping',
          kind: TransactionKind.expense,
          channel: PaymentChannel.digital,
          amount: Money.fromMinor(1000000),
          date: LocalDate(2026, 12, 10),
        ),
      );
      store.saveTransaction(
        FinanceTransaction(
          id: 'tx-repay',
          userId: 'u1',
          accountId: 'bank-1',
          destinationAccountId: 'cc-1',
          categoryId: 'cat-transfer',
          kind: TransactionKind.transfer,
          channel: PaymentChannel.digital,
          amount: Money.fromMinor(600000),
          date: LocalDate(2026, 12, 12),
        ),
      );

      // Repayments must NOT be counted in total expenses.
      expect(store.calculateTotalExpense('u1').toDecimalString(), '10000.00');

      // Deleting the Rs. 10,000 purchase while Rs. 6,000 is repaid would leave +6000.00 -> rejected.
      expect(
        () => store.deleteTransaction('u1', 'tx-purchase'),
        throwsStateError,
      );
      expect(
        store.calculateAccountBalance('u1', 'cc-1').toDecimalString(),
        '-4000.00',
      );

      // Deleting the repayment restores the full Rs. 10,000 liability.
      store.deleteTransaction('u1', 'tx-repay');
      expect(
        store.calculateAccountBalance('u1', 'cc-1').toDecimalString(),
        '-10000.00',
      );
      expect(
        store.calculateAccountBalance('u1', 'bank-1').toDecimalString(),
        '20000.00',
      );
    },
  );

  test(
    'shrinking purchase below repaid amount and back-to-back overpaying repayments are rejected atomically',
    () async {
      final dir = await Directory.systemTemp.createTemp('valufi_cc_edit_');
      addTearDown(() async {
        if (await dir.exists()) await dir.delete(recursive: true);
      });
      final dbFile = File('${dir.path}/finance.db');
      const keyHex =
          '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';

      final store = EncryptedFinanceStore.open(file: dbFile, keyHex: keyHex);
      addTearDown(store.close);

      store.saveAccount(
        FinanceAccount(
          id: 'bank-1',
          userId: 'u1',
          name: 'HDFC Bank',
          type: FinanceAccountType.bank,
          openingBalance: Money.fromMinor(3000000),
        ),
      );
      store.saveAccount(
        FinanceAccount(
          id: 'cc-1',
          userId: 'u1',
          name: 'Credit Card',
          type: FinanceAccountType.creditCardLiability,
          openingBalance: Money.zero(),
        ),
      );
      store.saveTransaction(
        FinanceTransaction(
          id: 'tx-purchase',
          userId: 'u1',
          accountId: 'cc-1',
          categoryId: 'cat-shopping',
          kind: TransactionKind.expense,
          channel: PaymentChannel.digital,
          amount: Money.fromMinor(1000000),
          date: LocalDate(2026, 12, 10),
        ),
      );
      store.saveTransaction(
        FinanceTransaction(
          id: 'tx-repay-1',
          userId: 'u1',
          accountId: 'bank-1',
          destinationAccountId: 'cc-1',
          categoryId: 'cat-transfer',
          kind: TransactionKind.transfer,
          channel: PaymentChannel.digital,
          amount: Money.fromMinor(700000),
          date: LocalDate(2026, 12, 12),
        ),
      );

      // Shrinking purchase from Rs. 10,000 to Rs. 6,000 (< Rs. 7,000 repaid) must fail atomically.
      expect(
        () => store.saveTransaction(
          FinanceTransaction(
            id: 'tx-purchase',
            userId: 'u1',
            accountId: 'cc-1',
            categoryId: 'cat-shopping',
            kind: TransactionKind.expense,
            channel: PaymentChannel.digital,
            amount: Money.fromMinor(600000),
            date: LocalDate(2026, 12, 10),
          ),
        ),
        throwsArgumentError,
      );
      expect(
        store.calculateAccountBalance('u1', 'cc-1').toDecimalString(),
        '-3000.00',
      );

      // Second repayment of Rs. 3,000 succeeds; third repayment of Rs. 1 fails atomically.
      store.saveTransaction(
        FinanceTransaction(
          id: 'tx-repay-2',
          userId: 'u1',
          accountId: 'bank-1',
          destinationAccountId: 'cc-1',
          categoryId: 'cat-transfer',
          kind: TransactionKind.transfer,
          channel: PaymentChannel.digital,
          amount: Money.fromMinor(300000),
          date: LocalDate(2026, 12, 13),
        ),
      );
      expect(
        () => store.saveTransaction(
          FinanceTransaction(
            id: 'tx-repay-3',
            userId: 'u1',
            accountId: 'bank-1',
            destinationAccountId: 'cc-1',
            categoryId: 'cat-transfer',
            kind: TransactionKind.transfer,
            channel: PaymentChannel.digital,
            amount: Money.fromMinor(100),
            date: LocalDate(2026, 12, 14),
          ),
        ),
        throwsArgumentError,
      );
      expect(
        store.calculateAccountBalance('u1', 'cc-1').toDecimalString(),
        '0.00',
      );
    },
  );
}
