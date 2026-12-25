import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../security/presentation/app_lock_controller.dart';
import '../domain/investment_models.dart';

final investmentListProvider = Provider<List<InvestmentHolding>>((ref) {
  ref.read(lockedAccessGuardProvider).requireUnlocked();
  return const [];
});

class InvestmentsScreen extends ConsumerWidget {
  const InvestmentsScreen({super.key, required this.userId});

  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(investmentListProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Investments')),
      body: items.isEmpty
          ? const Center(
              child: Text(
                'No investments tracked yet. Valuations are manually entered.',
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: items.length,
              itemBuilder: (_, i) {
                final h = items[i];
                return Card(
                  child: ListTile(
                    title: Text(h.name),
                    subtitle: Text('${h.category.name} · Manual valuation'),
                    trailing: Text(h.manualCurrentValue.toDecimalString()),
                  ),
                );
              },
            ),
    );
  }
}
