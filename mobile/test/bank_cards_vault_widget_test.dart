import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/core/finance/money.dart';
import 'package:valufi_app/features/security/domain/app_lock_models.dart';
import 'package:valufi_app/features/security/presentation/app_lock_controller.dart';
import 'package:valufi_app/features/transactions/data/finance_repository.dart';
import 'package:valufi_app/features/transactions/domain/finance_models.dart';
import 'package:valufi_app/features/transactions/presentation/finance_providers.dart';
import 'package:valufi_app/features/vault/data/bank_card_providers.dart';
import 'package:valufi_app/features/vault/data/bank_card_repository.dart';
import 'package:valufi_app/features/vault/presentation/bank_cards_vault_screen.dart';

class _UnlockedAppLockController extends AppLockController {
  @override
  AppLockState build() => AppLockState(
    status: AppLockStatus.unlocked,
    grant: FreshReauthGrant(
      userId: 'u1',
      expiresAtUtc: DateTime.now().toUtc().add(const Duration(minutes: 5)),
    ),
  );
}

void main() {
  testWidgets(
    'BankCardsVaultScreen links canonical account via BankCardService and archives',
    (tester) async {
      final financeRepo = InMemoryFinanceRepository();
      financeRepo.saveAccount(
        FinanceAccount(
          id: 'acc-1',
          userId: 'u1',
          name: 'Primary Bank',
          type: FinanceAccountType.bank,
          openingBalance: Money.zero(),
        ),
      );
      final vaultRepo = InMemoryBankCardRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            financeRepositoryProvider.overrideWithValue(financeRepo),
            bankCardRepositoryProvider.overrideWithValue(vaultRepo),
            appLockControllerProvider.overrideWith(
              _UnlockedAppLockController.new,
            ),
          ],
          child: const MaterialApp(home: BankCardsVaultScreen(userId: 'u1')),
        ),
      );

      expect(find.text('No bank references added yet.'), findsOneWidget);
      expect(find.text('No cards added yet.'), findsOneWidget);

      // Add bank reference linked to canonical account acc-1
      await tester.tap(find.text('Add Bank'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Bank name'),
        'HDFC Bank',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Holder display name'),
        'Aarav',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Last 4 digits'),
        '4321',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.text('HDFC Bank'), findsOneWidget);
      expect(find.text('Aarav · •••• 4321'), findsOneWidget);
      expect(
        vaultRepo.listBankReferences('u1').single.financeAccountId,
        'acc-1',
      );

      // Archive bank reference
      await tester.tap(find.byTooltip('Archive bank reference'));
      await tester.pumpAndSettle();
      expect(find.text('No bank references added yet.'), findsOneWidget);
    },
  );
}
