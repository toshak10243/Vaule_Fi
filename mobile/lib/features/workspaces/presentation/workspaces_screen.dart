import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../security/presentation/app_lock_controller.dart';
import '../domain/workspace_models.dart';

final workspaceListProvider = Provider<List<WorkspaceRecord>>((ref) {
  ref.read(lockedAccessGuardProvider).requireUnlocked();
  return const [];
});

class WorkspacesScreen extends ConsumerWidget {
  const WorkspacesScreen({super.key, required this.userId});

  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(workspaceListProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Workspaces')),
      body: items.isEmpty
          ? const Center(child: Text('No workspaces configured yet.'))
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: items.length,
              itemBuilder: (_, i) {
                final w = items[i];
                return Card(
                  child: ListTile(
                    title: Text(w.name),
                    subtitle: Text(w.kind.name),
                  ),
                );
              },
            ),
    );
  }
}
