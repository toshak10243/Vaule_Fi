import 'package:flutter/services.dart';

/// Structured error thrown by native passkey adapters.
class PasskeyAdapterException implements Exception {
  const PasskeyAdapterException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => 'PasskeyAdapterException($code): $message';
}

/// Abstract platform adapter for WebAuthn / Passkey ceremonies.
///
/// Android maps to Credential Manager (`androidx.credentials`), and iOS maps to
/// `AuthenticationServices` (`ASAuthorizationPlatformPublicKeyCredentialProvider`).
abstract class PasskeyAdapter {
  Future<Map<String, dynamic>> registerPasskey({
    required Map<String, dynamic> creationOptions,
  });

  Future<Map<String, dynamic>> authenticateWithPasskey({
    required Map<String, dynamic> requestOptions,
  });
}

/// Platform MethodChannel adapter for native Android/iOS passkey APIs.
///
/// Requires production RP ID, Digital Asset Links (Android), and Associated
/// Domains (iOS) on real devices. Fails explicitly with
/// [PasskeyAdapterException] when the native channel is unavailable.
class PlatformPasskeyAdapter implements PasskeyAdapter {
  PlatformPasskeyAdapter({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(_channelName);

  static const String _channelName = 'valufi/passkeys';
  final MethodChannel _channel;

  @override
  Future<Map<String, dynamic>> registerPasskey({
    required Map<String, dynamic> creationOptions,
  }) async {
    return _invoke('register', creationOptions);
  }

  @override
  Future<Map<String, dynamic>> authenticateWithPasskey({
    required Map<String, dynamic> requestOptions,
  }) async {
    return _invoke('authenticate', requestOptions);
  }

  Future<Map<String, dynamic>> _invoke(
    String method,
    Map<String, dynamic> options,
  ) async {
    try {
      final result = await _channel.invokeMethod<Map<Object?, Object?>>(
        method,
        options,
      );
      if (result == null) {
        throw const PasskeyAdapterException(
          'EMPTY_RESPONSE',
          'Native passkey handler returned no credential payload.',
        );
      }
      return result.map((key, value) => MapEntry(key.toString(), value));
    } on MissingPluginException {
      throw const PasskeyAdapterException(
        'UNAVAILABLE',
        'Native passkey channel is not registered on this platform.',
      );
    } on PlatformException catch (e) {
      throw PasskeyAdapterException(
        e.code,
        e.message ?? 'Native passkey ceremony failed.',
      );
    }
  }
}
