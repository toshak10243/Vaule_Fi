import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'encrypted_storage_errors.dart';

/// Abstraction over platform-protected key storage (Android Keystore / iOS Keychain).
abstract interface class SecureKeyStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// Default [SecureKeyStore] backed by `flutter_secure_storage`.
///
/// - Android uses Keystore-backed key protection with `resetOnError: false` so
///   transient keystore failures fail closed instead of wiping existing keys.
/// - iOS uses `KeychainAccessibility.first_unlock_this_device` so keys stay
///   device-bound and are not migrated across devices by iCloud backup.
class PlatformSecureKeyStore implements SecureKeyStore {
  PlatformSecureKeyStore({FlutterSecureStorage? storage})
    : _storage =
          storage ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions(resetOnError: false),
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock_this_device,
            ),
          );

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) async {
    try {
      return await _storage.read(key: key);
    } on Exception {
      throw const EncryptedStorageException(
        EncryptedStorageErrorCode.keyStorageFailure,
        'Unable to read protected key from platform secure storage.',
      );
    }
  }

  @override
  Future<void> write(String key, String value) async {
    try {
      await _storage.write(key: key, value: value);
    } on Exception {
      throw const EncryptedStorageException(
        EncryptedStorageErrorCode.keyStorageFailure,
        'Unable to write protected key to platform secure storage.',
      );
    }
  }

  @override
  Future<void> delete(String key) async {
    try {
      await _storage.delete(key: key);
    } on Exception {
      throw const EncryptedStorageException(
        EncryptedStorageErrorCode.keyStorageFailure,
        'Unable to delete protected key from platform secure storage.',
      );
    }
  }
}
