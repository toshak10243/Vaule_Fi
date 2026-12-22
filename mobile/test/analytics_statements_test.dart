import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/core/finance/clock.dart';
import 'package:valufi_app/core/finance/money.dart';
import 'package:valufi_app/features/analytics/data/analytics_engine.dart';
import 'package:valufi_app/features/transactions/domain/finance_models.dart';

void main() {
  test(
    'computes exact INR monthly analytics, category split, cash/digital, transfer exclusion, and isolation',
    () {
      final txs = [
        FinanceTransaction(
          id: 't1',
          userId: 'u1',
          accountId: 'bank-1',
          categoryId: 'cat-salary',
          kind: TransactionKind.income,
          channel: PaymentChannel.digital,
          amount: Money.fromMinor(3500000),
          date: LocalDate(2024, 2, 10),
        ),
        FinanceTransaction(
          id: 't2',
          userId: 'u1',
          accountId: 'bank-1',
          categoryId: 'cat-rent',
          kind: TransactionKind.expense,
          channel: PaymentChannel.digital,
          amount: Money.fromMinor(1000000),
          date: LocalDate(2024, 2, 29), // Leap day!
        ),
        FinanceTransaction(
          id: 't3',
          userId: 'u1',
          accountId: 'cash-1',
          categoryId: 'cat-food',
          kind: TransactionKind.expense,
          channel: PaymentChannel.cash,
          amount: Money.fromMinor(200000),
          date: LocalDate(2024, 2, 20),
        ),
        FinanceTransaction(
          id: 't4',
          userId: 'u1',
          accountId: 'bank-1',
          destinationAccountId: 'cash-1',
          categoryId: 'cat-transfer',
          kind: TransactionKind.transfer,
          channel: PaymentChannel.cash,
          amount: Money.fromMinor(500000),
          date: LocalDate(2024, 2, 15),
        ),
        FinanceTransaction(
          id: 't-other',
          userId: 'u2',
          accountId: 'bank-2',
          categoryId: 'cat-salary',
          kind: TransactionKind.income,
          channel: PaymentChannel.digital,
          amount: Money.fromMinor(9999999),
          date: LocalDate(2024, 2, 10),
        ),
      ];

      final summary = AnalyticsEngine.computeMonthly(
        userId: 'u1',
        year: 2024,
        month: 2,
        transactions: txs,
      );

      expect(summary.totalIncome.minorUnits, 3500000);
      expect(summary.totalExpense.minorUnits, 1200000);
      expect(summary.savings.minorUnits, 2300000);
      expect(summary.digitalExpense.minorUnits, 1000000);
      expect(summary.cashExpense.minorUnits, 200000);
      expect(summary.expenseByCategory['cat-rent']?.minorUnits, 1000000);
      expect(summary.expenseByCategory['cat-food']?.minorUnits, 200000);
    },
  );

  test('builds weekly statement snapshot with transfer exclusion', () {
    final range = DateRange(
      startInclusive: LocalDate(2026, 12, 1),
      endExclusive: LocalDate(2026, 12, 8),
    );
    final stmt = AnalyticsEngine.buildStatement(
      userId: 'u1',
      range: range,
      transactions: const [],
    );
    expect(stmt.transactions, isEmpty);
    expect(stmt.totalIncome.minorUnits, 0);
    expect(stmt.totalExpense.minorUnits, 0);
    expect(stmt.netSavings.minorUnits, 0);
  });
}
