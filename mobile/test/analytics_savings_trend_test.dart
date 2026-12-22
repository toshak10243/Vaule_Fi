import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/core/finance/clock.dart';
import 'package:valufi_app/core/finance/money.dart';
import 'package:valufi_app/features/analytics/presentation/analytics_screen.dart';
import 'package:valufi_app/features/targets/data/target_repository.dart';
import 'package:valufi_app/features/targets/presentation/target_providers.dart';
import 'package:valufi_app/features/transactions/data/finance_repository.dart';
import 'package:valufi_app/features/transactions/domain/finance_models.dart';
import 'package:valufi_app/features/transactions/presentation/finance_providers.dart';

void main() {
  testWidgets(
    'AnalyticsStatementsScreen displays 6-month savings trend with negative savings and empty months',
    (tester) async {
      final repo = InMemoryFinanceRepository();
      // 2026-12: +10000 - 15000 = -5000.00 (negative savings)
      repo.saveTransaction(
        FinanceTransaction(
          id: 't1',
          userId: 'u1',
          accountId: 'bank-1',
          categoryId: 'salary',
          kind: TransactionKind.income,
          channel: PaymentChannel.digital,
          amount: Money.fromMinor(1000000),
          date: LocalDate(2026, 12, 5),
        ),
      );
      repo.saveTransaction(
        FinanceTransaction(
          id: 't2',
          userId: 'u1',
          accountId: 'bank-1',
          categoryId: 'rent',
          kind: TransactionKind.expense,
          channel: PaymentChannel.digital,
          amount: Money.fromMinor(1500000),
          date: LocalDate(2026, 12, 6),
        ),
      );
      // Internal transfer must be excluded from savings
      repo.saveTransaction(
        FinanceTransaction(
          id: 't3',
          userId: 'u1',
          accountId: 'bank-1',
          destinationAccountId: 'cash-1',
          categoryId: 'transfer',
          kind: TransactionKind.transfer,
          channel: PaymentChannel.digital,
          amount: Money.fromMinor(999900),
          date: LocalDate(2026, 12, 7),
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            financeRepositoryProvider.overrideWithValue(repo),
            targetRepositoryProvider.overrideWithValue(
              InMemoryTargetRepository(),
            ),
          ],
          child: const MaterialApp(
            home: AnalyticsStatementsScreen(
              userId: 'u1',
              initialYear: 2027,
              initialMonth: 1,
            ),
          ),
        ),
      );

      // Scroll to the 6-month savings trend section
      await tester.scrollUntilVisible(find.text('6-Month Savings Trend'), 300);
      await tester.pumpAndSettle();

      expect(find.text('6-Month Savings Trend'), findsOneWidget);
      expect(find.text('2026-08'), findsOneWidget);
      expect(find.text('2026-12'), findsOneWidget);
      expect(find.text('2027-01'), findsOneWidget);
      expect(find.text('-5000.00'), findsOneWidget);
    },
  );
}
