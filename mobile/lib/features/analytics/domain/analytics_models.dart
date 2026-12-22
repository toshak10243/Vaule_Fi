import '../../../core/finance/clock.dart';
import '../../../core/finance/money.dart';
import '../../transactions/domain/finance_models.dart';

class MonthlyAnalyticsSummary {
  const MonthlyAnalyticsSummary({
    required this.year,
    required this.month,
    required this.totalIncome,
    required this.totalExpense,
    required this.savings,
    required this.cashExpense,
    required this.digitalExpense,
    required this.expenseByCategory,
  });

  final int year;
  final int month;
  final Money totalIncome;
  final Money totalExpense;
  final Money savings;
  final Money cashExpense;
  final Money digitalExpense;
  final Map<String, Money> expenseByCategory;
}

class StatementSnapshot {
  const StatementSnapshot({
    required this.range,
    required this.transactions,
    required this.totalIncome,
    required this.totalExpense,
    required this.netSavings,
  });

  final DateRange range;
  final List<FinanceTransaction> transactions;
  final Money totalIncome;
  final Money totalExpense;
  final Money netSavings;
}
