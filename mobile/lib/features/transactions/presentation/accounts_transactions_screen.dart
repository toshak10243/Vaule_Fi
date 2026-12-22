import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/finance/clock.dart';
import '../../../core/finance/money.dart';
import '../domain/finance_models.dart';
import 'finance_providers.dart';

/// Functional Accounts & Transactions screen with interactive dialogs for
/// adding accounts, recording income/expense/transfer transactions, and
/// deleting transactions with confirmation.
class AccountsTransactionsScreen extends ConsumerStatefulWidget {
  const AccountsTransactionsScreen({required this.userId, super.key});

  final String userId;

  @override
  ConsumerState<AccountsTransactionsScreen> createState() =>
      _AccountsTransactionsScreenState();
}

class _AccountsTransactionsScreenState
    extends ConsumerState<AccountsTransactionsScreen> {
  TransactionKind? _selectedKind;
  PaymentChannel? _selectedChannel;

  Future<void> _showAddAccountDialog() async {
    final nameCtrl = TextEditingController();
    final balanceCtrl = TextEditingController(text: '0');
    var type = FinanceAccountType.bank;
    String? error;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Add Account'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Account Name'),
              ),
              DropdownButton<FinanceAccountType>(
                value: type,
                isExpanded: true,
                items: const [
                  DropdownMenuItem(
                    value: FinanceAccountType.bank,
                    child: Text('Bank Account'),
                  ),
                  DropdownMenuItem(
                    value: FinanceAccountType.cashWallet,
                    child: Text('Cash Wallet'),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setDialogState(() => type = v);
                },
              ),
              TextField(
                controller: balanceCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(labelText: 'Opening Balance'),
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
                final name = nameCtrl.text.trim();
                if (name.isEmpty) {
                  setDialogState(() => error = 'Enter an account name.');
                  return;
                }
                try {
                  final opening = Money.parse(balanceCtrl.text);
                  final repo = ref.read(financeRepositoryProvider);
                  repo.saveAccount(
                    FinanceAccount(
                      id: 'acc-${DateTime.now().microsecondsSinceEpoch}',
                      userId: widget.userId,
                      name: name,
                      type: type,
                      openingBalance: opening,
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

  Future<void> _showAddTransactionDialog(List<FinanceAccount> accounts) async {
    if (accounts.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Create an account first.')));
      return;
    }
    final amountCtrl = TextEditingController();
    final remarksCtrl = TextEditingController();
    var kind = TransactionKind.income;
    var channel = PaymentChannel.digital;
    var accountId = accounts.first.id;
    String? destAccountId = accounts.length > 1 ? accounts[1].id : null;
    String? error;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Record Transaction'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButton<TransactionKind>(
                  value: kind,
                  isExpanded: true,
                  items: TransactionKind.values
                      .map(
                        (k) => DropdownMenuItem(value: k, child: Text(k.name)),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDialogState(() => kind = v);
                  },
                ),
                DropdownButton<String>(
                  value: accountId,
                  isExpanded: true,
                  items: accounts
                      .map(
                        (a) =>
                            DropdownMenuItem(value: a.id, child: Text(a.name)),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDialogState(() => accountId = v);
                  },
                ),
                if (kind == TransactionKind.transfer)
                  DropdownButton<String>(
                    value: destAccountId,
                    isExpanded: true,
                    hint: const Text('Destination Account'),
                    items: accounts
                        .where((a) => a.id != accountId)
                        .map(
                          (a) => DropdownMenuItem(
                            value: a.id,
                            child: Text(a.name),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setDialogState(() => destAccountId = v),
                  ),
                DropdownButton<PaymentChannel>(
                  value: channel,
                  isExpanded: true,
                  items: PaymentChannel.values
                      .map(
                        (c) => DropdownMenuItem(value: c, child: Text(c.name)),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDialogState(() => channel = v);
                  },
                ),
                TextField(
                  controller: amountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(labelText: 'Amount'),
                ),
                TextField(
                  controller: remarksCtrl,
                  decoration: const InputDecoration(labelText: 'Remarks'),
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
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                try {
                  final amount = Money.parse(amountCtrl.text);
                  if (amount.minorUnits <= 0) {
                    setDialogState(
                      () => error = 'Amount must be greater than zero.',
                    );
                    return;
                  }
                  if (kind == TransactionKind.transfer &&
                      (destAccountId == null || destAccountId == accountId)) {
                    setDialogState(
                      () => error = 'Select a distinct destination account.',
                    );
                    return;
                  }
                  final now = DateTime.now().toUtc();
                  final repo = ref.read(financeRepositoryProvider);
                  repo.saveTransaction(
                    FinanceTransaction(
                      id: 'tx-${DateTime.now().microsecondsSinceEpoch}',
                      userId: widget.userId,
                      accountId: accountId,
                      destinationAccountId: kind == TransactionKind.transfer
                          ? destAccountId
                          : null,
                      categoryId: 'cat-${kind.name}',
                      kind: kind,
                      channel: channel,
                      amount: amount,
                      date: LocalDate(now.year, now.month, now.day),
                      remarks: remarksCtrl.text.trim(),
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

  Future<void> _confirmDeleteTransaction(String txId) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Transaction'),
        content: const Text(
          'Remove this transaction and recalculate balances?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      ref
          .read(financeRepositoryProvider)
          .deleteTransaction(widget.userId, txId);
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(financeRepositoryProvider);
    final overview = loadFinanceOverview(
      repo: repo,
      userId: widget.userId,
      filter: FinanceFilter(kind: _selectedKind, channel: _selectedChannel),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Accounts & Transactions'),
        actions: [
          IconButton(
            tooltip: 'Add account',
            icon: const Icon(Icons.account_balance_wallet_outlined),
            onPressed: _showAddAccountDialog,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Record transaction',
        onPressed: () => _showAddTransactionDialog(overview.accounts),
        child: const Icon(Icons.add),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Total Income'),
                        Text(
                          overview.totalIncome.toDecimalString(),
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Total Expense'),
                        Text(
                          overview.totalExpense.toDecimalString(),
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text('Accounts', style: Theme.of(context).textTheme.titleMedium),
          if (overview.accounts.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('No accounts yet.'),
            )
          else
            ...overview.accounts.map(
              (a) => ListTile(
                title: Text(a.name),
                subtitle: Text(a.type.name),
                trailing: Text(
                  overview.balances[a.id]?.toDecimalString() ?? '0.00',
                ),
              ),
            ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            children: [
              FilterChip(
                label: const Text('Income'),
                selected: _selectedKind == TransactionKind.income,
                onSelected: (v) => setState(
                  () => _selectedKind = v ? TransactionKind.income : null,
                ),
              ),
              FilterChip(
                label: const Text('Expense'),
                selected: _selectedKind == TransactionKind.expense,
                onSelected: (v) => setState(
                  () => _selectedKind = v ? TransactionKind.expense : null,
                ),
              ),
              FilterChip(
                label: const Text('Cash'),
                selected: _selectedChannel == PaymentChannel.cash,
                onSelected: (v) => setState(
                  () => _selectedChannel = v ? PaymentChannel.cash : null,
                ),
              ),
              FilterChip(
                label: const Text('Digital'),
                selected: _selectedChannel == PaymentChannel.digital,
                onSelected: (v) => setState(
                  () => _selectedChannel = v ? PaymentChannel.digital : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text('Transactions', style: Theme.of(context).textTheme.titleMedium),
          if (overview.transactions.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('No transactions match the current filter.'),
            )
          else
            ...overview.transactions.map(
              (tx) => ListTile(
                title: Text(tx.remarks.isEmpty ? tx.kind.name : tx.remarks),
                subtitle: Text('${tx.date.toIsoString()} · ${tx.channel.name}'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(tx.amount.toDecimalString()),
                    IconButton(
                      tooltip: 'Delete transaction',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => _confirmDeleteTransaction(tx.id),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
