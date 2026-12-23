import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../security/presentation/app_lock_controller.dart';
import '../../transactions/presentation/finance_providers.dart';
import 'bank_card_repository.dart';
import 'bank_card_service.dart';

/// Canonical provider for bank account references & card metadata (last-4 only).
/// Overridden in `main.dart` with `EncryptedBankCardStore`.
final bankCardRepositoryProvider = Provider<BankCardRepository>(
  (ref) => InMemoryBankCardRepository(),
);

/// Ownership-enforcing service combining canonical [FinanceRepository] and
/// encrypted [BankCardRepository]. Fails closed while the app is locked.
final bankCardServiceProvider = Provider<BankCardService>((ref) {
  final guard = ref.read(lockedAccessGuardProvider);
  guard.requireUnlocked();
  return BankCardService(
    financeRepo: ref.watch(financeRepositoryProvider),
    vaultRepo: ref.watch(bankCardRepositoryProvider),
    guard: guard,
  );
});

/// Enforces fresh user-bound reauthentication before sensitive vault actions.
void requireVaultFreshReauth(Ref ref, String userId, {DateTime? nowUtc}) {
  ref
      .read(lockedAccessGuardProvider)
      .requireFreshReauth(userId, nowUtc: nowUtc);
}
