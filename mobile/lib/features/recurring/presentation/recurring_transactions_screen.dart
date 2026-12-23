import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../security/presentation/app_lock_controller.dart';
import '../data/encrypted_recurring_transaction_store.dart';

final recurringStoreProvider = Provider<EncryptedRecurringTransactionStore?>((
  ref,
) {
  ref.read(lockedAccessGuardProvider).requireUnlocked();
  return null;
});

class RecurringTransactionsScreen extends ConsumerWidget {
  const RecurringTransactionsScreen({super.key, required this.userId});

  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(recurringStoreProvider);
    if (store == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Recurring Transactions')),
        body: const Center(
          child: Text('Encrypted recurring store is not initialized.'),
        ),
      );
    }
    final rules = store.listRules(userId);
    return Scaffold(
      appBar: AppBar(title: const Text('Recurring Transactions')),
      body: rules.isEmpty
          ? const Center(child: Text('No recurring rules configured yet.'))
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: rules.length,
              itemBuilder: (_, i) {
                final r = rules[i];
                return Card(
                  child: ListTile(
                    title: Text(r.remarks.isEmpty ? r.kind.name : r.remarks),
                    subtitle: Text(
                      '${r.frequency.name} · Starts ${r.startDate.toIsoString()}',
                    ),
                    trailing: Text(r.amount.toDecimalString()),
                  ),
                );
              },
            ),
    );
  }
}
