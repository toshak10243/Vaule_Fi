import 'dart:math';

import 'encrypted_storage_errors.dart';
import 'secure_key_store.dart';

/// Manages the random 256-bit database encryption key stored separately from
/// the SQLite database file in platform-backed secure storage.
///
/// The key is NEVER derived from a short PIN, NEVER hardcoded, and NEVER logged.
class DatabaseKeyManager {
  DatabaseKeyManager({
    required SecureKeyStore keyStore,
    this.storageKey = defaultStorageKey,
    Random? random,
  }) : _keyStore = keyStore,
       _random = random ?? Random.secure();

  static const String defaultStorageKey = 'valufi.db.dek.v1';
  static const int keyByteLength = 32; // 256 bits
  static final RegExp _hexKeyPattern = RegExp(r'^[0-9a-fA-F]{64}$');

  final SecureKeyStore _keyStore;
  final String storageKey;
  final Random _random;

  /// Generates a cryptographically secure 256-bit key encoded as 64 lowercase hex chars.
  String generateKeyHex() {
    final bytes = List<int>.generate(
      keyByteLength,
      (_) => _random.nextInt(256),
      growable: false,
    );
    final buffer = StringBuffer();
    for (final byte in bytes) {
      buffer.write(byte.toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }

  /// Validates that [keyHex] is exactly 64 hexadecimal characters (256 bits).
  /// Never echoes the key value in thrown exceptions.
  static String validateKeyHex(String? keyHex) {
    if (keyHex == null || keyHex.isEmpty) {
      throw const EncryptedStorageException(
        EncryptedStorageErrorCode.missingKey,
        'Database encryption key is missing.',
      );
    }
    if (!_hexKeyPattern.hasMatch(keyHex)) {
      throw const EncryptedStorageException(
        EncryptedStorageErrorCode.invalidKey,
        'Database encryption key must be a 64-character hexadecimal string (256 bits).',
      );
    }
    return keyHex.toLowerCase();
  }

  /// Reads and validates an existing key without creating a new one.
  Future<String?> readExistingKey() async {
    final raw = await _keyStore.read(storageKey);
    if (raw == null || raw.isEmpty) {
      return null;
    }
    return validateKeyHex(raw);
  }

  /// Returns the existing validated key, or creates and stores a new 256-bit key
  /// ONLY when [databaseExists] is false.
  ///
  /// Fails closed with [EncryptedStorageErrorCode.missingKey] if an encrypted
  /// database already exists on disk but its key is unavailable, preventing
  /// accidental key replacement or database loss.
  Future<String> getOrCreateKey({required bool databaseExists}) async {
    final existing = await readExistingKey();
    if (existing != null) {
      return existing;
    }
    if (databaseExists) {
      throw const EncryptedStorageException(
        EncryptedStorageErrorCode.missingKey,
        'Existing encrypted database found, but its encryption key is missing. Refusing to overwrite or generate a replacement key.',
      );
    }
    final generated = generateKeyHex();
    await _keyStore.write(storageKey, generated);
    return generated;
  }
}
