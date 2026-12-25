import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

class BackupCryptoException implements Exception {
  const BackupCryptoException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => 'BackupCryptoException($code): $message';
}

/// Authenticated AES-256-GCM envelope for portable encrypted ValuFi backups.
///
/// Format: `[version: 1 byte (0x01)] [nonce: 12 bytes] [mac: 16 bytes] [ciphertext...]`
/// AAD binds `userId|formatVersion|schemaVersion` so archives cannot be swapped
/// across users or schema versions without detection.
class EncryptedBackupEngine {
  EncryptedBackupEngine();

  static const int formatVersion = 1;
  static const int _nonceLength = 12;
  static const int _macLength = 16;

  final AesGcm _algorithm = AesGcm.with256bits();

  List<int> _aad(String userId, int schemaVersion) =>
      utf8.encode('$userId|$formatVersion|$schemaVersion');

  SecretKey _keyFromHex(String keyHex) {
    if (keyHex.length != 64) {
      throw const BackupCryptoException(
        'INVALID_KEY',
        'Backup key must be a 32-byte (64 hex char) AES-256 key.',
      );
    }
    final bytes = Uint8List(32);
    for (var i = 0; i < 32; i++) {
      bytes[i] = int.parse(keyHex.substring(i * 2, i * 2 + 2), radix: 16);
    }
    return SecretKey(bytes);
  }

  Future<Uint8List> encrypt({
    required String keyHex,
    required String userId,
    required int schemaVersion,
    required Uint8List plaintext,
  }) async {
    final key = _keyFromHex(keyHex);
    final nonce = _algorithm.newNonce();
    final box = await _algorithm.encrypt(
      plaintext,
      secretKey: key,
      nonce: nonce,
      aad: _aad(userId, schemaVersion),
    );
    final out = BytesBuilder(copy: false)
      ..addByte(formatVersion)
      ..add(nonce)
      ..add(box.mac.bytes)
      ..add(box.cipherText);
    return out.toBytes();
  }

  Future<Uint8List> decrypt({
    required String keyHex,
    required String userId,
    required int schemaVersion,
    required Uint8List envelope,
  }) async {
    if (envelope.length < 1 + _nonceLength + _macLength) {
      throw const BackupCryptoException(
        'TRUNCATED_ARCHIVE',
        'Encrypted backup archive is truncated.',
      );
    }
    if (envelope[0] != formatVersion) {
      throw const BackupCryptoException(
        'UNSUPPORTED_VERSION',
        'Unsupported backup envelope format version.',
      );
    }
    final nonce = envelope.sublist(1, 1 + _nonceLength);
    final macBytes = envelope.sublist(
      1 + _nonceLength,
      1 + _nonceLength + _macLength,
    );
    final cipherText = envelope.sublist(1 + _nonceLength + _macLength);
    final box = SecretBox(cipherText, nonce: nonce, mac: Mac(macBytes));
    try {
      final clear = await _algorithm.decrypt(
        box,
        secretKey: _keyFromHex(keyHex),
        aad: _aad(userId, schemaVersion),
      );
      return Uint8List.fromList(clear);
    } on SecretBoxAuthenticationError {
      throw const BackupCryptoException(
        'AUTHENTICATION_FAILED',
        'Backup decryption failed: wrong key, tampered archive, or mismatched user/schema.',
      );
    }
  }
}
