import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../security/presentation/app_lock_controller.dart';
import '../domain/emi_models.dart';

final emiListProvider = Provider<List<EmiInstallment>>((ref) {
  ref.read(lockedAccessGuardProvider).requireUnlocked();
  return const [];
});

class EmiScreen extends ConsumerWidget {
  const EmiScreen({super.key, required this.userId});

  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(emiListProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('EMI Management')),
      body: items.isEmpty
          ? const Center(child: Text('No EMI installments scheduled yet.'))
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: items.length,
              itemBuilder: (_, i) {
                final e = items[i];
                return Card(
                  child: ListTile(
                    title: Text('Installment #${e.installmentNumber}'),
                    subtitle: Text(
                      'Due ${e.dueDate.toIsoString()} · ${e.status.name}',
                    ),
                    trailing: Text(e.totalAmount.toDecimalString()),
                  ),
                );
              },
            ),
    );
  }
}
