import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/valufi_theme.dart';
import '../../../core/finance/clock.dart';
import '../../../core/finance/money.dart';
import '../../transactions/domain/finance_models.dart';
import '../../transactions/presentation/finance_providers.dart';
import '../domain/advanced_reports_models.dart';

/// Connected screen for Advanced Financial Reports (cash flow, category &
/// payment-channel breakdowns, comparative deltas, excluding internal transfers).
class AdvancedReportsScreen extends ConsumerStatefulWidget {
  const AdvancedReportsScreen({super.key, required this.userId});

  final String userId;

  @override
  ConsumerState<AdvancedReportsScreen> createState() =>
      _AdvancedReportsScreenState();
}

class _AdvancedReportsScreenState extends ConsumerState<AdvancedReportsScreen> {
  ReportPeriodType _periodType = ReportPeriodType.monthly;
  late int _selectedYear;
  late int _selectedMonth;
  DateRange? _customRange;
  bool _includeComparison = true;
  final bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now().toUtc();
    _selectedYear = now.year;
    _selectedMonth = now.month;
  }

  ReportPeriodFilter _currentFilter() {
    switch (_periodType) {
      case ReportPeriodType.monthly:
        return ReportPeriodFilter.monthly(
          year: _selectedYear,
          month: _selectedMonth,
          includePreviousPeriod: _includeComparison,
        );
      case ReportPeriodType.yearly:
        return ReportPeriodFilter.yearly(
          year: _selectedYear,
          includePreviousPeriod: _includeComparison,
        );
      case ReportPeriodType.custom:
        final range =
            _customRange ??
            ReportPeriodFilter.monthly(
              year: _selectedYear,
              month: _selectedMonth,
            ).range;
        return ReportPeriodFilter.custom(range: range);
    }
  }

  Future<void> _pickCustomRange() async {
    final now = DateTime.now().toUtc();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 1, 12, 31),
      initialDateRange: _customRange == null
          ? null
          : DateTimeRange(
              start: DateTime(
                _customRange!.startInclusive.year,
                _customRange!.startInclusive.month,
                _customRange!.startInclusive.day,
              ),
              end: DateTime(
                _customRange!.endExclusive.year,
                _customRange!.endExclusive.month,
                _customRange!.endExclusive.day,
              ),
            ),
    );
    if (picked == null) return;
    setState(() {
      _periodType = ReportPeriodType.custom;
      _customRange = DateRange(
        startInclusive: LocalDate(
          picked.start.year,
          picked.start.month,
          picked.start.day,
        ),
        endExclusive: LocalDate(
          picked.end.year,
          picked.end.month,
          picked.end.day,
        ).addDays(1),
      );
    });
  }

  String _formatMoney(Money value) => value.toString();

  String _formatBps(int bps) {
    final whole = bps ~/ 100;
    final frac = (bps % 100).toString().padLeft(2, '0');
    return '$whole.$frac%';
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(financeRepositoryProvider);
    final filter = _currentFilter();
    const engine = AdvancedFinancialReportEngine();
    final report = engine.generate(
      repository: repo,
      userId: widget.userId,
      filter: filter,
    );
    final theme = Theme.of(context);
    final semantic = context.semanticColors;

    return Scaffold(
      appBar: AppBar(title: const Text('Advanced Financial Reports')),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  SegmentedButton<ReportPeriodType>(
                    segments: const [
                      ButtonSegment(
                        value: ReportPeriodType.monthly,
                        label: Text('Monthly'),
                      ),
                      ButtonSegment(
                        value: ReportPeriodType.yearly,
                        label: Text('Yearly'),
                      ),
                      ButtonSegment(
                        value: ReportPeriodType.custom,
                        label: Text('Custom'),
                      ),
                    ],
                    selected: {_periodType},
                    onSelectionChanged: (selection) {
                      final next = selection.first;
                      if (next == ReportPeriodType.custom) {
                        _pickCustomRange();
                      } else {
                        setState(() => _periodType = next);
                      }
                    },
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Compare with previous period'),
                    value: _includeComparison,
                    onChanged: _periodType == ReportPeriodType.custom
                        ? null
                        : (v) => setState(() => _includeComparison = v),
                  ),
                  const SizedBox(height: 8),
                  if (report.isEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          children: [
                            Icon(
                              Icons.analytics_outlined,
                              size: 48,
                              color: semantic.textSecondary,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'No transactions in this period',
                              style: theme.textTheme.titleMedium,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Record income or expenses to generate cash flow and category reports.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    )
                  else ...[
                    _SummaryCard(report: report, formatMoney: _formatMoney),
                    const SizedBox(height: 16),
                    Text(
                      'Expense Categories',
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    if (report.expenseCategories.isEmpty)
                      const Card(
                        child: Padding(
                          padding: EdgeInsets.all(16),
                          child: Text('No expenses recorded in this period.'),
                        ),
                      )
                    else
                      ...report.expenseCategories.map(
                        (item) => Card(
                          child: ListTile(
                            title: Text(item.categoryName),
                            subtitle: Text(
                              '${item.transactionCount} txn(s) · ${_formatBps(item.basisPoints)}',
                            ),
                            trailing: Text(
                              _formatMoney(item.total),
                              style: theme.textTheme.titleSmall,
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(height: 16),
                    Text(
                      'Payment Channels',
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    ...report.channelBreakdown.map(
                      (item) => Card(
                        child: ListTile(
                          leading: Icon(
                            item.channel == PaymentChannel.cash
                                ? Icons.payments_outlined
                                : Icons.credit_card_outlined,
                          ),
                          title: Text(
                            item.channel == PaymentChannel.cash
                                ? 'Cash'
                                : 'Digital',
                          ),
                          subtitle: Text(
                            'In: ${_formatMoney(item.incomeTotal)} · Out: ${_formatMoney(item.expenseTotal)}',
                          ),
                          trailing: Text('${item.transactionCount} txn(s)'),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.report, required this.formatMoney});

  final AdvancedFinancialReport report;
  final String Function(Money) formatMoney;

  @override
  Widget build(BuildContext context) {
    final cf = report.cashFlow;
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Cash Flow Summary', style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            _MetricRow(
              label: 'Total Income',
              value: formatMoney(cf.totalIncome),
              delta: cf.incomeDelta == null
                  ? null
                  : formatMoney(cf.incomeDelta!),
            ),
            const SizedBox(height: 6),
            _MetricRow(
              label: 'Total Expense',
              value: formatMoney(cf.totalExpense),
              delta: cf.expenseDelta == null
                  ? null
                  : formatMoney(cf.expenseDelta!),
            ),
            const Divider(height: 20),
            _MetricRow(
              label: 'Net Cash Flow',
              value: formatMoney(cf.netCashFlow),
              delta: cf.netCashFlowDelta == null
                  ? null
                  : formatMoney(cf.netCashFlowDelta!),
              emphasize: true,
            ),
            if (cf.transferExcludedCount > 0) ...[
              const SizedBox(height: 8),
              Text(
                '${cf.transferExcludedCount} internal transfer(s) excluded from totals.',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MetricRow extends StatelessWidget {
  const _MetricRow({
    required this.label,
    required this.value,
    this.delta,
    this.emphasize = false,
  });

  final String label;
  final String value;
  final String? delta;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    final style = emphasize
        ? Theme.of(context).textTheme.titleMedium
        : Theme.of(context).textTheme.bodyMedium;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: style),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(value, style: style),
            if (delta != null)
              Text(
                'vs prev: $delta',
                style: Theme.of(context).textTheme.bodySmall,
              ),
          ],
        ),
      ],
    );
  }
}
