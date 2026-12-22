import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/features/receipts/data/encrypted_receipt_blob_store.dart';

void main() {
  test(
    'AES-256-GCM blob store roundtrips, hides plaintext, and rejects tampering/wrong key/owner mismatch',
    () async {
      final dir = await Directory.systemTemp.createTemp('valufi_blob_');
      addTearDown(() async {
        if (await dir.exists()) await dir.delete(recursive: true);
      });

      final store = EncryptedReceiptBlobStore(directory: dir);
      final key = '0123456789abcdef' * 4;
      final wrongKey = 'fedcba9876543210' * 4;
      final plaintext = Uint8List.fromList(
        utf8.encode('%PDF-1.4 SECRET_INVOICE'),
      );

      final path = await store.writeEncrypted(
        keyHex: key,
        userId: 'u1',
        transactionId: 'tx-1',
        attachmentId: 'att-1',
        plaintext: plaintext,
      );

      // Stored blob must NOT contain plaintext.
      final diskBytes = await File(path).readAsBytes();
      expect(
        utf8.decode(diskBytes, allowMalformed: true),
        isNot(contains('SECRET_INVOICE')),
      );

      // Valid read roundtrips identically.
      final decrypted = await store.readDecrypted(
        keyHex: key,
        userId: 'u1',
        transactionId: 'tx-1',
        attachmentId: 'att-1',
      );
      expect(decrypted, plaintext);

      // Wrong key rejected.
      await expectLater(
        () => store.readDecrypted(
          keyHex: wrongKey,
          userId: 'u1',
          transactionId: 'tx-1',
          attachmentId: 'att-1',
        ),
        throwsA(isA<ReceiptBlobException>()),
      );

      // Cross-user AAD mismatch rejected.
      await expectLater(
        () => store.readDecrypted(
          keyHex: key,
          userId: 'u2',
          transactionId: 'tx-1',
          attachmentId: 'att-1',
        ),
        throwsA(isA<ReceiptBlobException>()),
      );

      // Tampered ciphertext rejected.
      final tampered = Uint8List.fromList(diskBytes);
      tampered[tampered.length - 1] ^= 0xFF;
      await File(path).writeAsBytes(tampered, flush: true);
      await expectLater(
        () => store.readDecrypted(
          keyHex: key,
          userId: 'u1',
          transactionId: 'tx-1',
          attachmentId: 'att-1',
        ),
        throwsA(isA<ReceiptBlobException>()),
      );
    },
  );
}
