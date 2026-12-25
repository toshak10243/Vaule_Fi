import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../security/presentation/app_lock_controller.dart';
import '../data/encrypted_loan_store.dart';

final loanStoreProvider = Provider<EncryptedLoanStore?>((ref) {
  ref.read(lockedAccessGuardProvider).requireUnlocked();
  return null;
});

class LoansScreen extends ConsumerWidget {
  const LoansScreen({super.key, required this.userId});

  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(loanStoreProvider);
    if (store == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Loans & Debt')),
        body: const Center(
          child: Text('Encrypted loans store is not initialized.'),
        ),
      );
    }
    final items = store.list(userId);
    return Scaffold(
      appBar: AppBar(title: const Text('Loans & Debt')),
      body: items.isEmpty
          ? const Center(child: Text('No loans recorded yet.'))
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: items.length,
              itemBuilder: (_, i) {
                final l = items[i];
                return Card(
                  child: ListTile(
                    title: Text(l.counterparty),
                    subtitle: Text('${l.kind.name} · ${l.status.name}'),
                    trailing: Text(l.outstandingPrincipal.toDecimalString()),
                  ),
                );
              },
            ),
    );
  }
}
