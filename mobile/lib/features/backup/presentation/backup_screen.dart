import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../security/presentation/app_lock_controller.dart';

class BackupScreen extends ConsumerWidget {
  const BackupScreen({super.key, required this.userId});

  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.read(lockedAccessGuardProvider).requireUnlocked();
    return Scaffold(
      appBar: AppBar(title: const Text('Encrypted Backup')),
      body: const Padding(
        padding: EdgeInsets.all(16),
        child: Card(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Local encrypted backup engine is ready. Live Google Drive OAuth upload requires external production OAuth configuration.',
            ),
          ),
        ),
      ),
    );
  }
}
