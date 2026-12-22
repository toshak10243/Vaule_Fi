import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/core/finance/clock.dart';
import 'package:valufi_app/core/finance/money.dart';
import 'package:valufi_app/core/storage/finance_session_provider.dart';
import 'package:valufi_app/features/auth/domain/auth_state.dart';
import 'package:valufi_app/features/auth/presentation/auth_controller.dart';
import 'package:valufi_app/features/targets/data/target_repository.dart';
import 'package:valufi_app/features/targets/domain/monthly_target_models.dart';
import 'package:valufi_app/features/transactions/data/finance_repository.dart';
import 'package:valufi_app/features/transactions/domain/finance_models.dart';
import 'package:valufi_app/features/transactions/presentation/finance_providers.dart';

void main() {
  test(
    'liveMonthlyCashflowProvider updates on mutations, excludes transfers, and isolates users',
    () {
      final finRepo = InMemoryFinanceRepository();
      final tgtRepo = InMemoryTargetRepository();
      tgtRepo.saveTarget(
        MonthlyIncomeTarget(
          userId: 'u1',
          year: 2026,
          month: 12,
          targetAmount: Money.fromMinor(5000000),
        ),
      );

      final container = ProviderContainer(
        overrides: [financeRepositoryProvider.overrideWithValue(finRepo)],
      );
      addTearDown(container.dispose);

      // Unauthenticated yields empty cashflow.
      expect(container.read(liveMonthlyCashflowProvider).incomes, isEmpty);

      // Authenticate u1.
      container
          .read(authControllerProvider.notifier)
          .setAuthenticated(
            AuthSessionSummary(
              userId: 'u1',
              sessionId: 's1',
              deviceId: 'd1',
              accessExpiresAt: DateTime.utc(2027, 1, 1),
            ),
          );

      final txDate = LocalDate(2026, 12, 10);
      finRepo.saveTransaction(
        FinanceTransaction(
          id: 't1',
          userId: 'u1',
          accountId: 'a1',
          categoryId: 'c1',
          kind: TransactionKind.income,
          channel: PaymentChannel.digital,
          amount: Money.fromMinor(3500000),
          date: txDate,
        ),
      );
      finRepo.saveTransaction(
        FinanceTransaction(
          id: 't2',
          userId: 'u1',
          accountId: 'a1',
          destinationAccountId: 'a2',
          categoryId: 'c2',
          kind: TransactionKind.transfer,
          channel: PaymentChannel.cash,
          amount: Money.fromMinor(500000),
          date: txDate,
        ),
      );
      container.read(financeRevisionProvider.notifier).bump();

      final cf1 = container.read(liveMonthlyCashflowProvider);
      expect(cf1.incomes.length, 1);
      expect(cf1.incomes.first.amount.minorUnits, 3500000);
      expect(cf1.expenses, isEmpty);

      // Account switch to u2 MUST NOT leak u1's cashflow.
      container
          .read(authControllerProvider.notifier)
          .setAuthenticated(
            AuthSessionSummary(
              userId: 'u2',
              sessionId: 's2',
              deviceId: 'd2',
              accessExpiresAt: DateTime.utc(2027, 1, 1),
            ),
          );
      expect(container.read(liveMonthlyCashflowProvider).incomes, isEmpty);
    },
  );
}
