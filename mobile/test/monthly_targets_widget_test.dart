import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/core/finance/clock.dart';
import 'package:valufi_app/core/finance/money.dart';
import 'package:valufi_app/core/storage/finance_session_provider.dart';
import 'package:valufi_app/features/targets/data/target_repository.dart';
import 'package:valufi_app/features/targets/presentation/monthly_targets_screen.dart';
import 'package:valufi_app/features/targets/presentation/target_providers.dart';

void main() {
  testWidgets(
    'MonthlyTargetsScreen sets target via dialog, updates progress, and navigates months',
    (tester) async {
      final repo = InMemoryTargetRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            targetRepositoryProvider.overrideWithValue(repo),
            liveMonthlyCashflowProvider.overrideWithValue((
              incomes: [
                (
                  date: LocalDate(2026, 12, 10),
                  amount: Money.fromMinor(3500000), // INR 35,000
                ),
              ],
              expenses: [
                (
                  date: LocalDate(2026, 12, 12),
                  amount: Money.fromMinor(1200000), // INR 12,000
                ),
              ],
            )),
          ],
          child: const MaterialApp(
            home: MonthlyTargetsScreen(
              userId: 'u1',
              initialYear: 2026,
              initialMonth: 12,
            ),
          ),
        ),
      );

      expect(find.text('2026-12'), findsOneWidget);
      expect(find.text('Completion: 0.00%'), findsOneWidget);

      // Set monthly target to INR 50,000.
      await tester.tap(find.byTooltip('Set monthly target'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Monthly Income Target'),
        '50000',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.text('Completion: 70.00%'), findsOneWidget);
      expect(find.text('Remaining: 15000.00'), findsOneWidget);

      // Navigate to previous month (2026-11).
      await tester.tap(find.byTooltip('Previous month'));
      await tester.pumpAndSettle();
      expect(find.text('2026-11'), findsOneWidget);
    },
  );
}
