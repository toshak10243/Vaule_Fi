import '../../../core/finance/clock.dart';
import '../../../core/finance/money.dart';
import '../../transactions/domain/finance_models.dart';
import '../domain/analytics_models.dart';

/// Pure integer-arithmetic analytics and statement engine.
/// Excludes internal transfers from income and expense totals.
class AnalyticsEngine {
  static MonthlyAnalyticsSummary computeMonthly({
    required String userId,
    required int year,
    required int month,
    required List<FinanceTransaction> transactions,
  }) {
    final start = LocalDate(year, month, 1);
    final end = month == 12
        ? LocalDate(year + 1, 1, 1)
        : LocalDate(year, month + 1, 1);
    final range = DateRange(startInclusive: start, endExclusive: end);

    var totalIncome = Money.zero();
    var totalExpense = Money.zero();
    var cashExpense = Money.zero();
    var digitalExpense = Money.zero();
    final byCategory = <String, Money>{};

    for (final tx in transactions) {
      if (tx.userId != userId || !range.contains(tx.date)) continue;
      if (tx.kind == TransactionKind.income) {
        totalIncome = totalIncome + tx.amount;
      } else if (tx.kind == TransactionKind.expense) {
        totalExpense = totalExpense + tx.amount;
        if (tx.channel == PaymentChannel.cash) {
          cashExpense = cashExpense + tx.amount;
        } else {
          digitalExpense = digitalExpense + tx.amount;
        }
        byCategory[tx.categoryId] =
            (byCategory[tx.categoryId] ?? Money.zero()) + tx.amount;
      }
      // Transfers are intentionally excluded from income and expense totals.
    }

    return MonthlyAnalyticsSummary(
      year: year,
      month: month,
      totalIncome: totalIncome,
      totalExpense: totalExpense,
      savings: totalIncome - totalExpense,
      cashExpense: cashExpense,
      digitalExpense: digitalExpense,
      expenseByCategory: byCategory,
    );
  }

  static StatementSnapshot buildStatement({
    required String userId,
    required DateRange range,
    required List<FinanceTransaction> transactions,
  }) {
    final filtered = transactions
        .where((tx) => tx.userId == userId && range.contains(tx.date))
        .toList(growable: false);

    var income = Money.zero();
    var expense = Money.zero();
    for (final tx in filtered) {
      if (tx.kind == TransactionKind.income) {
        income = income + tx.amount;
      } else if (tx.kind == TransactionKind.expense) {
        expense = expense + tx.amount;
      }
    }

    return StatementSnapshot(
      range: range,
      transactions: filtered,
      totalIncome: income,
      totalExpense: expense,
      netSavings: income - expense,
    );
  }

  /// Separates asset account balances (`bank`, `cashWallet`) from liability
  /// accounts (`creditCardLiability`) using exact integer minor-unit math.
  static ({Money assets, Money liabilities, Money netAssets}) computeNetWorth({
    required String userId,
    required List<FinanceAccount> accounts,
    required Money Function(String accountId) balanceOf,
  }) {
    var assets = 0;
    var liabilities = 0;
    for (final a in accounts) {
      if (a.userId != userId) continue;
      final bal = balanceOf(a.id).minorUnits;
      if (a.type == FinanceAccountType.creditCardLiability) {
        liabilities += bal < 0 ? -bal : 0;
      } else {
        assets += bal;
      }
    }
    return (
      assets: Money.fromMinor(assets),
      liabilities: Money.fromMinor(liabilities),
      netAssets: Money.fromMinor(assets - liabilities),
    );
  }
}
