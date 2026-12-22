import 'package:flutter/material.dart';

/// Passkey enrollment prompt shown immediately after verified email OTP.
/// Never substitutes fake biometric checks for genuine WebAuthn passkeys.
class PasskeyEnrollmentScreen extends StatelessWidget {
  const PasskeyEnrollmentScreen({
    super.key,
    required this.onEnrollPasskey,
    this.isBusy = false,
    this.errorMessage,
  });

  final Future<void> Function() onEnrollPasskey;
  final bool isBusy;
  final String? errorMessage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Set Up Passkey')),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(
                    Icons.fingerprint,
                    size: 56,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Create your passkey',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Your passkey keeps your ValuFi identity passwordless. Financial records remain encrypted on this device.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium,
                  ),
                  if (errorMessage != null) ...[
                    const SizedBox(height: 16),
                    Text(
                      errorMessage!,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ],
                  const SizedBox(height: 24),
                  FilledButton.icon(
                    onPressed: isBusy ? null : onEnrollPasskey,
                    icon: const Icon(Icons.key_outlined),
                    label: Text(
                      isBusy ? 'Creating passkey...' : 'Create Passkey',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
