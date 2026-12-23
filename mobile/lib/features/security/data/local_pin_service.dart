import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

import '../domain/app_lock_models.dart';

class PinSecurityException implements Exception {
  const PinSecurityException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => 'PinSecurityException($code): $message';
}

/// Standard PBKDF2-HMAC-SHA256 local 6-digit PIN service (100,000 iterations,
/// 16-byte CSPRNG salt, 256-bit derived key, constant-time compare, and
/// restart-persistable failed-attempt lockout). Never stores plaintext PINs.
class LocalPinService {
  LocalPinService({this.policy = const AppLockPolicy()});

  static const int kdfIterations = 100000;
  static const int kdfBits = 256;
  static final RegExp _pinFormat = RegExp(r'^\d{6}$');

  final AppLockPolicy policy;
  final Pbkdf2 _pbkdf2 = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: kdfIterations,
    bits: kdfBits,
  );

  String? _saltBase64;
  List<int>? _hashBytes;
  int _failedAttempts = 0;
  DateTime? _lockedUntilUtc;

  bool get isConfigured => _saltBase64 != null && _hashBytes != null;
  int get failedAttempts => _failedAttempts;

  Future<List<int>> _derive(String pin, List<int> salt) async {
    final key = await _pbkdf2.deriveKeyFromPassword(password: pin, nonce: salt);
    return key.extractBytes();
  }

  bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }

  Future<void> configurePin(String pin) async {
    if (!_pinFormat.hasMatch(pin)) {
      throw const PinSecurityException(
        'INVALID_PIN_FORMAT',
        'PIN must be exactly 6 digits.',
      );
    }
    final rng = Random.secure();
    final salt = List<int>.generate(16, (_) => rng.nextInt(256));
    _saltBase64 = base64Encode(salt);
    _hashBytes = await _derive(pin, salt);
    _failedAttempts = 0;
    _lockedUntilUtc = null;
  }

  Map<String, dynamic> exportVerifier() => {
    'v': 1,
    'alg': 'pbkdf2-hmac-sha256',
    'iter': kdfIterations,
    'salt': _saltBase64,
    'hash': _hashBytes == null ? null : base64Encode(_hashBytes!),
    'failed_attempts': _failedAttempts,
    'locked_until_utc': _lockedUntilUtc?.toUtc().toIso8601String(),
  };

  void restoreVerifier(Map<String, dynamic> data) {
    _saltBase64 = data['salt'] as String?;
    final hash = data['hash'] as String?;
    _hashBytes = hash == null ? null : base64Decode(hash);
    _failedAttempts = (data['failed_attempts'] as num?)?.toInt() ?? 0;
    final locked = data['locked_until_utc'] as String?;
    _lockedUntilUtc = locked == null ? null : DateTime.parse(locked).toUtc();
  }

  Future<FreshReauthGrant> verifyPin({
    required String userId,
    required String pin,
    DateTime? nowUtc,
  }) async {
    final now = (nowUtc ?? DateTime.now()).toUtc();
    if (!isConfigured) {
      throw const PinSecurityException(
        'PIN_NOT_CONFIGURED',
        'Local PIN is not configured.',
      );
    }
    if (_lockedUntilUtc != null && now.isBefore(_lockedUntilUtc!)) {
      throw const PinSecurityException(
        'PIN_LOCKED_OUT',
        'Too many failed attempts. Please try again later.',
      );
    }
    final salt = base64Decode(_saltBase64!);
    final candidate = await _derive(pin, salt);
    if (!_constantTimeEquals(candidate, _hashBytes!)) {
      _failedAttempts++;
      if (_failedAttempts >= policy.maxFailedAttempts) {
        _lockedUntilUtc = now.add(policy.lockoutDuration);
      }
      throw const PinSecurityException('INVALID_PIN', 'Incorrect PIN.');
    }
    _failedAttempts = 0;
    _lockedUntilUtc = null;
    return FreshReauthGrant(
      userId: userId,
      expiresAtUtc: now.add(policy.freshReauthTtl),
    );
  }
}
