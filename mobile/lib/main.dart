import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'app/router/app_router.dart';
import 'app/theme/theme_mode_provider.dart';
import 'app/theme/valufi_theme.dart';
import 'core/config/app_info.dart';
import 'core/storage/encrypted_storage_errors.dart';
import 'core/storage/finance_storage_bootstrap.dart';
import 'core/storage/secure_key_store.dart';
import 'features/budgets/presentation/budgets_goals_screen.dart';
import 'features/clients_projects/presentation/clients_projects_screen.dart';
import 'features/pending_payments/presentation/pending_payments_screen.dart';
import 'features/receipts/data/receipt_providers.dart';
import 'features/recurring/presentation/recurring_transactions_screen.dart';
import 'features/reminders/presentation/reminders_screen.dart';
import 'features/security/data/guarded_finance_repository.dart';
import 'features/security/data/guarded_target_repository.dart';
import 'features/security/presentation/app_lock_controller.dart';
import 'features/targets/presentation/target_providers.dart';
import 'features/transactions/presentation/finance_providers.dart';
import 'features/vault/data/bank_card_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final docsDir = await getApplicationDocumentsDirectory();
    final bootstrap = FinanceStorageBootstrap(
      keyStore: PlatformSecureKeyStore(),
      directory: Directory(docsDir.path),
    );
    final storageSession = await bootstrap.openSession();
    runApp(
      ProviderScope(
        overrides: [
          financeRepositoryProvider.overrideWith(
            (ref) => GuardedFinanceRepository(
              inner: storageSession.financeStore,
              guard: ref.read(lockedAccessGuardProvider),
            ),
          ),
          targetRepositoryProvider.overrideWith(
            (ref) => GuardedTargetRepository(
              inner: storageSession.targetStore,
              guard: ref.read(lockedAccessGuardProvider),
            ),
          ),
          receiptRepositoryProvider.overrideWithValue(
            storageSession.receiptStore,
          ),
          receiptBlobStoreProvider.overrideWithValue(
            storageSession.receiptBlobStore,
          ),
          receiptKeyHexProvider.overrideWithValue(storageSession.receiptKeyHex),
          bankCardRepositoryProvider.overrideWithValue(
            storageSession.bankCardStore,
          ),
          budgetGoalStoreProvider.overrideWithValue(
            storageSession.budgetGoalStore,
          ),
          clientProjectStoreProvider.overrideWithValue(
            storageSession.clientProjectStore,
          ),
          pendingPaymentStoreProvider.overrideWithValue(
            storageSession.pendingPaymentStore,
          ),
          recurringStoreProvider.overrideWithValue(
            storageSession.recurringStore,
          ),
          reminderStoreProvider.overrideWithValue(storageSession.reminderStore),
          reminderStoreProvider.overrideWithValue(
            storageSession.reminderStore,
          ),
        ],
        child: const ValuFiApp(),
      ),
    );
  } on EncryptedStorageException catch (e) {
    // Fail closed — never fall back to plaintext or in-memory storage.
    runApp(
      MaterialApp(
        title: AppInfo.name,
        home: Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Secure storage unavailable: ${e.message}',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ValuFiApp extends ConsumerStatefulWidget {
  const ValuFiApp({super.key});

  @override
  ConsumerState<ValuFiApp> createState() => _ValuFiAppState();
}

class _ValuFiAppState extends ConsumerState<ValuFiApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      ref.read(appLockControllerProvider.notifier).lock();
    }
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp.router(
      title: AppInfo.name,
      debugShowCheckedModeBanner: false,
      theme: ValuFiTheme.light(),
      darkTheme: ValuFiTheme.dark(),
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}
