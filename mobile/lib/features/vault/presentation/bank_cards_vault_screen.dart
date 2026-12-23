import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../transactions/presentation/finance_providers.dart';
import '../data/bank_card_providers.dart';
import '../domain/bank_card_models.dart';

/// Functional Bank Account Reference & Card Metadata screen (last-4 only).
/// Never collects full PAN, CVV/CVC, ATM/UPI PINs, OTPs, or bank passwords.
class BankCardsVaultScreen extends ConsumerStatefulWidget {
  const BankCardsVaultScreen({required this.userId, super.key});

  final String userId;

  @override
  ConsumerState<BankCardsVaultScreen> createState() =>
      _BankCardsVaultScreenState();
}

class _BankCardsVaultScreenState extends ConsumerState<BankCardsVaultScreen> {
  Future<void> _showAddBankDialog() async {
    final accounts = ref
        .read(financeRepositoryProvider)
        .listAccounts(widget.userId)
        .where((a) => !a.isArchived)
        .toList(growable: false);
    String selectedAccountId = accounts.isNotEmpty
        ? accounts.first.id
        : 'unlinked';
    final bankCtrl = TextEditingController();
    final holderCtrl = TextEditingController();
    final last4Ctrl = TextEditingController();
    final ifscCtrl = TextEditingController();
    String? error;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Add Bank Reference'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (accounts.isNotEmpty)
                  DropdownButtonFormField<String>(
                    initialValue: selectedAccountId,
                    decoration: const InputDecoration(
                      labelText: 'Linked account',
                    ),
                    items: accounts
                        .map(
                          (a) => DropdownMenuItem(
                            value: a.id,
                            child: Text(a.name),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) {
                        setDialogState(() => selectedAccountId = v);
                      }
                    },
                  ),
                TextField(
                  controller: bankCtrl,
                  decoration: const InputDecoration(labelText: 'Bank name'),
                ),
                TextField(
                  controller: holderCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Holder display name',
                  ),
                ),
                TextField(
                  controller: last4Ctrl,
                  maxLength: 4,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Last 4 digits'),
                ),
                TextField(
                  controller: ifscCtrl,
                  decoration: const InputDecoration(
                    labelText: 'IFSC (optional)',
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
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                try {
                  ref
                      .read(bankCardServiceProvider)
                      .saveBankReference(
                        BankAccountReference(
                          id: 'bank-${DateTime.now().microsecondsSinceEpoch}',
                          userId: widget.userId,
                          financeAccountId: selectedAccountId,
                          bankName: bankCtrl.text.trim(),
                          holderDisplayName: holderCtrl.text.trim(),
                          accountType: 'savings',
                          last4: last4Ctrl.text.trim(),
                          ifsc: ifscCtrl.text.trim().isEmpty
                              ? null
                              : ifscCtrl.text.trim(),
                        ),
                      );
                  Navigator.of(ctx).pop();
                  setState(() {});
                } on VaultValidationException catch (e) {
                  setDialogState(() => error = e.message);
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showAddCardDialog() async {
    final nicknameCtrl = TextEditingController();
    final issuerCtrl = TextEditingController();
    final networkCtrl = TextEditingController(text: 'Visa');
    final last4Ctrl = TextEditingController();
    var kind = CardKind.debit;
    String? error;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Add Card Metadata'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<CardKind>(
                  initialValue: kind,
                  decoration: const InputDecoration(labelText: 'Card type'),
                  items: const [
                    DropdownMenuItem(
                      value: CardKind.debit,
                      child: Text('Debit'),
                    ),
                    DropdownMenuItem(
                      value: CardKind.credit,
                      child: Text('Credit'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setDialogState(() => kind = v);
                  },
                ),
                TextField(
                  controller: nicknameCtrl,
                  decoration: const InputDecoration(labelText: 'Nickname'),
                ),
                TextField(
                  controller: issuerCtrl,
                  decoration: const InputDecoration(labelText: 'Issuer'),
                ),
                TextField(
                  controller: networkCtrl,
                  decoration: const InputDecoration(labelText: 'Network'),
                ),
                TextField(
                  controller: last4Ctrl,
                  maxLength: 4,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Last 4 digits'),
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
                  ref
                      .read(bankCardServiceProvider)
                      .saveCard(
                        CardRecord(
                          id: 'card-${DateTime.now().microsecondsSinceEpoch}',
                          userId: widget.userId,
                          kind: kind,
                          nickname: nicknameCtrl.text.trim(),
                          issuer: issuerCtrl.text.trim(),
                          network: networkCtrl.text.trim(),
                          last4: last4Ctrl.text.trim(),
                        ),
                      );
                  Navigator.of(ctx).pop();
                  setState(() {});
                } on VaultValidationException catch (e) {
                  setDialogState(() => error = e.message);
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
    final repo = ref.watch(bankCardRepositoryProvider);
    final banks = repo.listBankReferences(widget.userId);
    final cards = repo.listCards(widget.userId);

    return Scaffold(
      appBar: AppBar(title: const Text('Bank & Card Vault')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: _showAddBankDialog,
                  icon: const Icon(Icons.account_balance_outlined),
                  label: const Text('Add Bank'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: _showAddCardDialog,
                  icon: const Icon(Icons.credit_card_outlined),
                  label: const Text('Add Card'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'Bank References',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (banks.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('No bank references added yet.'),
            )
          else
            ...banks.map(
              (b) => ListTile(
                title: Text(b.bankName),
                subtitle: Text('${b.holderDisplayName} · ${b.maskedNumber}'),
                trailing: IconButton(
                  tooltip: 'Archive bank reference',
                  icon: const Icon(Icons.archive_outlined),
                  onPressed: () {
                    repo.archiveBankReference(widget.userId, b.id);
                    setState(() {});
                  },
                ),
              ),
            ),
          const Divider(height: 24),
          Text('Cards', style: Theme.of(context).textTheme.titleMedium),
          if (cards.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('No cards added yet.'),
            )
          else
            ...cards.map(
              (c) => ListTile(
                title: Text(c.nickname),
                subtitle: Text(
                  '${c.kind.name} · ${c.issuer} ${c.network} · ${c.maskedNumber}',
                ),
                trailing: IconButton(
                  tooltip: 'Archive card',
                  icon: const Icon(Icons.archive_outlined),
                  onPressed: () {
                    repo.archiveCard(widget.userId, c.id);
                    setState(() {});
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }
}
