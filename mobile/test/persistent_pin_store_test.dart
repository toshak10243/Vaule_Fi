import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/core/storage/secure_key_store.dart';
import 'package:valufi_app/features/security/data/local_pin_service.dart';
import 'package:valufi_app/features/security/data/persistent_pin_store.dart';
import 'package:valufi_app/features/security/domain/app_lock_models.dart';

class _InMemorySecureKeyStore implements SecureKeyStore {
  final Map<String, String> _data = {};

  @override
  Future<String?> read(String key) async => _data[key];

  @override
  Future<void> write(String key, String value) async => _data[key] = value;

  @override
  Future<void> delete(String key) async => _data.remove(key);
}

void main() {
  test(
    'PersistentPinStore persists PBKDF2 verifier, lockout across restart, and isolates users',
    () async {
      final secure = _InMemorySecureKeyStore();
      const policy = AppLockPolicy(
        maxFailedAttempts: 3,
        lockoutDuration: Duration(minutes: 5),
        freshReauthTtl: Duration(minutes: 2),
      );
      final now = DateTime.utc(2026, 12, 23, 6, 0);

      final store1 = PersistentPinStore(keyStore: secure, policy: policy);
      await store1.configurePin('u1', '246810');

      // Simulate restart with a brand-new PersistentPinStore instance
      final store2 = PersistentPinStore(keyStore: secure, policy: policy);
      final grant = await store2.verifyPin(
        userId: 'u1',
        pin: '246810',
        nowUtc: now,
      );
      expect(
        grant.isValidFor('u1', now.add(const Duration(minutes: 1))),
        isTrue,
      );

      // u2 has no configured PIN (isolated from u1)
      await expectLater(
        store2.verifyPin(userId: 'u2', pin: '246810', nowUtc: now),
        throwsA(
          isA<PinSecurityException>().having(
            (e) => e.code,
            'code',
            'PIN_NOT_CONFIGURED',
          ),
        ),
      );

      // Trigger lockout across restarts
      for (var i = 0; i < 3; i++) {
        await expectLater(
          store2.verifyPin(userId: 'u1', pin: '000000', nowUtc: now),
          throwsA(isA<PinSecurityException>()),
        );
      }
      final store3 = PersistentPinStore(keyStore: secure, policy: policy);
      await expectLater(
        store3.verifyPin(userId: 'u1', pin: '246810', nowUtc: now),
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
