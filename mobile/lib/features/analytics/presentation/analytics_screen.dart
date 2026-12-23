import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/finance/clock.dart';
import '../../../core/finance/money.dart';
import '../../../core/storage/finance_session_provider.dart';
import '../../targets/data/target_repository.dart';
import '../../targets/presentation/target_providers.dart';
import '../../transactions/presentation/finance_providers.dart';
import '../data/analytics_engine.dart';
import '../data/pdf_export_adapter.dart';
import '../data/pdf_statement_generator.dart';

enum _StatementPeriod { monthly, weekly }

/// Functional Analytics & Statements screen with income/expense visual bars,
/// monthly target progress, category breakdown, weekly/monthly statement
/// selector, date-wise preview, and local PDF export.
class AnalyticsStatementsScreen extends ConsumerStatefulWidget {
  const AnalyticsStatementsScreen({
    required this.userId,
    required this.initialYear,
    required this.initialMonth,
    super.key,
  });

  final String userId;
  final int initialYear;
  final int initialMonth;

  @override
  ConsumerState<AnalyticsStatementsScreen> createState() =>
      _AnalyticsStatementsScreenState();
}

class _AnalyticsStatementsScreenState
    extends ConsumerState<AnalyticsStatementsScreen> {
  late int _year;
  late int _month;
  _StatementPeriod _period = _StatementPeriod.monthly;

  @override
  void initState() {
    super.initState();
    _year = widget.initialYear;
    _month = widget.initialMonth;
  }

  void _shiftMonth(int delta) {
    final next = DateTime.utc(_year, _month + delta, 1);
    setState(() {
      _year = next.year;
      _month = next.month;
    });
  }

  DateRange _currentRange() {
    final start = LocalDate(_year, _month, 1);
    if (_period == _StatementPeriod.weekly) {
      return DateRange(startInclusive: start, endExclusive: start.addDays(7));
    }
    final end = _month == 12
        ? LocalDate(_year + 1, 1, 1)
        : LocalDate(_year, _month + 1, 1);
    return DateRange(startInclusive: start, endExclusive: end);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(financeRevisionProvider);
    final repo = ref.watch(financeRepositoryProvider);
    final targetRepo = ref.watch(targetRepositoryProvider);
    final allTx = repo.listTransactions(widget.userId);
    final netWorth = AnalyticsEngine.computeNetWorth(
      userId: widget.userId,
      accounts: repo.listAccounts(widget.userId),
      balanceOf: (accountId) =>
          repo.calculateAccountBalance(widget.userId, accountId),
    );
    final summary = AnalyticsEngine.computeMonthly(
      userId: widget.userId,
      year: _year,
      month: _month,
      transactions: allTx,
    );
    final targetAmount =
        targetRepo.getTarget(widget.userId, _year, _month)?.targetAmount ??
        Money.zero();
    final targetSummary = MonthlyTargetCalculator.compute(
      year: _year,
      month: _month,
      target: targetAmount,
      incomes: allTx
          .where((t) => t.kind.name == 'income')
          .map((t) => (date: t.date, amount: t.amount))
          .toList(),
      expenses: allTx
          .where((t) => t.kind.name == 'expense')
          .map((t) => (date: t.date, amount: t.amount))
          .toList(),
    );
    final range = _currentRange();
    final statement = AnalyticsEngine.buildStatement(
      userId: widget.userId,
      range: range,
      transactions: allTx,
    );
    final maxBar =
        summary.totalIncome.minorUnits >= summary.totalExpense.minorUnits
        ? summary.totalIncome.minorUnits
        : summary.totalExpense.minorUnits;
    final incomeRatio = maxBar == 0
        ? 0.0
        : summary.totalIncome.minorUnits / maxBar;
    final expenseRatio = maxBar == 0
        ? 0.0
        : summary.totalExpense.minorUnits / maxBar;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Analytics & Statements'),
        actions: [
          IconButton(
            tooltip: 'Export PDF',
            icon: const Icon(Icons.picture_as_pdf_outlined),
            onPressed: () async {
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Export Statement PDF'),
                  content: const Text(
                    'Exported PDF statements are unencrypted and readable outside ValuFi. Continue?',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(false),
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.of(ctx).pop(true),
                      child: const Text('Export'),
                    ),
                  ],
                ),
              );
              if (confirmed != true) return;
              final bytes = await PdfStatementGenerator.generate(
                statement: statement,
                currencyCode: 'INR',
              );
              final exported = await ref
                  .read(pdfExportAdapterProvider)
                  .exportPdf(
                    suggestedFileName:
                        'valufi-statement-$_year-${_month.toString().padLeft(2, '0')}.pdf',
                    bytes: bytes,
                  );
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    exported
                        ? 'Statement PDF exported.'
                        : 'PDF export canceled or unavailable on this platform.',
                  ),
                ),
              );
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                tooltip: 'Previous month',
                onPressed: () => _shiftMonth(-1),
                icon: const Icon(Icons.chevron_left),
              ),
              Text(
                '$_year-${_month.toString().padLeft(2, '0')}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              IconButton(
                tooltip: 'Next month',
                onPressed: () => _shiftMonth(1),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Income vs Expenses',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text('Income: ${summary.totalIncome.toDecimalString()}'),
          LinearProgressIndicator(value: incomeRatio),
          const SizedBox(height: 8),
          Text('Expenses: ${summary.totalExpense.toDecimalString()}'),
          LinearProgressIndicator(value: expenseRatio),
          const SizedBox(height: 12),
          ListTile(
            title: const Text('Monthly Savings'),
            trailing: Text(summary.savings.toDecimalString()),
          ),
          ListTile(
            title: const Text('Total Assets'),
            trailing: Text(netWorth.assets.toDecimalString()),
          ),
          ListTile(
            title: const Text('Outstanding Liabilities'),
            trailing: Text(netWorth.liabilities.toDecimalString()),
          ),
          ListTile(
            title: const Text('Net Assets'),
            trailing: Text(netWorth.netAssets.toDecimalString()),
          ),
          ListTile(
            title: const Text('Target Progress'),
            subtitle: LinearProgressIndicator(
              value: (targetSummary.completionBasisPoints / 10000.0).clamp(
                0.0,
                1.0,
              ),
            ),
            trailing: Text(
              '${targetSummary.completionPercent.toStringAsFixed(0)}%',
            ),
          ),
          const Divider(),
          ListTile(
            title: const Text('Cash Spending'),
            trailing: Text(summary.cashExpense.toDecimalString()),
          ),
          ListTile(
            title: const Text('Digital Spending'),
            trailing: Text(summary.digitalExpense.toDecimalString()),
          ),
          const Divider(),
          Text(
            'Expenses by Category',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (summary.expenseByCategory.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('No expenses recorded for this month.'),
            )
          else
            ...summary.expenseByCategory.entries.map(
              (e) => ListTile(
                title: Text(e.key),
                trailing: Text(e.value.toDecimalString()),
              ),
            ),
          const Divider(),
          Text(
            '6-Month Savings Trend',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          ...List.generate(6, (index) {
            final offset = index - 5;
            final dt = DateTime.utc(_year, _month + offset, 1);
            final trend = AnalyticsEngine.computeMonthly(
              userId: widget.userId,
              year: dt.year,
              month: dt.month,
              transactions: allTx,
            );
            final label = '${dt.year}-${dt.month.toString().padLeft(2, '0')}';
            final valueText = trend.savings.toDecimalString();
            final isNegative = trend.savings.minorUnits < 0;
            return ListTile(
              dense: true,
              title: Text(label),
              trailing: Text(
                valueText,
                style: TextStyle(
                  color: isNegative ? Colors.red : null,
                  fontWeight: FontWeight.w600,
                ),
              ),
            );
          }),
          const Divider(),
          SegmentedButton<_StatementPeriod>(
            segments: const [
              ButtonSegment(
                value: _StatementPeriod.monthly,
                label: Text('Monthly'),
              ),
              ButtonSegment(
                value: _StatementPeriod.weekly,
                label: Text('Weekly'),
              ),
            ],
            selected: {_period},
            onSelectionChanged: (s) => setState(() => _period = s.first),
          ),
          const SizedBox(height: 8),
          Text(
            'Statement Preview (${statement.transactions.length})',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          ...statement.transactions.map(
            (tx) => ListTile(
              dense: true,
              title: Text(tx.remarks.isEmpty ? tx.kind.name : tx.remarks),
              subtitle: Text('${tx.date.toIsoString()} · ${tx.channel.name}'),
              trailing: Text(tx.amount.toDecimalString()),
            ),
          ),
        ],
      ),
    );
  }
}
