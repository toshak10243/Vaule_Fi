import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/finance/clock.dart';
import '../../../core/finance/money.dart';
import '../../../core/storage/finance_session_provider.dart';
import '../../receipts/data/receipt_providers.dart';
import '../../receipts/presentation/connected_receipt_attachments_screen.dart';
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

  Future<void> _showManageCategoriesDialog() async {
    final nameCtrl = TextEditingController();
    var kind = TransactionKind.expense;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final repo = ref.read(financeRepositoryProvider);
          final categories = repo.listCategories(widget.userId);
          return AlertDialog(
            title: const Text('Manage Categories'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Category Name',
                    ),
                  ),
                  DropdownButton<TransactionKind>(
                    value: kind,
                    isExpanded: true,
                    items: const [
                      DropdownMenuItem(
                        value: TransactionKind.income,
                        child: Text('income'),
                      ),
                      DropdownMenuItem(
                        value: TransactionKind.expense,
                        child: Text('expense'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) setDialogState(() => kind = v);
                    },
                  ),
                  const SizedBox(height: 8),
                  ...categories.map(
                    (c) => ListTile(
                      dense: true,
                      title: Text(c.name),
                      subtitle: Text(c.kind.name),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Close'),
              ),
              FilledButton(
                onPressed: () {
                  final name = nameCtrl.text.trim();
                  if (name.isEmpty) return;
                  repo.saveCategory(
                    FinanceCategory(
                      id: 'cat-${DateTime.now().microsecondsSinceEpoch}',
                      userId: widget.userId,
                      name: name,
                      kind: kind,
                    ),
                  );
                  nameCtrl.clear();
                  setDialogState(() {});
                  setState(() {});
                },
                child: const Text('Add Category'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _toggleArchiveAccount(FinanceAccount account) async {
    final repo = ref.read(financeRepositoryProvider);
    repo.saveAccount(
      FinanceAccount(
        id: account.id,
        userId: account.userId,
        name: account.name,
        type: account.type,
        openingBalance: account.openingBalance,
        isArchived: !account.isArchived,
      ),
    );
    ref.read(financeRevisionProvider.notifier).bump();
    setState(() {});
  }

  Future<void> _showAccountDialog({FinanceAccount? existing}) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final balanceCtrl = TextEditingController(
      text: existing?.openingBalance.toDecimalString() ?? '0',
    );
    var type = existing?.type ?? FinanceAccountType.bank;
    String? error;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'Add Account' : 'Edit Account'),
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
                  DropdownMenuItem(
                    value: FinanceAccountType.creditCardLiability,
                    child: Text('Credit Card Liability'),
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
                      id:
                          existing?.id ??
                          'acc-${DateTime.now().microsecondsSinceEpoch}',
                      userId: widget.userId,
                      name: name,
                      type: type,
                      openingBalance: opening,
                    ),
                  );
                  ref.read(financeRevisionProvider.notifier).bump();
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

  Future<void> _showAddTransactionDialog(
    List<FinanceAccount> accounts, {
    FinanceTransaction? existing,
  }) async {
    if (accounts.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Create an account first.')));
      return;
    }
    final amountCtrl = TextEditingController(
      text: existing?.amount.toDecimalString() ?? '',
    );
    final remarksCtrl = TextEditingController(text: existing?.remarks ?? '');
    var kind = existing?.kind ?? TransactionKind.income;
    var channel = existing?.channel ?? PaymentChannel.digital;
    var accountId = existing?.accountId ?? accounts.first.id;
    String? destAccountId =
        existing?.destinationAccountId ??
        (accounts.length > 1 ? accounts[1].id : null);
    final now = DateTime.now().toUtc();
    var txDate = existing?.date ?? LocalDate(now.year, now.month, now.day);
    final categories = ref
        .read(financeRepositoryProvider)
        .listCategories(widget.userId);
    var categoryId =
        existing?.categoryId ??
        (categories.isNotEmpty ? categories.first.id : 'cat-${kind.name}');
    String? error;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(
            existing == null ? 'Record Transaction' : 'Edit Transaction',
          ),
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
                if (categories.isNotEmpty)
                  DropdownButton<String>(
                    value: categories.any((c) => c.id == categoryId)
                        ? categoryId
                        : categories.first.id,
                    isExpanded: true,
                    items: categories
                        .map(
                          (c) => DropdownMenuItem(
                            value: c.id,
                            child: Text(c.name),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDialogState(() => categoryId = v);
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
                TextButton.icon(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: ctx,
                      initialDate: DateTime.utc(
                        txDate.year,
                        txDate.month,
                        txDate.day,
                      ),
                      firstDate: DateTime.utc(2020, 1, 1),
                      lastDate: DateTime.utc(2035, 12, 31),
                    );
                    if (picked != null) {
                      setDialogState(
                        () => txDate = LocalDate(
                          picked.year,
                          picked.month,
                          picked.day,
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.calendar_today_outlined, size: 18),
                  label: Text('Date: ${txDate.toIsoString()}'),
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
                  final repo = ref.read(financeRepositoryProvider);
                  repo.saveTransaction(
                    FinanceTransaction(
                      id:
                          existing?.id ??
                          'tx-${DateTime.now().microsecondsSinceEpoch}',
                      userId: widget.userId,
                      accountId: accountId,
                      destinationAccountId: kind == TransactionKind.transfer
                          ? destAccountId
                          : null,
                      categoryId: categoryId,
                      kind: kind,
                      channel: channel,
                      amount: amount,
                      date: txDate,
                      remarks: remarksCtrl.text.trim(),
                    ),
                  );
                  ref.read(financeRevisionProvider.notifier).bump();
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
      await ref
          .read(receiptServiceProvider)
          .deleteForTransaction(userId: widget.userId, transactionId: txId);
      ref.read(financeRevisionProvider.notifier).bump();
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
            tooltip: 'Manage categories',
            icon: const Icon(Icons.category_outlined),
            onPressed: _showManageCategoriesDialog,
          ),
          IconButton(
            tooltip: 'Add account',
            icon: const Icon(Icons.account_balance_wallet_outlined),
            onPressed: _showAccountDialog,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Record transaction',
        onPressed: () => _showAddTransactionDialog(
          overview.accounts.where((a) => !a.isArchived).toList(),
        ),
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
                title: Text(a.isArchived ? '${a.name} (Archived)' : a.name),
                subtitle: Text(a.type.name),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(overview.balances[a.id]?.toDecimalString() ?? '0.00'),
                    IconButton(
                      tooltip: a.isArchived
                          ? 'Restore account'
                          : 'Archive account',
                      icon: Icon(
                        a.isArchived
                            ? Icons.unarchive_outlined
                            : Icons.archive_outlined,
                      ),
                      onPressed: () => _toggleArchiveAccount(a),
                    ),
                    IconButton(
                      tooltip: 'Edit account',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => _showAccountDialog(existing: a),
                    ),
                  ],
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
                      tooltip: 'Receipt attachments',
                      icon: const Icon(Icons.attach_file),
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => ConnectedReceiptAttachmentsScreen(
                            userId: widget.userId,
                            transactionId: tx.id,
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Edit transaction',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => _showAddTransactionDialog(
                        overview.accounts,
                        existing: tx,
                      ),
                    ),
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
