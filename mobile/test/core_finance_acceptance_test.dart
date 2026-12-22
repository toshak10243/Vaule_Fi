import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/core/finance/clock.dart';
import 'package:valufi_app/core/finance/money.dart';
import 'package:valufi_app/features/targets/data/encrypted_target_store.dart';
import 'package:valufi_app/features/targets/data/target_repository.dart';
import 'package:valufi_app/features/targets/domain/monthly_target_models.dart';
import 'package:valufi_app/features/transactions/data/encrypted_finance_store.dart';
import 'package:valufi_app/features/transactions/domain/finance_models.dart';

void main() {
  test(
    'Core Finance acceptance scenario persists across SQLCipher reopen with exact INR math',
    () async {
      final dir = await Directory.systemTemp.createTemp('valufi_accept_');
      addTearDown(() async {
        if (await dir.exists()) await dir.delete(recursive: true);
      });

      final key = '0123456789abcdef' * 4;
      final financeFile = File('${dir.path}/finance.db');
      final targetsFile = File('${dir.path}/targets.db');
      final txDate = LocalDate(2026, 12, 15);

      // Phase 1: write all synthetic INR records.
      final fin = EncryptedFinanceStore.open(file: financeFile, keyHex: key);
      final tgt = EncryptedTargetStore.open(file: targetsFile, keyHex: key);

      fin.saveAccount(
        FinanceAccount(
          id: 'bank-1',
          userId: 'u1',
          name: 'Main Bank',
          type: FinanceAccountType.bank,
          openingBalance: Money.fromMinor(1000000), // INR 10,000
        ),
      );
      fin.saveAccount(
        FinanceAccount(
          id: 'cash-1',
          userId: 'u1',
          name: 'Cash Wallet',
          type: FinanceAccountType.cashWallet,
          openingBalance: Money.zero(), // INR 0
        ),
      );
      tgt.saveTarget(
        MonthlyIncomeTarget(
          userId: 'u1',
          year: 2026,
          month: 12,
          targetAmount: Money.fromMinor(5000000), // INR 50,000
        ),
      );
      fin.saveTransaction(
        FinanceTransaction(
          id: 'tx-income',
          userId: 'u1',
          accountId: 'bank-1',
          categoryId: 'cat-salary',
          kind: TransactionKind.income,
          channel: PaymentChannel.digital,
          amount: Money.fromMinor(3500000), // INR 35,000
          date: txDate,
          remarks: 'Monthly Income',
        ),
      );
      fin.saveTransaction(
        FinanceTransaction(
          id: 'tx-expense',
          userId: 'u1',
          accountId: 'bank-1',
          categoryId: 'cat-rent',
          kind: TransactionKind.expense,
          channel: PaymentChannel.digital,
          amount: Money.fromMinor(1200000), // INR 12,000
          date: txDate,
          remarks: 'Rent',
        ),
      );
      fin.saveTransaction(
        FinanceTransaction(
          id: 'tx-transfer',
          userId: 'u1',
          accountId: 'bank-1',
          destinationAccountId: 'cash-1',
          categoryId: 'cat-transfer',
          kind: TransactionKind.transfer,
          channel: PaymentChannel.cash,
          amount: Money.fromMinor(500000), // INR 5,000
          date: txDate,
          remarks: 'ATM Withdrawal',
        ),
      );

      fin.close();
      tgt.close();

      // Phase 2: reopen both encrypted databases and verify exact acceptance numbers.
      final fin2 = EncryptedFinanceStore.open(file: financeFile, keyHex: key);
      final tgt2 = EncryptedTargetStore.open(file: targetsFile, keyHex: key);
      addTearDown(() {
        fin2.close();
        tgt2.close();
      });

      final bankBalance = fin2.calculateAccountBalance('u1', 'bank-1');
      final cashBalance = fin2.calculateAccountBalance('u1', 'cash-1');
      final totalBalance = bankBalance + cashBalance;

      expect(bankBalance.minorUnits, 2800000); // INR 28,000
      expect(cashBalance.minorUnits, 500000); // INR 5,000
      expect(totalBalance.minorUnits, 3300000); // INR 33,000

      final incomes = fin2
          .listTransactions('u1', kind: TransactionKind.income)
          .map((t) => (date: t.date, amount: t.amount))
          .toList();
      final expenses = fin2
          .listTransactions('u1', kind: TransactionKind.expense)
          .map((t) => (date: t.date, amount: t.amount))
          .toList();

      final summary = MonthlyTargetCalculator.compute(
        year: 2026,
        month: 12,
        target: tgt2.getTarget('u1', 2026, 12)!.targetAmount,
        incomes: incomes,
        expenses: expenses,
      );

      expect(summary.totalIncome.minorUnits, 3500000); // INR 35,000
      expect(summary.totalExpense.minorUnits, 1200000); // INR 12,000
      expect(summary.savings.minorUnits, 2300000); // INR 23,000
      expect(summary.remainingToTarget.minorUnits, 1500000); // INR 15,000
      expect(summary.completionBasisPoints, 7000); // 70.00%

      // Cross-user isolation check.
      expect(fin2.listAccounts('u2'), isEmpty);
      expect(fin2.listTransactions('u2'), isEmpty);
      expect(tgt2.listTargets('u2'), isEmpty);
    },
  );
}
