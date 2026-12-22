import '../../../core/finance/clock.dart';
import '../../../core/finance/money.dart';
import '../domain/monthly_target_models.dart';

abstract class TargetRepository {
  void saveTarget(MonthlyIncomeTarget target);
  MonthlyIncomeTarget? getTarget(String userId, int year, int month);
  List<MonthlyIncomeTarget> listTargets(String userId);
}

class InMemoryTargetRepository implements TargetRepository {
  final Map<String, MonthlyIncomeTarget> _targets = {};

  String _key(String userId, int year, int month) => '$userId:$year-$month';

  @override
  void saveTarget(MonthlyIncomeTarget target) {
    if (target.targetAmount.minorUnits < 0) {
      throw ArgumentError('Target amount cannot be negative.');
    }
    _targets[_key(target.userId, target.year, target.month)] = target;
  }

  @override
  MonthlyIncomeTarget? getTarget(String userId, int year, int month) =>
      _targets[_key(userId, year, month)];

  @override
  List<MonthlyIncomeTarget> listTargets(String userId) =>
      _targets.values.where((t) => t.userId == userId).toList(growable: false);
}

/// Computes exact integer monthly target, remaining amount, completion bps,
/// savings, and date-wise earnings from read-only transaction snapshots.
class MonthlyTargetCalculator {
  static MonthlyTargetSummary compute({
    required int year,
    required int month,
    required Money target,
    required List<({LocalDate date, Money amount})> incomes,
    required List<({LocalDate date, Money amount})> expenses,
  }) {
    final start = LocalDate(year, month, 1);
    final end = month == 12
        ? LocalDate(year + 1, 1, 1)
        : LocalDate(year, month + 1, 1);
    final range = DateRange(startInclusive: start, endExclusive: end);
    var totalIncome = Money.zero();
    final daily = <LocalDate, Money>{};

    for (final item in incomes) {
      if (!range.contains(item.date)) continue;
      totalIncome = totalIncome + item.amount;
      daily[item.date] = (daily[item.date] ?? Money.zero()) + item.amount;
    }

    var totalExpense = Money.zero();
    for (final item in expenses) {
      if (!range.contains(item.date)) continue;
      totalExpense = totalExpense + item.amount;
    }

    final savings = totalIncome - totalExpense;
    final remainingMinor = target.minorUnits - totalIncome.minorUnits;
    final remaining = Money.fromMinor(remainingMinor > 0 ? remainingMinor : 0);

    final completionBps = target.minorUnits == 0
        ? 0
        : (totalIncome.minorUnits * 10000) ~/ target.minorUnits;

    return MonthlyTargetSummary(
      year: year,
      month: month,
      target: target,
      totalIncome: totalIncome,
      totalExpense: totalExpense,
      savings: savings,
      remainingToTarget: remaining,
      completionBasisPoints: completionBps,
      dailyEarnings: daily,
    );
  }
}
