import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/core/finance/clock.dart';
import 'package:valufi_app/core/finance/money.dart';
import 'package:valufi_app/features/targets/data/target_repository.dart';
import 'package:valufi_app/features/targets/domain/monthly_target_models.dart';

void main() {
  test('handles leap year February, date-wise earnings, and savings', () {
    final summary = MonthlyTargetCalculator.compute(
      year: 2024,
      month: 2,
      target: Money.fromMinor(100000), // ₹1,000.00
      incomes: [
        (date: LocalDate(2024, 2, 10), amount: Money.fromMinor(30000)),
        (date: LocalDate(2024, 2, 29), amount: Money.fromMinor(45000)),
        // Outside February — must be excluded.
        (date: LocalDate(2024, 3, 1), amount: Money.fromMinor(99999)),
      ],
      expenses: [
        (date: LocalDate(2024, 2, 15), amount: Money.fromMinor(25000)),
      ],
    );

    expect(summary.totalIncome.minorUnits, 75000);
    expect(summary.totalExpense.minorUnits, 25000);
    expect(summary.savings.minorUnits, 50000);
    expect(summary.remainingToTarget.minorUnits, 25000);
    expect(summary.completionBasisPoints, 7500);
    expect(summary.dailyEarnings[LocalDate(2024, 2, 29)]?.minorUnits, 45000);
  });

  test('handles zero target and overachievement without float errors', () {
    final zeroTarget = MonthlyTargetCalculator.compute(
      year: 2026,
      month: 12,
      target: Money.zero(),
      incomes: [(date: LocalDate(2026, 12, 1), amount: Money.fromMinor(10000))],
      expenses: const [],
    );
    expect(zeroTarget.completionBasisPoints, 0);
    expect(zeroTarget.remainingToTarget.minorUnits, 0);

    final over = MonthlyTargetCalculator.compute(
      year: 2026,
      month: 12,
      target: Money.fromMinor(100000),
      incomes: [
        (date: LocalDate(2026, 12, 5), amount: Money.fromMinor(125000)),
      ],
      expenses: const [],
    );
    expect(over.remainingToTarget.minorUnits, 0);
    expect(over.completionBasisPoints, 12500);
  });

  test('InMemoryTargetRepository isolates targets by userId', () {
    final repo = InMemoryTargetRepository();
    repo.saveTarget(
      MonthlyIncomeTarget(
        userId: 'u1',
        year: 2026,
        month: 12,
        targetAmount: Money.fromMinor(500000),
      ),
    );
    expect(repo.getTarget('u1', 2026, 12)?.targetAmount.minorUnits, 500000);
    expect(repo.getTarget('u2', 2026, 12), isNull);
  });
}
