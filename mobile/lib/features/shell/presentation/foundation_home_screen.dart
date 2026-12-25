import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_router.dart';
import '../../../app/theme/theme_mode_provider.dart';
import '../../../app/theme/valufi_colors.dart';
import '../../../app/theme/valufi_theme.dart';
import '../../../core/config/app_info.dart';
import '../../../core/widgets/valufi_logo.dart';

/// Honest P0 foundation landing screen.
/// Contains no mock balances, auth screens, or unimplemented financial CTAs.
class FoundationHomeScreen extends ConsumerWidget {
  const FoundationHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final themeMode = ref.watch(themeModeProvider);

    return Scaffold(
      appBar: AppBar(title: const ValuFiLogo(width: 108)),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: semantic.brandSurface,
                  borderRadius: BorderRadius.circular(ValuFiTheme.radiusHero),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppInfo.name,
                      style: theme.textTheme.headlineMedium?.copyWith(
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      AppInfo.tagline,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: ValuFiColors.paleMint,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Local-first personal finance foundation. Encrypted on-device storage, authentication, and ledger modules arrive in upcoming phases.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: Colors.white.withValues(alpha: 0.9),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Appearance', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 4),
                      Text(
                        'Verify light, dark, and system theme tokens.',
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: 16),
                      SegmentedButton<ThemeMode>(
                        segments: const [
                          ButtonSegment(
                            value: ThemeMode.system,
                            label: Text('System'),
                            icon: Icon(Icons.brightness_auto_outlined),
                          ),
                          ButtonSegment(
                            value: ThemeMode.light,
                            label: Text('Light'),
                            icon: Icon(Icons.light_mode_outlined),
                          ),
                          ButtonSegment(
                            value: ThemeMode.dark,
                            label: Text('Dark'),
                            icon: Icon(Icons.dark_mode_outlined),
                          ),
                        ],
                        selected: {themeMode},
                        onSelectionChanged: (selection) {
                          ref
                              .read(themeModeProvider.notifier)
                              .setMode(selection.first);
                        },
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Privacy Boundary',
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'No financial data is stored remotely. Private records remain encrypted on-device once the P0.04 SQLCipher spike and P2 ledger are implemented.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: semantic.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => context.push(AppRoutes.transactions),
                icon: const Icon(Icons.account_balance_wallet_outlined),
                label: const Text('Accounts & Transactions'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => context.push(AppRoutes.targets),
                icon: const Icon(Icons.flag_outlined),
                label: const Text('Monthly Targets & Savings'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => context.push(AppRoutes.analytics),
                icon: const Icon(Icons.bar_chart_outlined),
                label: const Text('Analytics & Statements'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => context.push(AppRoutes.vault),
                icon: const Icon(Icons.credit_card_outlined),
                label: const Text('Bank & Card Vault'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => context.push(AppRoutes.profile),
                icon: const Icon(Icons.person_outline),
                label: const Text('Profile & Preferences'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => context.push(AppRoutes.budgets),
                icon: const Icon(Icons.savings_outlined),
                label: const Text('Budgets & Savings Goals'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => context.push(AppRoutes.clients),
                icon: const Icon(Icons.work_outline),
                label: const Text('Clients & Projects'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => context.push(AppRoutes.pendingPayments),
                icon: const Icon(Icons.pending_actions_outlined),
                label: const Text('Pending Payments'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => context.push(AppRoutes.recurring),
                icon: const Icon(Icons.repeat_outlined),
                label: const Text('Recurring Transactions'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => context.push(AppRoutes.receiptOcr),
                icon: const Icon(Icons.document_scanner_outlined),
                label: const Text('Receipt OCR & Smart Capture'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
