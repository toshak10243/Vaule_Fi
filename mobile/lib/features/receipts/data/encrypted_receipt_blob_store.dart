import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

class ReceiptBlobException implements Exception {
  const ReceiptBlobException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => 'ReceiptBlobException($code): $message';
}

/// Versioned AES-256-GCM encrypted blob store for receipt files.
///
/// Format: `[version: 1 byte (0x01)] [nonce: 12 bytes] [mac: 16 bytes] [ciphertext...]`
/// Associated data (AAD) binds `userId|transactionId|attachmentId` so blobs
/// cannot be swapped across users or transactions.
class EncryptedReceiptBlobStore {
  EncryptedReceiptBlobStore({required Directory directory})
    : _directory = directory;

  static const int formatVersion = 1;
  static const int _nonceLength = 12;
  static const int _macLength = 16;

  final Directory _directory;
  final AesGcm _algorithm = AesGcm.with256bits();

  File fileFor(String attachmentId) {
    if (attachmentId.isEmpty ||
        attachmentId.contains('/') ||
        attachmentId.contains('\\') ||
        attachmentId.contains('..')) {
      throw const ReceiptBlobException(
        'INVALID_ID',
        'Unsafe attachment identifier.',
      );
    }
    return File('${_directory.path}/$attachmentId.v1.enc');
  }

  List<int> _aad({
    required String userId,
    required String transactionId,
    required String attachmentId,
  }) => utf8.encode('$userId|$transactionId|$attachmentId');

  SecretKey _secretKeyFromHex(String keyHex) {
    final clean = keyHex.trim();
    if (clean.length != 64) {
      throw const ReceiptBlobException(
        'INVALID_KEY',
        'Encryption key must be 32 bytes (64 hex chars).',
      );
    }
    final bytes = <int>[];
    for (var i = 0; i < 64; i += 2) {
      bytes.add(int.parse(clean.substring(i, i + 2), radix: 16));
    }
    return SecretKey(bytes);
  }

  Future<String> writeEncrypted({
    required String keyHex,
    required String userId,
    required String transactionId,
    required String attachmentId,
    required Uint8List plaintext,
  }) async {
    final key = _secretKeyFromHex(keyHex);
    final secretBox = await _algorithm.encrypt(
      plaintext,
      secretKey: key,
      aad: _aad(
        userId: userId,
        transactionId: transactionId,
        attachmentId: attachmentId,
      ),
    );
    final builder = BytesBuilder(copy: false)
      ..addByte(formatVersion)
      ..add(secretBox.nonce)
      ..add(secretBox.mac.bytes)
      ..add(secretBox.cipherText);

    if (!await _directory.exists()) {
      await _directory.create(recursive: true);
    }
    final target = fileFor(attachmentId);
    final tmp = File('${target.path}.tmp');
    try {
      await tmp.writeAsBytes(builder.takeBytes(), flush: true);
      await tmp.rename(target.path);
    } catch (_) {
      if (await tmp.exists()) await tmp.delete();
      rethrow;
    }
    return target.path;
  }

  Future<Uint8List> readDecrypted({
    required String keyHex,
    required String userId,
    required String transactionId,
    required String attachmentId,
  }) async {
    final target = fileFor(attachmentId);
    if (!await target.exists()) {
      throw const ReceiptBlobException(
        'MISSING_FILE',
        'Encrypted receipt blob does not exist.',
      );
    }
    final raw = await target.readAsBytes();
    const headerLen = 1 + _nonceLength + _macLength;
    if (raw.length < headerLen || raw[0] != formatVersion) {
      throw const ReceiptBlobException(
        'CORRUPTED_FILE',
        'Unsupported or corrupted encrypted receipt header.',
      );
    }
    final nonce = raw.sublist(1, 1 + _nonceLength);
    final macBytes = raw.sublist(1 + _nonceLength, headerLen);
    final cipherText = raw.sublist(headerLen);

    final key = _secretKeyFromHex(keyHex);
    try {
      final clear = await _algorithm.decrypt(
        SecretBox(cipherText, nonce: nonce, mac: Mac(macBytes)),
        secretKey: key,
        aad: _aad(
          userId: userId,
          transactionId: transactionId,
          attachmentId: attachmentId,
        ),
      );
      return Uint8List.fromList(clear);
    } on SecretBoxAuthenticationError {
      throw const ReceiptBlobException(
        'AUTH_FAILED',
        'Unable to authenticate encrypted receipt (wrong key, tampered data, or owner mismatch).',
      );
    }
  }

  Future<void> deleteBlob(String attachmentId) async {
    final target = fileFor(attachmentId);
    if (await target.exists()) {
      await target.delete();
    }
  }
}
