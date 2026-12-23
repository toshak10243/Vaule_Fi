import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/core/finance/clock.dart';
import 'package:valufi_app/core/finance/money.dart';
import 'package:valufi_app/features/budgets/data/budget_goal_repository.dart';
import 'package:valufi_app/features/budgets/domain/budget_goal_models.dart';
import 'package:valufi_app/features/transactions/data/finance_repository.dart';
import 'package:valufi_app/features/transactions/domain/finance_models.dart';

void main() {
  test(
    'Prompt 167 A4 acceptance scenario: exact budgets, utilization, and savings goals',
    () {
      final finance = InMemoryFinanceRepository();
      finance.saveAccount(
        FinanceAccount(
          id: 'bank-1',
          userId: 'u1',
          name: 'Bank',
          type: FinanceAccountType.bank,
          openingBalance: Money.fromMinor(5000000),
        ),
      );
      finance.saveAccount(
        FinanceAccount(
          id: 'cc-1',
          userId: 'u1',
          name: 'Credit Card',
          type: FinanceAccountType.creditCardLiability,
          openingBalance: Money.zero(),
        ),
      );
      finance.saveAccount(
        FinanceAccount(
          id: 'cash-1',
          userId: 'u1',
          name: 'Cash',
          type: FinanceAccountType.cashWallet,
          openingBalance: Money.zero(),
        ),
      );

      // Food expense: INR 5,000
      finance.saveTransaction(
        FinanceTransaction(
          id: 't1',
          userId: 'u1',
          accountId: 'bank-1',
          categoryId: 'cat-food',
          kind: TransactionKind.expense,
          channel: PaymentChannel.digital,
          amount: Money.fromMinor(500000),
          date: LocalDate(2026, 12, 5),
        ),
      );
      // Travel expense: INR 3,000
      finance.saveTransaction(
        FinanceTransaction(
          id: 't2',
          userId: 'u1',
          accountId: 'bank-1',
          categoryId: 'cat-travel',
          kind: TransactionKind.expense,
          channel: PaymentChannel.digital,
          amount: Money.fromMinor(300000),
          date: LocalDate(2026, 12, 6),
        ),
      );
      // Credit card purchase categorized as food: INR 2,000
      finance.saveTransaction(
        FinanceTransaction(
          id: 't3',
          userId: 'u1',
          accountId: 'cc-1',
          categoryId: 'cat-food',
          kind: TransactionKind.expense,
          channel: PaymentChannel.digital,
          amount: Money.fromMinor(200000),
          date: LocalDate(2026, 12, 7),
        ),
      );
      // Credit card repayment: INR 2,000 (transfer — must be excluded)
      finance.saveTransaction(
        FinanceTransaction(
          id: 't4',
          userId: 'u1',
          accountId: 'bank-1',
          destinationAccountId: 'cc-1',
          categoryId: 'cat-transfer',
          kind: TransactionKind.transfer,
          channel: PaymentChannel.digital,
          amount: Money.fromMinor(200000),
          date: LocalDate(2026, 12, 8),
        ),
      );
      // Internal account transfer: INR 4,000 (transfer — must be excluded)
      finance.saveTransaction(
        FinanceTransaction(
          id: 't5',
          userId: 'u1',
          accountId: 'bank-1',
          destinationAccountId: 'cash-1',
          categoryId: 'cat-transfer',
          kind: TransactionKind.transfer,
          channel: PaymentChannel.cash,
          amount: Money.fromMinor(400000),
          date: LocalDate(2026, 12, 9),
        ),
      );

      final repo = InMemoryBudgetGoalRepository();
      final overall = MonthlyBudget(
        id: 'b-all',
        userId: 'u1',
        year: 2026,
        month: 12,
        limitAmount: Money.fromMinor(2000000),
      );
      final food = MonthlyBudget(
        id: 'b-food',
        userId: 'u1',
        year: 2026,
        month: 12,
        categoryId: 'cat-food',
        limitAmount: Money.fromMinor(800000),
      );
      repo.saveBudget(overall);
      repo.saveBudget(food);

      final overallUtil = repo.budgetUtilization(finance, overall);
      expect(overallUtil.spent.toDecimalString(), '10000.00');
      expect(overallUtil.remaining.toDecimalString(), '10000.00');
      expect(overallUtil.utilizationPercent, 50.0);

      final foodUtil = repo.budgetUtilization(finance, food);
      expect(foodUtil.spent.toDecimalString(), '7000.00');
      expect(foodUtil.remaining.toDecimalString(), '1000.00');
      expect(foodUtil.utilizationPercent, 87.5);

      final goal = SavingsGoal(
        id: 'g-1',
        userId: 'u1',
        name: 'Emergency Fund',
        targetAmount: Money.fromMinor(5000000),
      );
      repo.saveGoal(goal);
      repo.addContribution(
        GoalContribution(
          id: 'c-1',
          userId: 'u1',
          goalId: 'g-1',
          amount: Money.fromMinor(1000000),
          date: LocalDate(2026, 12, 10),
        ),
      );
      repo.addContribution(
        GoalContribution(
          id: 'c-2',
          userId: 'u1',
          goalId: 'g-1',
          amount: Money.fromMinor(500000),
          date: LocalDate(2026, 12, 11),
        ),
      );
      // Duplicate contribution ID must not double-count.
      repo.addContribution(
        GoalContribution(
          id: 'c-2',
          userId: 'u1',
          goalId: 'g-1',
          amount: Money.fromMinor(500000),
          date: LocalDate(2026, 12, 11),
        ),
      );

      final progress = BudgetGoalCalculator.computeGoal(
        goal: goal,
        contributions: repo.listContributions('u1', 'g-1'),
      );
      expect(progress.allocated.toDecimalString(), '15000.00');
      expect(progress.remaining.toDecimalString(), '35000.00');
      expect(progress.completionBps, 3000);
      // Goal allocations must not inflate expense totals.
      expect(finance.calculateTotalExpense('u1').toDecimalString(), '10000.00');
    },
  );
}
