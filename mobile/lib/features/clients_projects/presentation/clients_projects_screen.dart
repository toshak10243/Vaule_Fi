import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../security/presentation/app_lock_controller.dart';
import '../data/encrypted_client_project_store.dart';

final clientProjectStoreProvider = Provider<EncryptedClientProjectStore?>((
  ref,
) {
  ref.read(lockedAccessGuardProvider).requireUnlocked();
  return null;
});

class ClientsProjectsScreen extends ConsumerWidget {
  const ClientsProjectsScreen({super.key, required this.userId});

  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(clientProjectStoreProvider);
    if (store == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Clients & Projects')),
        body: const Center(
          child: Text('Encrypted clients & projects store is not initialized.'),
        ),
      );
    }
    final clients = store.listClients(userId);
    final projects = store.listProjects(userId);
    return Scaffold(
      appBar: AppBar(title: const Text('Clients & Projects')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Clients', style: Theme.of(context).textTheme.titleMedium),
          if (clients.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text('No clients added yet.'),
              ),
            )
          else
            for (final c in clients)
              Card(
                child: ListTile(
                  title: Text(c.name),
                  subtitle: Text(c.email.isEmpty ? 'No email' : c.email),
                ),
              ),
          const SizedBox(height: 16),
          Text('Projects', style: Theme.of(context).textTheme.titleMedium),
          if (projects.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text('No projects added yet.'),
              ),
            )
          else
            for (final p in projects)
              Card(
                child: ListTile(
                  title: Text(p.name),
                  subtitle: Text(p.status.name),
                  trailing: Text(p.contractValue.toDecimalString()),
                ),
              ),
        ],
      ),
    );
  }
}
