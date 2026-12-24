import '../../../core/finance/clock.dart';
import '../../../core/finance/money.dart';

class MonthlyBudget {
  const MonthlyBudget({
    required this.id,
    required this.userId,
    required this.year,
    required this.month,
    required this.limitAmount,
    this.categoryId,
    this.warningThresholdBps = 8000,
    this.isArchived = false,
  });

  final String id;
  final String userId;
  final int year;
  final int month;
  final Money limitAmount;

  /// Null represents the overall monthly spending budget.
  final String? categoryId;
  final int warningThresholdBps;
  final bool isArchived;
}

class BudgetUtilization {
  const BudgetUtilization({
    required this.limit,
    required this.spent,
    required this.remaining,
    required this.overspent,
    required this.utilizationBps,
  });

  final Money limit;
  final Money spent;
  final Money remaining;
  final Money overspent;
  final int utilizationBps;

  double get utilizationPercent => utilizationBps / 100.0;
}

class SavingsGoal {
  const SavingsGoal({
    required this.id,
    required this.userId,
    required this.name,
    required this.targetAmount,
    this.targetDate,
    this.isArchived = false,
  });

  final String id;
  final String userId;
  final String name;
  final Money targetAmount;
  final LocalDate? targetDate;
  final bool isArchived;
}

class GoalContribution {
  const GoalContribution({
    required this.id,
    required this.userId,
    required this.goalId,
    required this.amount,
    required this.date,
    this.linkedTransferId,
  });

  final String id;
  final String userId;
  final String goalId;
  final Money amount;
  final LocalDate date;
  final String? linkedTransferId;
}

class SavingsGoalProgress {
  const SavingsGoalProgress({
    required this.target,
    required this.allocated,
    required this.remaining,
    required this.completionBps,
  });

  final Money target;
  final Money allocated;
  final Money remaining;
  final int completionBps;

  bool get isCompleted => allocated.minorUnits >= target.minorUnits;
}
