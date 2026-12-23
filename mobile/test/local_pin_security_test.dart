import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/features/security/data/local_pin_service.dart';
import 'package:valufi_app/features/security/domain/app_lock_models.dart';

void main() {
  test(
    'LocalPinService configures, verifies, enforces lockout, and issues expiring user-bound grants',
    () async {
      final service = LocalPinService(
        policy: const AppLockPolicy(
          maxFailedAttempts: 3,
          lockoutDuration: Duration(minutes: 5),
          freshReauthTtl: Duration(minutes: 2),
        ),
      );
      final now = DateTime.utc(2026, 12, 23, 6, 0);

      await service.configurePin('135790');
      expect(service.isConfigured, isTrue);

      // Valid PIN issues fresh user-bound grant
      final grant = await service.verifyPin(
        userId: 'u1',
        pin: '135790',
        nowUtc: now,
      );
      expect(
        grant.isValidFor('u1', now.add(const Duration(minutes: 1))),
        isTrue,
      );
      expect(
        grant.isValidFor('u2', now.add(const Duration(minutes: 1))),
        isFalse,
      );
      expect(
        grant.isValidFor('u1', now.add(const Duration(minutes: 3))),
        isFalse,
      );

      // 3 wrong attempts trigger lockout
      for (var i = 0; i < 3; i++) {
        await expectLater(
          service.verifyPin(userId: 'u1', pin: '000000', nowUtc: now),
          throwsA(isA<PinSecurityException>()),
        );
      }
      // Even the correct PIN is rejected during active lockout
      await expectLater(
        service.verifyPin(userId: 'u1', pin: '135790', nowUtc: now),
        throwsA(
          isA<PinSecurityException>().having(
            (e) => e.code,
            'code',
            'PIN_LOCKED_OUT',
          ),
        ),
      );
    },
  );
}
