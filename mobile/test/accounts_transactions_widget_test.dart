import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/features/security/presentation/app_lock_controller.dart';
import 'package:valufi_app/features/transactions/data/finance_repository.dart';
import 'package:valufi_app/features/transactions/presentation/accounts_transactions_screen.dart';
import 'package:valufi_app/features/transactions/presentation/finance_providers.dart';

class _UnlockedAppLockController extends AppLockController {
  @override
  AppLockState build() => const AppLockState(status: AppLockStatus.unlocked);
}

void main() {
  testWidgets(
    'AccountsTransactionsScreen adds account, records income, and deletes with confirmation',
    (tester) async {
      final repo = InMemoryFinanceRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            financeRepositoryProvider.overrideWithValue(repo),
            appLockControllerProvider.overrideWith(
              _UnlockedAppLockController.new,
            ),
          ],
          child: const MaterialApp(
            home: AccountsTransactionsScreen(userId: 'u1'),
          ),
        ),
      );

      expect(find.text('No accounts yet.'), findsOneWidget);

      // 1. Add Bank Account with INR 10,000 opening balance.
      await tester.tap(find.byTooltip('Add account'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Account Name'),
        'Main Bank',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Opening Balance'),
        '10000',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.text('Main Bank'), findsOneWidget);
      expect(find.text('10000.00'), findsOneWidget);

      // 2. Record INR 3,500 income transaction.
      await tester.tap(find.byTooltip('Record transaction'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Amount'), '3500');
      await tester.enterText(
        find.widgetWithText(TextField, 'Remarks'),
        'Freelance',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.text('Freelance'), findsOneWidget);
      expect(find.text('13500.00'), findsOneWidget);

      // 3. Delete transaction with confirmation.
      await tester.tap(find.byTooltip('Delete transaction'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      expect(find.text('Freelance'), findsNothing);
      expect(find.text('10000.00'), findsOneWidget);
    },
  );
}
