import 'dart:convert';

import '../../../core/storage/secure_key_store.dart';
import '../domain/app_lock_models.dart';
import 'local_pin_service.dart';

/// Persists user-scoped versioned PIN verifiers, salts, KDF parameters,
/// failed-attempt counters, and lockout state via [SecureKeyStore].
/// Never stores plaintext PINs or derives the SQLCipher DB key from the PIN.
class PersistentPinStore {
  PersistentPinStore({
    required SecureKeyStore keyStore,
    this.policy = const AppLockPolicy(),
  }) : _keyStore = keyStore;

  final SecureKeyStore _keyStore;
  final AppLockPolicy policy;

  static String _storageKey(String userId) => 'valufi_pin_verifier_v1_$userId';
  static String _bioOptInKey(String userId) => 'valufi_bio_opt_in_v1_$userId';

  Future<bool> isBiometricEnabled(String userId) async {
    final raw = await _keyStore.read(_bioOptInKey(userId));
    return raw == 'true';
  }

  Future<void> setBiometricEnabled(String userId, bool enabled) =>
      _keyStore.write(_bioOptInKey(userId), enabled ? 'true' : 'false');

  Future<LocalPinService> loadForUser(String userId) async {
    final service = LocalPinService(policy: policy);
    final raw = await _keyStore.read(_storageKey(userId));
    if (raw != null && raw.isNotEmpty) {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      service.restoreVerifier(decoded);
    }
    return service;
  }

  Future<void> saveForUser(String userId, LocalPinService service) => _keyStore
      .write(_storageKey(userId), jsonEncode(service.exportVerifier()));

  Future<void> configurePin(String userId, String pin) async {
    final service = LocalPinService(policy: policy);
    await service.configurePin(pin);
    await saveForUser(userId, service);
  }

  Future<FreshReauthGrant> verifyPin({
    required String userId,
    required String pin,
    DateTime? nowUtc,
  }) async {
    final service = await loadForUser(userId);
    try {
      final grant = await service.verifyPin(
        userId: userId,
        pin: pin,
        nowUtc: nowUtc,
      );
      await saveForUser(userId, service);
      return grant;
    } catch (_) {
      await saveForUser(userId, service);
      rethrow;
    }
  }
}
