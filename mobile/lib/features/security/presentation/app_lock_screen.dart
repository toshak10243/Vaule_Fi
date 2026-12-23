import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_lock_controller.dart';

/// Production local 6-digit PIN setup and unlock screen connected directly to
/// [appLockControllerProvider]. Never logs or persists plaintext PINs.
class AppLockScreen extends ConsumerStatefulWidget {
  const AppLockScreen({required this.userId, super.key});

  final String userId;

  @override
  ConsumerState<AppLockScreen> createState() => _AppLockScreenState();
}

class _AppLockScreenState extends ConsumerState<AppLockScreen> {
  final _pinCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();

  @override
  void dispose() {
    _pinCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lockState = ref.watch(appLockControllerProvider);
    final isSetup = lockState.status == AppLockStatus.unconfigured;

    return Scaffold(
      appBar: AppBar(
        title: Text(isSetup ? 'Set Up Local PIN' : 'Unlock ValuFi'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TextField(
              controller: _pinCtrl,
              obscureText: true,
              maxLength: 6,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: '6-digit PIN'),
            ),
            if (isSetup)
              TextField(
                controller: _confirmCtrl,
                obscureText: true,
                maxLength: 6,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Confirm PIN'),
              ),
            if (lockState.error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  lockState.error!,
                  style: const TextStyle(color: Colors.red),
                ),
              ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: lockState.busy
                  ? null
                  : () async {
                      final pin = _pinCtrl.text.trim();
                      final ctrl = ref.read(appLockControllerProvider.notifier);
                      if (isSetup) {
                        if (pin != _confirmCtrl.text.trim()) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('PINs do not match.')),
                          );
                          return;
                        }
                        await ctrl.setupPin(userId: widget.userId, pin: pin);
                      } else {
                        await ctrl.unlockWithPin(
                          userId: widget.userId,
                          pin: pin,
                        );
                      }
                    },
              child: Text(isSetup ? 'Save PIN' : 'Unlock'),
            ),
            if (!isSetup) ...[
              const SizedBox(height: 12),
              TextButton.icon(
                onPressed: lockState.busy
                    ? null
                    : () => ref
                          .read(appLockControllerProvider.notifier)
                          .unlockWithBiometrics(userId: widget.userId),
                icon: const Icon(Icons.fingerprint),
                label: const Text('Unlock with Biometrics'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
