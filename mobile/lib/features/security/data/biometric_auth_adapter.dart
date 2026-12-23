import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

/// Native biometric authentication adapter backed by `package:local_auth`.
/// Always fails closed (returns `false`) on cancellation, unavailability, or
/// platform errors so callers must fall back to the local 6-digit PIN.
class BiometricAuthAdapter {
  BiometricAuthAdapter({LocalAuthentication? localAuth})
    : _localAuth = localAuth ?? LocalAuthentication();

  final LocalAuthentication _localAuth;

  Future<bool> isAvailable() async {
    try {
      final supported = await _localAuth.isDeviceSupported();
      if (!supported) return false;
      final canCheck = await _localAuth.canCheckBiometrics;
      if (!canCheck) return false;
      final enrolled = await _localAuth.getAvailableBiometrics();
      return enrolled.isNotEmpty;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> authenticate({
    String reason = 'Unlock ValuFi to access your encrypted financial records',
  }) async {
    try {
      if (!await isAvailable()) return false;
      return await _localAuth.authenticate(
        localizedReason: reason,
        biometricOnly: true,
        persistAcrossBackgrounding: false,
      );
    } on PlatformException {
      return false;
    } on LocalAuthException {
      return false;
    }
  }
}
