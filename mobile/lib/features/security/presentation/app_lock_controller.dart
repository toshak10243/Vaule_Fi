import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/secure_key_store.dart';
import '../data/biometric_auth_adapter.dart';
import '../data/local_pin_service.dart';
import '../data/locked_access_guard.dart';
import '../data/persistent_pin_store.dart';
import '../domain/app_lock_models.dart';

enum AppLockStatus { unconfigured, locked, unlocked }

class AppLockState {
  const AppLockState({
    this.status = AppLockStatus.locked,
    this.grant,
    this.error,
    this.busy = false,
    this.biometricEnabled = false,
  });

  final AppLockStatus status;
  final FreshReauthGrant? grant;
  final String? error;
  final bool busy;
  final bool biometricEnabled;
}

final persistentPinStoreProvider = Provider<PersistentPinStore>(
  (ref) => PersistentPinStore(keyStore: PlatformSecureKeyStore()),
);

final biometricAuthAdapterProvider = Provider<BiometricAuthAdapter>(
  (ref) => BiometricAuthAdapter(),
);

final appLockControllerProvider =
    NotifierProvider<AppLockController, AppLockState>(AppLockController.new);

/// Centralized fail-closed guard bound to the live [appLockControllerProvider].
final lockedAccessGuardProvider = Provider<LockedAccessGuard>((ref) {
  return LockedAccessGuard(
    isUnlocked: () =>
        ref.read(appLockControllerProvider).status == AppLockStatus.unlocked,
    currentGrant: () => ref.read(appLockControllerProvider).grant,
  );
});

/// Manages local PIN lock lifecycle, serialized verification attempts,
/// expiring user-bound fresh reauthentication grants, and logout clearing.
class AppLockController extends Notifier<AppLockState> {
  PersistentPinStore get _store => ref.read(persistentPinStoreProvider);
  BiometricAuthAdapter get _biometrics =>
      ref.read(biometricAuthAdapterProvider);
  bool _verifying = false;
  int _generation = 0;
  Timer? _inactivityTimer;
  Duration inactivityTimeout = const Duration(minutes: 5);

  @override
  AppLockState build() {
    ref.onDispose(_cancelInactivityTimer);
    return const AppLockState();
  }

  void _cancelInactivityTimer() {
    _inactivityTimer?.cancel();
    _inactivityTimer = null;
  }

  void recordActivity() {
    if (state.status != AppLockStatus.unlocked) return;
    _cancelInactivityTimer();
    _inactivityTimer = Timer(inactivityTimeout, lock);
  }

  Future<void> setBiometricEnabled({
    required String userId,
    required bool enabled,
  }) async {
    await _store.setBiometricEnabled(userId, enabled);
    state = AppLockState(
      status: state.status,
      grant: state.grant,
      error: state.error,
      busy: state.busy,
      biometricEnabled: enabled,
    );
  }

  Future<void> initializeForUser(String userId) async {
    final service = await _store.loadForUser(userId);
    final bioEnabled = await _store.isBiometricEnabled(userId);
    state = AppLockState(
      status: service.isConfigured
          ? AppLockStatus.locked
          : AppLockStatus.unconfigured,
      biometricEnabled: bioEnabled,
    );
  }

  Future<void> setupPin({required String userId, required String pin}) async {
    state = AppLockState(status: state.status, busy: true);
    try {
      await _store.configurePin(userId, pin);
      state = const AppLockState(status: AppLockStatus.unlocked);
    } on PinSecurityException catch (e) {
      state = AppLockState(
        status: AppLockStatus.unconfigured,
        error: e.message,
      );
    }
  }

  Future<bool> unlockWithPin({
    required String userId,
    required String pin,
    DateTime? nowUtc,
  }) async {
    if (_verifying) return false;
    _verifying = true;
    state = const AppLockState(status: AppLockStatus.locked, busy: true);
    try {
      final grant = await _store.verifyPin(
        userId: userId,
        pin: pin,
        nowUtc: nowUtc,
      );
      state = AppLockState(
        status: AppLockStatus.unlocked,
        grant: grant,
        biometricEnabled: state.biometricEnabled,
      );
      recordActivity();
      return true;
    } on PinSecurityException catch (e) {
      state = AppLockState(status: AppLockStatus.locked, error: e.message);
      return false;
    } finally {
      _verifying = false;
    }
  }

  Future<bool> unlockWithBiometrics({
    required String userId,
    DateTime? nowUtc,
  }) async {
    if (_verifying || !state.biometricEnabled) return false;
    _verifying = true;
    final gen = ++_generation;
    try {
      final ok = await _biometrics.authenticate();
      if (!ok || gen != _generation) return false;
      final now = (nowUtc ?? DateTime.now()).toUtc();
      state = AppLockState(
        status: AppLockStatus.unlocked,
        grant: FreshReauthGrant(
          userId: userId,
          expiresAtUtc: now.add(const Duration(minutes: 5)),
        ),
        biometricEnabled: state.biometricEnabled,
      );
      recordActivity();
      return true;
    } finally {
      _verifying = false;
    }
  }

  void lock() {
    _cancelInactivityTimer();
    _generation++;
    state = AppLockState(
      status: AppLockStatus.locked,
      biometricEnabled: state.biometricEnabled,
    );
  }

  void clear() {
    _cancelInactivityTimer();
    _generation++;
    state = const AppLockState(status: AppLockStatus.locked);
  }
}
