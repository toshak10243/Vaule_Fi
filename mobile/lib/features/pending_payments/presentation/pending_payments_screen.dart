import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../security/presentation/app_lock_controller.dart';
import '../data/encrypted_pending_payment_store.dart';

final pendingPaymentStoreProvider = Provider<EncryptedPendingPaymentStore?>((
  ref,
) {
  ref.read(lockedAccessGuardProvider).requireUnlocked();
  return null;
});

class PendingPaymentsScreen extends ConsumerWidget {
  const PendingPaymentsScreen({super.key, required this.userId});

  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(pendingPaymentStoreProvider);
    if (store == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Pending Payments')),
        body: const Center(
          child: Text('Encrypted pending payments store is not initialized.'),
        ),
      );
    }
    final items = store.listPayments(userId);
    return Scaffold(
      appBar: AppBar(title: const Text('Pending Payments')),
      body: items.isEmpty
          ? const Center(child: Text('No pending receivables or payables yet.'))
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: items.length,
              itemBuilder: (_, i) {
                final p = items[i];
                return Card(
                  child: ListTile(
                    title: Text(p.counterparty),
                    subtitle: Text(
                      '${p.kind.name} · Due ${p.dueDate.toIsoString()} · ${p.status.name}',
                    ),
                    trailing: Text(p.remainingAmount.toDecimalString()),
                  ),
                );
              },
            ),
    );
  }
}
