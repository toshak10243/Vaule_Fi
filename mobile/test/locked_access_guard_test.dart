import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/core/finance/money.dart';
import 'package:valufi_app/features/receipts/data/receipt_providers.dart';
import 'package:valufi_app/features/security/data/guarded_finance_repository.dart';
import 'package:valufi_app/features/security/data/locked_access_guard.dart';
import 'package:valufi_app/features/security/domain/app_lock_models.dart';
import 'package:valufi_app/features/security/presentation/app_lock_controller.dart';
import 'package:valufi_app/features/transactions/data/finance_repository.dart';
import 'package:valufi_app/features/transactions/domain/finance_models.dart';
import 'package:valufi_app/features/vault/data/bank_card_providers.dart';

class _TestLockController extends AppLockController {
  _TestLockController(this._initial);
  final AppLockState _initial;

  @override
  AppLockState build() => _initial;
}

void main() {
  test(
    'LockedAccessGuard rejects locked reads/writes and expired or foreign-user grants',
    () {
      var unlocked = false;
      FreshReauthGrant? grant;
      final now = DateTime.utc(2026, 12, 23, 7, 0);

      final guard = LockedAccessGuard(
        isUnlocked: () => unlocked,
        currentGrant: () => grant,
      );

      expect(guard.requireUnlocked, throwsA(isA<LockedAccessException>()));
      expect(
        () => guard.requireFreshReauth('u1', nowUtc: now),
        throwsA(isA<LockedAccessException>()),
      );

      unlocked = true;
      guard.requireUnlocked();

      // Still fails fresh reauth without valid grant
      expect(
        () => guard.requireFreshReauth('u1', nowUtc: now),
        throwsA(isA<LockedAccessException>()),
      );

      // Valid grant succeeds for u1, fails for u2 or after expiry
      grant = FreshReauthGrant(
        userId: 'u1',
        expiresAtUtc: now.add(const Duration(minutes: 2)),
      );
      guard.requireFreshReauth('u1', nowUtc: now);
      expect(
        () => guard.requireFreshReauth('u2', nowUtc: now),
        throwsA(isA<LockedAccessException>()),
      );
      expect(
        () => guard.requireFreshReauth(
          'u1',
          nowUtc: now.add(const Duration(minutes: 3)),
        ),
        throwsA(isA<LockedAccessException>()),
      );
    },
  );

  test(
    'production bankCardServiceProvider and receiptServiceProvider fail closed while locked',
    () {
      final lockedContainer = ProviderContainer(
        overrides: [
          appLockControllerProvider.overrideWith(
            () => _TestLockController(
              const AppLockState(status: AppLockStatus.locked),
            ),
          ),
        ],
      );
      addTearDown(lockedContainer.dispose);

      expect(
        () => lockedContainer.read(bankCardServiceProvider),
        throwsA(predicate((e) => e.toString().contains('APP_LOCKED'))),
      );
      expect(
        () => lockedContainer.read(receiptServiceProvider),
        throwsA(predicate((e) => e.toString().contains('APP_LOCKED'))),
      );

      final unlockedContainer = ProviderContainer(
        overrides: [
          appLockControllerProvider.overrideWith(
            () => _TestLockController(
              const AppLockState(status: AppLockStatus.unlocked),
            ),
          ),
        ],
      );
      addTearDown(unlockedContainer.dispose);

      expect(unlockedContainer.read(bankCardServiceProvider), isNotNull);
      expect(unlockedContainer.read(receiptServiceProvider), isNotNull);
    },
  );

  test(
    'already-obtained GuardedFinanceRepository reference fails closed after locking',
    () {
      var unlocked = true;
      final guard = LockedAccessGuard(
        isUnlocked: () => unlocked,
        currentGrant: () => null,
      );
      final repo = GuardedFinanceRepository(
        inner: InMemoryFinanceRepository(),
        guard: guard,
      );

      final acc = FinanceAccount(
        id: 'acc-1',
        userId: 'u1',
        name: 'Bank',
        type: FinanceAccountType.bank,
        openingBalance: Money.fromMinor(50000),
      );
      repo.saveAccount(acc);
      expect(repo.listAccounts('u1'), hasLength(1));

      // Lock the app and reuse the exact same repository reference.
      unlocked = false;
      expect(
        () => repo.listAccounts('u1'),
        throwsA(isA<LockedAccessException>()),
      );
      expect(
        () => repo.saveAccount(acc),
        throwsA(isA<LockedAccessException>()),
      );
      expect(
        () => repo.listTransactions('u1'),
        throwsA(isA<LockedAccessException>()),
      );
      expect(
        () => repo.calculateTotalIncome('u1'),
        throwsA(isA<LockedAccessException>()),
      );
      expect(
        () => repo.calculateTotalExpense('u1'),
        throwsA(isA<LockedAccessException>()),
      );
    },
  );
}
