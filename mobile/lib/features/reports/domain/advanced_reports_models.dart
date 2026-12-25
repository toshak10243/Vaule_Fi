import '../../../core/finance/clock.dart';
import '../../../core/finance/currency.dart';
import '../../../core/finance/money.dart';
import '../../transactions/data/finance_repository.dart';
import '../../transactions/domain/finance_models.dart';

/// Period granularity for advanced financial reports.
enum ReportPeriodType { monthly, yearly, custom }

/// Filter specifying the primary reporting window and an optional comparison window.
class ReportPeriodFilter {
  const ReportPeriodFilter({
    required this.type,
    required this.range,
    this.comparisonRange,
  });

  final ReportPeriodType type;
  final DateRange range;
  final DateRange? comparisonRange;

  factory ReportPeriodFilter.monthly({
    required int year,
    required int month,
    bool includePreviousPeriod = false,
  }) {
    DateRange monthRange(int y, int m) {
      final nextY = m == 12 ? y + 1 : y;
      final nextM = m == 12 ? 1 : m + 1;
      return DateRange(
        startInclusive: LocalDate(y, m, 1),
        endExclusive: LocalDate(nextY, nextM, 1),
      );
    }

    final range = monthRange(year, month);
    DateRange? comparison;
    if (includePreviousPeriod) {
      final prevYear = month == 1 ? year - 1 : year;
      final prevMonth = month == 1 ? 12 : month - 1;
      comparison = monthRange(prevYear, prevMonth);
    }
    return ReportPeriodFilter(
      type: ReportPeriodType.monthly,
      range: range,
      comparisonRange: comparison,
    );
  }

  factory ReportPeriodFilter.yearly({
    required int year,
    bool includePreviousPeriod = false,
  }) {
    final range = DateRange(
      startInclusive: LocalDate(year, 1, 1),
      endExclusive: LocalDate(year + 1, 1, 1),
    );
    final comparison = includePreviousPeriod
        ? DateRange(
            startInclusive: LocalDate(year - 1, 1, 1),
            endExclusive: LocalDate(year, 1, 1),
          )
        : null;
    return ReportPeriodFilter(
      type: ReportPeriodType.yearly,
      range: range,
      comparisonRange: comparison,
    );
  }

  factory ReportPeriodFilter.custom({
    required DateRange range,
    DateRange? comparisonRange,
  }) {
    return ReportPeriodFilter(
      type: ReportPeriodType.custom,
      range: range,
      comparisonRange: comparisonRange,
    );
  }
}

/// Exact integer cash-flow summary for a reporting period.
/// Internal transfers are excluded from income and expense totals.
class CashFlowReport {
  const CashFlowReport({
    required this.totalIncome,
    required this.totalExpense,
    required this.netCashFlow,
    required this.transferExcludedCount,
    this.previousIncome,
    this.previousExpense,
    this.previousNetCashFlow,
  });

  final Money totalIncome;
  final Money totalExpense;
  final Money netCashFlow;
  final int transferExcludedCount;
  final Money? previousIncome;
  final Money? previousExpense;
  final Money? previousNetCashFlow;

  Money? get incomeDelta =>
      previousIncome == null ? null : totalIncome - previousIncome!;

  Money? get expenseDelta =>
      previousExpense == null ? null : totalExpense - previousExpense!;

  Money? get netCashFlowDelta =>
      previousNetCashFlow == null ? null : netCashFlow - previousNetCashFlow!;
}

/// Aggregated income or expense total for a single category.
class CategoryBreakdownItem {
  const CategoryBreakdownItem({
    required this.categoryId,
    required this.categoryName,
    required this.kind,
    required this.total,
    required this.transactionCount,
    required this.basisPoints,
  });

  final String categoryId;
  final String categoryName;
  final TransactionKind kind;
  final Money total;
  final int transactionCount;

  /// Exact integer share in basis points (10000 = 100.00%).
  final int basisPoints;
}

/// Aggregated transaction volume grouped by payment channel (cash vs digital).
class PaymentChannelItem {
  const PaymentChannelItem({
    required this.channel,
    required this.incomeTotal,
    required this.expenseTotal,
    required this.transactionCount,
  });

  final PaymentChannel channel;
  final Money incomeTotal;
  final Money expenseTotal;
  final int transactionCount;

  Money get netTotal => incomeTotal - expenseTotal;
}

/// Point-in-time net worth snapshot using exact integer minor units.
class NetWorthPoint {
  const NetWorthPoint({
    required this.date,
    required this.assets,
    required this.liabilities,
  });

  final LocalDate date;
  final Money assets;
  final Money liabilities;

  Money get netWorth => assets - liabilities;
}

/// Comparison of budgeted amount against actual spending for a category.
class BudgetVsActualItem {
  const BudgetVsActualItem({
    required this.categoryId,
    required this.categoryName,
    required this.budgeted,
    required this.actual,
  });

  final String categoryId;
  final String categoryName;
  final Money budgeted;
  final Money actual;

  Money get variance => budgeted - actual;
  bool get isOverBudget => actual > budgeted;
}

/// Full output produced by [AdvancedFinancialReportEngine].
class AdvancedFinancialReport {
  const AdvancedFinancialReport({
    required this.filter,
    required this.cashFlow,
    required this.expenseCategories,
    required this.incomeCategories,
    required this.channelBreakdown,
    required this.transactionCount,
  });

