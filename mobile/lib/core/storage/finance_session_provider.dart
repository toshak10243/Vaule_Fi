import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/presentation/auth_controller.dart';
import '../../features/targets/data/target_repository.dart';
import '../../features/targets/domain/monthly_target_models.dart';
import '../../features/targets/presentation/target_providers.dart';
import '../../features/transactions/domain/finance_models.dart';
import '../../features/transactions/presentation/finance_providers.dart';
import '../finance/clock.dart';
import '../finance/money.dart';

class FinanceRevisionNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state = state + 1;
}

/// Incremented after any transaction mutation so dependent monthly target
/// summaries automatically recalculate without restarting the application.
final financeRevisionProvider = NotifierProvider<FinanceRevisionNotifier, int>(
  FinanceRevisionNotifier.new,
);

/// Live read-only cashflow stream derived from the canonical transaction
/// repository for the currently authenticated user. Transfers are excluded.
final liveMonthlyCashflowProvider =
    Provider<
      ({
        List<({LocalDate date, Money amount})> incomes,
        List<({LocalDate date, Money amount})> expenses,
      })
    >((ref) {
      ref.watch(financeRevisionProvider);
      final userId = ref.watch(authControllerProvider).session?.userId;
      if (userId == null || userId.isEmpty) {
        return (incomes: const [], expenses: const []);
      }
      final repo = ref.watch(financeRepositoryProvider);
      final incomes = repo
          .listTransactions(userId, kind: TransactionKind.income)
          .map((t) => (date: t.date, amount: t.amount))
          .toList(growable: false);
      final expenses = repo
          .listTransactions(userId, kind: TransactionKind.expense)
          .map((t) => (date: t.date, amount: t.amount))
          .toList(growable: false);
      return (incomes: incomes, expenses: expenses);
    });

/// Live monthly target summary bound to the authenticated user, target repo,
/// and canonical transaction repository.
MonthlyTargetSummary watchLiveMonthlySummary({
  required WidgetRef ref,
  required int year,
  required int month,
}) {
  final userId = ref.watch(authControllerProvider).session?.userId ?? '';
  final targetRepo = ref.watch(targetRepositoryProvider);
  final cashflow = ref.watch(liveMonthlyCashflowProvider);
  final target = userId.isEmpty
      ? Money.zero()
      : (targetRepo.getTarget(userId, year, month)?.targetAmount ??
            Money.zero());
  return MonthlyTargetCalculator.compute(
    year: year,
    month: month,
    target: target,
    incomes: cashflow.incomes,
    expenses: cashflow.expenses,
  );
}
