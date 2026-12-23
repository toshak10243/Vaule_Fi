import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/core/storage/secure_key_store.dart';
import 'package:valufi_app/features/security/data/persistent_pin_store.dart';
import 'package:valufi_app/features/security/presentation/app_lock_controller.dart';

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
    'AppLockController manages setup, lock, wrong PIN, unlock, and logout clear',
    () async {
      final pinStore = PersistentPinStore(keyStore: _InMemorySecureKeyStore());
      final container = ProviderContainer(
        overrides: [persistentPinStoreProvider.overrideWithValue(pinStore)],
      );
      addTearDown(container.dispose);

      final ctrl = container.read(appLockControllerProvider.notifier);
      await ctrl.initializeForUser('u1');
      expect(
        container.read(appLockControllerProvider).status,
        AppLockStatus.unconfigured,
      );

      await ctrl.setupPin(userId: 'u1', pin: '135790');
      expect(
        container.read(appLockControllerProvider).status,
        AppLockStatus.unlocked,
      );

      ctrl.lock();
      expect(
        container.read(appLockControllerProvider).status,
        AppLockStatus.locked,
      );

      final bad = await ctrl.unlockWithPin(userId: 'u1', pin: '000000');
      expect(bad, isFalse);
      expect(
        container.read(appLockControllerProvider).status,
        AppLockStatus.locked,
      );

      final ok = await ctrl.unlockWithPin(userId: 'u1', pin: '135790');
      expect(ok, isTrue);
      expect(
        container.read(appLockControllerProvider).status,
        AppLockStatus.unlocked,
      );
      expect(container.read(appLockControllerProvider).grant, isNotNull);

      ctrl.clear();
      expect(
        container.read(appLockControllerProvider).status,
        AppLockStatus.locked,
      );
      expect(container.read(appLockControllerProvider).grant, isNull);
    },
  );
}
