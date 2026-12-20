/// Typed failure codes for ValuFi encrypted local storage operations.
enum EncryptedStorageErrorCode {
  missingKey,
  invalidKey,
  cipherUnavailable,
  decryptionFailed,
  keyStorageFailure,
  databaseOpenFailed,
  databaseClosed,
  invalidDatabasePath,
}

/// Safe exception thrown by key management and encrypted database operations.
///
/// Messages intentionally exclude encryption keys, passphrases, and plaintext
/// database contents so secrets cannot leak into logs or error reports.
class EncryptedStorageException implements Exception {
  const EncryptedStorageException(this.code, this.message);

  final EncryptedStorageErrorCode code;
  final String message;

  @override
  String toString() => 'EncryptedStorageException(${code.name}): $message';
}
