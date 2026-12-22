import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/finance/clock.dart';
import '../../../core/finance/money.dart';
import '../data/target_repository.dart';
import '../domain/monthly_target_models.dart';

/// Canonical provider for monthly income target persistence.
/// Override with `EncryptedTargetStore` at app bootstrap using `DatabaseKeyManager`.
final targetRepositoryProvider = Provider<TargetRepository>(
  (ref) => InMemoryTargetRepository(),
);

/// Read-only snapshot provider supplying income and expense entries from
/// Track A's canonical transaction repository without duplicating storage.
final monthlyCashflowSourceProvider =
    Provider<
      ({
        List<({LocalDate date, Money amount})> incomes,
        List<({LocalDate date, Money amount})> expenses,
      })
    >((ref) => (incomes: const [], expenses: const []));

MonthlyTargetSummary computeUserMonthlySummary({
  required TargetRepository repo,
  required String userId,
  required int year,
  required int month,
  required List<({LocalDate date, Money amount})> incomes,
  required List<({LocalDate date, Money amount})> expenses,
}) {
  final target =
      repo.getTarget(userId, year, month)?.targetAmount ?? Money.zero();
  return MonthlyTargetCalculator.compute(
    year: year,
    month: month,
    target: target,
    incomes: incomes,
    expenses: expenses,
  );
}
