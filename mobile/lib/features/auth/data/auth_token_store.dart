import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Isolated secure storage for consumer refresh tokens.
/// Uses a dedicated key namespace separate from the SQLCipher database key
/// so logging out NEVER deletes encrypted local financial records.
abstract interface class AuthTokenStore {
  Future<String?> readRefreshToken();
  Future<void> writeRefreshToken(String token);
  Future<void> clearRefreshToken();
}

class SecureAuthTokenStore implements AuthTokenStore {
  SecureAuthTokenStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const refreshTokenKey = 'valufi.auth.refresh_token';
  final FlutterSecureStorage _storage;

  @override
  Future<String?> readRefreshToken() => _storage.read(key: refreshTokenKey);

  @override
  Future<void> writeRefreshToken(String token) =>
      _storage.write(key: refreshTokenKey, value: token);

  @override
  Future<void> clearRefreshToken() => _storage.delete(key: refreshTokenKey);
}

class InMemoryAuthTokenStore implements AuthTokenStore {
  String? _token;

  @override
  Future<String?> readRefreshToken() async => _token;

  @override
  Future<void> writeRefreshToken(String token) async {
    _token = token;
  }

  @override
  Future<void> clearRefreshToken() async {
    _token = null;
  }
}
