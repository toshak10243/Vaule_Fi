import '../../../core/finance/clock.dart';
import '../../../core/finance/money.dart';
import '../../security/data/locked_access_guard.dart';
import '../../transactions/data/finance_repository.dart';
import '../../transactions/domain/finance_models.dart';
import '../domain/budget_goal_models.dart';

class BudgetGoalCalculator {
  static BudgetUtilization computeBudget({
    required MonthlyBudget budget,
    required List<FinanceTransaction> transactions,
  }) {
    final start = LocalDate(budget.year, budget.month, 1);
    final end = budget.month == 12
        ? LocalDate(budget.year + 1, 1, 1)
        : LocalDate(budget.year, budget.month + 1, 1);
    final range = DateRange(startInclusive: start, endExclusive: end);

    var spentMinor = 0;
    for (final tx in transactions) {
      if (tx.userId != budget.userId) continue;
      if (tx.kind != TransactionKind.expense) continue;
      if (!range.contains(tx.date)) continue;
      if (budget.categoryId != null && tx.categoryId != budget.categoryId) {
        continue;
      }
      spentMinor += tx.amount.minorUnits;
    }

    final limitMinor = budget.limitAmount.minorUnits;
    final remainingMinor = limitMinor > spentMinor
        ? limitMinor - spentMinor
        : 0;
    final overspentMinor = spentMinor > limitMinor
        ? spentMinor - limitMinor
        : 0;
    final bps = limitMinor == 0 ? 0 : (spentMinor * 10000) ~/ limitMinor;

    return BudgetUtilization(
      limit: budget.limitAmount,
      spent: Money.fromMinor(spentMinor),
      remaining: Money.fromMinor(remainingMinor),
      overspent: Money.fromMinor(overspentMinor),
      utilizationBps: bps,
    );
  }

  static SavingsGoalProgress computeGoal({
    required SavingsGoal goal,
    required List<GoalContribution> contributions,
  }) {
    final seenIds = <String>{};
    var allocatedMinor = 0;
    for (final c in contributions) {
      if (c.userId != goal.userId || c.goalId != goal.id) continue;
      if (!seenIds.add(c.id)) continue;
      allocatedMinor += c.amount.minorUnits;
    }
    final targetMinor = goal.targetAmount.minorUnits;
    final remainingMinor = targetMinor > allocatedMinor
        ? targetMinor - allocatedMinor
        : 0;
    final bps = targetMinor == 0 ? 0 : (allocatedMinor * 10000) ~/ targetMinor;
    return SavingsGoalProgress(
      target: goal.targetAmount,
      allocated: Money.fromMinor(allocatedMinor),
      remaining: Money.fromMinor(remainingMinor),
      completionBps: bps,
    );
  }
}

class InMemoryBudgetGoalRepository {
  InMemoryBudgetGoalRepository({LockedAccessGuard? guard}) : _guard = guard;

  final LockedAccessGuard? _guard;
  final Map<String, MonthlyBudget> _budgets = {};
  final Map<String, SavingsGoal> _goals = {};
  final Map<String, GoalContribution> _contributions = {};

  void saveBudget(MonthlyBudget budget) {
    _guard?.requireUnlocked();
    if (budget.limitAmount.minorUnits < 0) {
      throw ArgumentError('Budget limit cannot be negative.');
    }
    _budgets[budget.id] = budget;
  }

  List<MonthlyBudget> listBudgets(String userId) {
    _guard?.requireUnlocked();
    return _budgets.values
        .where((b) => b.userId == userId)
        .toList(growable: false);
  }

  void saveGoal(SavingsGoal goal) {
    _guard?.requireUnlocked();
    if (goal.targetAmount.minorUnits <= 0) {
      throw ArgumentError('Goal target must be positive.');
    }
    _goals[goal.id] = goal;
  }

  List<SavingsGoal> listGoals(String userId) {
    _guard?.requireUnlocked();
    return _goals.values
        .where((g) => g.userId == userId)
        .toList(growable: false);
  }

  void addContribution(GoalContribution contribution) {
    _guard?.requireUnlocked();
    if (contribution.amount.minorUnits <= 0) {
      throw ArgumentError('Contribution amount must be positive.');
    }
    final goal = _goals[contribution.goalId];
    if (goal == null || goal.userId != contribution.userId) {
      throw StateError('Goal not found for user.');
    }
    if (_contributions.containsKey(contribution.id)) return;
    _contributions[contribution.id] = contribution;
  }

  List<GoalContribution> listContributions(String userId, String goalId) {
    _guard?.requireUnlocked();
    return _contributions.values
        .where((c) => c.userId == userId && c.goalId == goalId)
        .toList(growable: false);
  }

  BudgetUtilization budgetUtilization(
    FinanceRepository financeRepo,
    MonthlyBudget budget,
  ) {
    _guard?.requireUnlocked();
    return BudgetGoalCalculator.computeBudget(
      budget: budget,
      transactions: financeRepo.listTransactions(budget.userId),
    );
  }
}
