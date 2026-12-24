import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../security/presentation/app_lock_controller.dart';
import '../domain/invoice_models.dart';

final invoiceListProvider = Provider<List<InvoiceRecord>>((ref) {
  ref.read(lockedAccessGuardProvider).requireUnlocked();
  return const [];
});

class InvoicesScreen extends ConsumerWidget {
  const InvoicesScreen({super.key, required this.userId});

  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final invoices = ref.watch(invoiceListProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Invoices')),
      body: invoices.isEmpty
          ? const Center(child: Text('No invoices created yet.'))
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: invoices.length,
              itemBuilder: (_, i) {
                final inv = invoices[i];
                return Card(
                  child: ListTile(
                    title: Text(inv.invoiceNumber),
                    subtitle: Text(
                      'Due ${inv.dueDate.toIsoString()} · ${inv.status.name}',
                    ),
                    trailing: Text(inv.grandTotal.toDecimalString()),
                  ),
                );
              },
            ),
    );
  }
}
