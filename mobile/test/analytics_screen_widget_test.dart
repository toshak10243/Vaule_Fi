import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/core/finance/clock.dart';
import 'package:valufi_app/core/finance/money.dart';
import 'package:valufi_app/features/analytics/presentation/analytics_screen.dart';
import 'package:valufi_app/features/transactions/data/finance_repository.dart';
import 'package:valufi_app/features/transactions/domain/finance_models.dart';
import 'package:valufi_app/features/transactions/presentation/finance_providers.dart';

void main() {
  testWidgets(
    'AnalyticsStatementsScreen displays exact INR totals, cash/digital split, and switches months',
    (tester) async {
      final repo = InMemoryFinanceRepository();
      repo.saveTransaction(
        FinanceTransaction(
          id: 't1',
          userId: 'u1',
          accountId: 'bank-1',
          categoryId: 'cat-salary',
          kind: TransactionKind.income,
          channel: PaymentChannel.digital,
          amount: Money.fromMinor(3500000),
          date: LocalDate(2026, 12, 10),
        ),
      );
      repo.saveTransaction(
        FinanceTransaction(
          id: 't2',
          userId: 'u1',
          accountId: 'bank-1',
          categoryId: 'cat-rent',
          kind: TransactionKind.expense,
          channel: PaymentChannel.digital,
          amount: Money.fromMinor(1000000),
          date: LocalDate(2026, 12, 12),
        ),
      );
      repo.saveTransaction(
        FinanceTransaction(
          id: 't3',
          userId: 'u1',
          accountId: 'cash-1',
          categoryId: 'cat-food',
          kind: TransactionKind.expense,
          channel: PaymentChannel.cash,
          amount: Money.fromMinor(200000),
          date: LocalDate(2026, 12, 15),
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [financeRepositoryProvider.overrideWithValue(repo)],
          child: const MaterialApp(
            home: AnalyticsStatementsScreen(
              userId: 'u1',
              initialYear: 2026,
              initialMonth: 12,
            ),
          ),
        ),
      );

      expect(find.text('Income: 35000.00'), findsOneWidget);
      expect(find.text('Expenses: 12000.00'), findsOneWidget);
      expect(find.text('23000.00'), findsOneWidget);
      expect(find.text('Total Assets'), findsOneWidget);
      expect(find.text('Outstanding Liabilities'), findsOneWidget);
      expect(find.text('Net Assets'), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(find.text('cat-rent'), findsOneWidget);
      expect(find.text('cat-food'), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(find.text('Monthly'), findsOneWidget);
      expect(find.text('Weekly'), findsOneWidget);

      await tester.drag(find.byType(ListView), const Offset(0, 700));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Previous month'));
      await tester.pumpAndSettle();
      expect(find.text('2026-11'), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(find.text('No expenses recorded for this month.'), findsOneWidget);
    },
  );
}
