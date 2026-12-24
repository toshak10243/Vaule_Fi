import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../security/presentation/app_lock_controller.dart';
import '../data/encrypted_reminder_store.dart';

final reminderStoreProvider = Provider<EncryptedReminderStore?>((ref) {
  ref.read(lockedAccessGuardProvider).requireUnlocked();
  return null;
});

class RemindersScreen extends ConsumerWidget {
  const RemindersScreen({super.key, required this.userId});

  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(reminderStoreProvider);
    if (store == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Reminders')),
        body: const Center(
          child: Text('Encrypted reminders store is not initialized.'),
        ),
      );
    }
    final items = store.list(userId);
    return Scaffold(
      appBar: AppBar(title: const Text('Reminders')),
      body: items.isEmpty
          ? const Center(child: Text('No reminders scheduled yet.'))
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: items.length,
              itemBuilder: (_, i) {
                final r = items[i];
                return Card(
                  child: ListTile(
                    title: Text(r.title),
                    subtitle: Text(
                      'Due ${r.dueDate.toIsoString()} · ${r.status.name}',
                    ),
                  ),
                );
              },
            ),
    );
  }
}
