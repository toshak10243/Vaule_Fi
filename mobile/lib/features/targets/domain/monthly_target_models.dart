import '../../../core/finance/clock.dart';
import '../../../core/finance/money.dart';

class MonthlyIncomeTarget {
  const MonthlyIncomeTarget({
    required this.userId,
    required this.year,
    required this.month,
    required this.targetAmount,
  });

  final String userId;
  final int year;
  final int month;
  final Money targetAmount;
}

class MonthlyTargetSummary {
  const MonthlyTargetSummary({
    required this.year,
    required this.month,
    required this.target,
    required this.totalIncome,
    required this.totalExpense,
    required this.savings,
    required this.remainingToTarget,
    required this.completionBasisPoints,
    required this.dailyEarnings,
  });

  final int year;
  final int month;
  final Money target;
  final Money totalIncome;
  final Money totalExpense;
  final Money savings;
  final Money remainingToTarget;

  /// Completion in integer basis points (10000 = 100.00%) to avoid float math.
  final int completionBasisPoints;
  final Map<LocalDate, Money> dailyEarnings;

  double get completionPercent => completionBasisPoints / 100.0;
}
