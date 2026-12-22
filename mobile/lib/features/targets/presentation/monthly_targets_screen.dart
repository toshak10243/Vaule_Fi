import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/finance/money.dart';
import '../../../core/storage/finance_session_provider.dart';
import '../domain/monthly_target_models.dart';
import 'target_providers.dart';

/// Functional Monthly Targets & Savings screen with month navigation,
/// interactive target creation/editing, progress indicator, net savings,
/// and date-wise earnings.
class MonthlyTargetsScreen extends ConsumerStatefulWidget {
  const MonthlyTargetsScreen({
    required this.userId,
    required this.initialYear,
    required this.initialMonth,
    super.key,
  });

  final String userId;
  final int initialYear;
  final int initialMonth;

  @override
  ConsumerState<MonthlyTargetsScreen> createState() =>
      _MonthlyTargetsScreenState();
}

class _MonthlyTargetsScreenState extends ConsumerState<MonthlyTargetsScreen> {
  late int _year;
  late int _month;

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

  Future<void> _showSetTargetDialog(Money current) async {
    final ctrl = TextEditingController(text: current.toDecimalString());
    String? error;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(
            'Set Target ($_year-${_month.toString().padLeft(2, '0')})',
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: ctrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Monthly Income Target',
                ),
              ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    error!,
                    style: const TextStyle(color: Colors.red),
                  ),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                try {
                  final parsed = Money.parse(ctrl.text);
                  if (parsed.minorUnits < 0) {
                    setDialogState(() => error = 'Target cannot be negative.');
                    return;
                  }
                  ref
                      .read(targetRepositoryProvider)
                      .saveTarget(
                        MonthlyIncomeTarget(
                          userId: widget.userId,
                          year: _year,
                          month: _month,
                          targetAmount: parsed,
                        ),
                      );
                  Navigator.of(ctx).pop();
                  setState(() {});
                } catch (_) {
                  setDialogState(() => error = 'Enter a valid amount.');
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(targetRepositoryProvider);
    final cashflow = ref.watch(liveMonthlyCashflowProvider);
    final summary = computeUserMonthlySummary(
      repo: repo,
      userId: widget.userId,
      year: _year,
      month: _month,
      incomes: cashflow.incomes,
      expenses: cashflow.expenses,
    );
    final clampedProgress = (summary.completionBasisPoints / 10000.0).clamp(
      0.0,
      1.0,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Monthly Targets & Savings'),
        actions: [
          IconButton(
            tooltip: 'Set monthly target',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => _showSetTargetDialog(summary.target),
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
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Target: ${summary.target.toDecimalString()}'),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(value: clampedProgress),
                  const SizedBox(height: 8),
                  Text(
                    'Completion: ${summary.completionPercent.toStringAsFixed(2)}%',
                  ),
                  Text(
                    'Remaining: ${summary.remainingToTarget.toDecimalString()}',
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          ListTile(
            title: const Text('Total Income'),
            trailing: Text(summary.totalIncome.toDecimalString()),
          ),
          ListTile(
            title: const Text('Total Expenses'),
            trailing: Text(summary.totalExpense.toDecimalString()),
          ),
          ListTile(
            title: const Text('Net Savings'),
            trailing: Text(summary.savings.toDecimalString()),
          ),
          const SizedBox(height: 12),
          Text(
            'Date-wise Earnings',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (summary.dailyEarnings.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('No earnings recorded for this month.'),
            )
          else
            ...summary.dailyEarnings.entries.map(
              (entry) => ListTile(
                title: Text(entry.key.toIsoString()),
                trailing: Text(entry.value.toDecimalString()),
              ),
            ),
        ],
      ),
    );
  }
}
