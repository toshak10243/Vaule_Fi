import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/finance/money.dart';
import '../../security/presentation/app_lock_controller.dart';
import '../../transactions/presentation/finance_providers.dart';
import '../data/budget_goal_repository.dart';
import '../data/encrypted_budget_goal_store.dart';
import '../domain/budget_goal_models.dart';

final budgetGoalStoreProvider = Provider<EncryptedBudgetGoalStore?>((ref) {
  ref.read(lockedAccessGuardProvider).requireUnlocked();
  return null;
});

class BudgetsGoalsScreen extends ConsumerStatefulWidget {
  const BudgetsGoalsScreen({super.key, required this.userId});

  final String userId;

  @override
  ConsumerState<BudgetsGoalsScreen> createState() => _BudgetsGoalsScreenState();
}

class _BudgetsGoalsScreenState extends ConsumerState<BudgetsGoalsScreen> {
  Future<void> _showAddBudgetDialog(EncryptedBudgetGoalStore store) async {
    final amountCtrl = TextEditingController();
    final now = DateTime.now().toUtc();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Monthly Budget'),
        content: TextField(
          controller: amountCtrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Limit (INR)'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (ok == true) {
      final parsed = double.tryParse(amountCtrl.text.trim());
      if (parsed != null && parsed > 0) {
        store.saveBudget(
          MonthlyBudget(
            id: 'budget-${DateTime.now().microsecondsSinceEpoch}',
            userId: widget.userId,
            year: now.year,
            month: now.month,
            limitAmount: Money.fromMinor((parsed * 100).round()),
          ),
        );
        setState(() {});
      }
    }
    amountCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = ref.watch(budgetGoalStoreProvider);
    final financeRepo = ref.watch(financeRepositoryProvider);
    if (store == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Budgets & Savings Goals')),
        body: const Center(
          child: Text('Encrypted budgets store is not initialized.'),
        ),
      );
    }
    final budgets = store.listBudgets(widget.userId);
    final goals = store.listGoals(widget.userId);
    final txs = financeRepo.listTransactions(widget.userId);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Budgets & Savings Goals'),
        actions: [
          IconButton(
            tooltip: 'Add budget',
            icon: const Icon(Icons.add),
            onPressed: () => _showAddBudgetDialog(store),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Monthly Budgets',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          if (budgets.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text('No monthly budgets configured yet.'),
              ),
            )
          else
            for (final b in budgets) ...[
              Builder(
                builder: (_) {
                  final u = BudgetGoalCalculator.computeBudget(
                    budget: b,
                    transactions: txs,
                  );
                  return Card(
                    child: ListTile(
                      title: Text(b.categoryId ?? 'Overall Budget'),
                      subtitle: Text(
                        '${b.year}-${b.month.toString().padLeft(2, '0')} · '
                        'Spent ${u.spent.toDecimalString()} / ${u.limit.toDecimalString()}',
                      ),
                      trailing: Text(
                        '${u.utilizationPercent.toStringAsFixed(1)}%',
                      ),
                    ),
                  );
                },
              ),
            ],
          const SizedBox(height: 16),
          Text('Savings Goals', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          if (goals.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text('No savings goals created yet.'),
              ),
            )
          else
            for (final g in goals) ...[
              Builder(
                builder: (_) {
                  final p = BudgetGoalCalculator.computeGoal(
                    goal: g,
                    contributions: store.listContributions(widget.userId, g.id),
                  );
                  return Card(
                    child: ListTile(
                      title: Text(g.name),
                      subtitle: Text(
                        'Allocated ${p.allocated.toDecimalString()} / ${p.target.toDecimalString()}',
                      ),
                      trailing: Text(
                        '${(p.completionBps / 100).toStringAsFixed(0)}%',
                      ),
                    ),
                  );
                },
              ),
            ],
        ],
      ),
    );
  }
}