  final ReportPeriodFilter filter;
  final CashFlowReport cashFlow;
  final List<CategoryBreakdownItem> expenseCategories;
  final List<CategoryBreakdownItem> incomeCategories;
  final List<PaymentChannelItem> channelBreakdown;
  final int transactionCount;

  bool get isEmpty => transactionCount == 0;
}

/// Pure exact-integer engine that computes advanced financial reports from [FinanceRepository].
///
/// Floating-point (`double`) is NEVER used for monetary calculations.
class AdvancedFinancialReportEngine {
  const AdvancedFinancialReportEngine({this.currency = Currency.inr});

  final Currency currency;

  AdvancedFinancialReport generate({
    required FinanceRepository repository,
    required String userId,
    required ReportPeriodFilter filter,
  }) {
    final transactions = repository.listTransactions(
      userId,
      range: filter.range,
    );
    final categories = {
      for (final c in repository.listCategories(userId)) c.id: c,
    };

    var totalIncome = Money.zero(currency: currency);
    var totalExpense = Money.zero(currency: currency);
    var transferExcludedCount = 0;

    final expenseByCategory = <String, Money>{};
    final expenseCountByCategory = <String, int>{};
    final incomeByCategory = <String, Money>{};
    final incomeCountByCategory = <String, int>{};

    final channelIncome = <PaymentChannel, Money>{
      for (final ch in PaymentChannel.values)
        ch: Money.zero(currency: currency),
    };
    final channelExpense = <PaymentChannel, Money>{
      for (final ch in PaymentChannel.values)
        ch: Money.zero(currency: currency),
    };
    final channelCount = <PaymentChannel, int>{
      for (final ch in PaymentChannel.values) ch: 0,
    };

    for (final tx in transactions) {
      if (tx.kind == TransactionKind.transfer) {
        transferExcludedCount++;
        continue;
      }

      channelCount[tx.channel] = (channelCount[tx.channel] ?? 0) + 1;

      if (tx.kind == TransactionKind.income) {
        totalIncome = totalIncome + tx.amount;
        incomeByCategory[tx.categoryId] =
            (incomeByCategory[tx.categoryId] ??
                Money.zero(currency: currency)) +
            tx.amount;
        incomeCountByCategory[tx.categoryId] =
            (incomeCountByCategory[tx.categoryId] ?? 0) + 1;
        channelIncome[tx.channel] = channelIncome[tx.channel]! + tx.amount;
      } else if (tx.kind == TransactionKind.expense) {
        totalExpense = totalExpense + tx.amount;
        expenseByCategory[tx.categoryId] =
            (expenseByCategory[tx.categoryId] ??
                Money.zero(currency: currency)) +
            tx.amount;
        expenseCountByCategory[tx.categoryId] =
            (expenseCountByCategory[tx.categoryId] ?? 0) + 1;
        channelExpense[tx.channel] = channelExpense[tx.channel]! + tx.amount;
      }
    }

    Money? prevIncome;
    Money? prevExpense;
    Money? prevNet;
    if (filter.comparisonRange != null) {
      final compTx = repository.listTransactions(
        userId,
        range: filter.comparisonRange,
      );
      var cIncome = Money.zero(currency: currency);
      var cExpense = Money.zero(currency: currency);
      for (final tx in compTx) {
        if (tx.kind == TransactionKind.income) {
          cIncome = cIncome + tx.amount;
        } else if (tx.kind == TransactionKind.expense) {
          cExpense = cExpense + tx.amount;
        }
      }
      prevIncome = cIncome;
      prevExpense = cExpense;
      prevNet = cIncome - cExpense;
    }

    final cashFlow = CashFlowReport(
      totalIncome: totalIncome,
      totalExpense: totalExpense,
      netCashFlow: totalIncome - totalExpense,
      transferExcludedCount: transferExcludedCount,
      previousIncome: prevIncome,
      previousExpense: prevExpense,
      previousNetCashFlow: prevNet,
    );

    List<CategoryBreakdownItem> buildBreakdown(
      Map<String, Money> totals,
      Map<String, int> counts,
      TransactionKind kind,
      Money grandTotal,
    ) {
      final items = <CategoryBreakdownItem>[];
      for (final entry in totals.entries) {
        final bps = grandTotal.minorUnits > 0
            ? (entry.value.minorUnits * 10000) ~/ grandTotal.minorUnits
            : 0;
        items.add(
          CategoryBreakdownItem(
            categoryId: entry.key,
            categoryName: categories[entry.key]?.name ?? entry.key,
            kind: kind,
            total: entry.value,
            transactionCount: counts[entry.key] ?? 0,
            basisPoints: bps,
          ),
        );
      }
      items.sort((a, b) => b.total.compareTo(a.total));
      return items;
    }

    final channelBreakdown = [
      for (final ch in PaymentChannel.values)
        PaymentChannelItem(
          channel: ch,
          incomeTotal: channelIncome[ch]!,
          expenseTotal: channelExpense[ch]!,
          transactionCount: channelCount[ch]!,
        ),
    ];

    return AdvancedFinancialReport(
      filter: filter,
      cashFlow: cashFlow,
      expenseCategories: buildBreakdown(
        expenseByCategory,
        expenseCountByCategory,
        TransactionKind.expense,
        totalExpense,
      ),
      incomeCategories: buildBreakdown(
        incomeByCategory,
        incomeCountByCategory,
        TransactionKind.income,
        totalIncome,
      ),
      channelBreakdown: channelBreakdown,
      transactionCount: transactions.length,
    );
  }
}
