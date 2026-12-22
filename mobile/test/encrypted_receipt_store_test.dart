import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/core/storage/encrypted_storage_errors.dart';
import 'package:valufi_app/features/receipts/data/encrypted_receipt_store.dart';
import 'package:valufi_app/features/receipts/domain/receipt_models.dart';

void main() {
  test(
    'EncryptedReceiptStore persists across reopen, rejects wrong key, and isolates users',
    () async {
      final dir = await Directory.systemTemp.createTemp('valufi_rcpt_');
      addTearDown(() async {
        if (await dir.exists()) await dir.delete(recursive: true);
      });
      final file = File('${dir.path}/receipts.db');
      final key = '0123456789abcdef' * 4;
      final wrongKey = 'fedcba9876543210' * 4;

      final store = EncryptedReceiptStore.open(file: file, keyHex: key);
      store.saveAttachment(
        ReceiptAttachment(
          id: 'att-1',
          userId: 'u1',
          transactionId: 'tx-1',
          displayName: 'invoice.pdf',
          mimeType: 'application/pdf',
          sizeBytes: 2048,
          createdAtUtc: DateTime.utc(2026, 12, 22),
          storageRef: 'enc/att-1.bin',
        ),
      );
      store.close();

      expect(
        () => EncryptedReceiptStore.open(file: file, keyHex: wrongKey),
        throwsA(isA<EncryptedStorageException>()),
      );

      final reopened = EncryptedReceiptStore.open(file: file, keyHex: key);
      addTearDown(reopened.close);
      expect(
        reopened.listForTransaction('u1', 'tx-1').single.displayName,
        'invoice.pdf',
      );
      expect(reopened.listForTransaction('u2', 'tx-1'), isEmpty);

      reopened.deleteAttachment('u2', 'att-1');
      expect(reopened.listForTransaction('u1', 'tx-1').length, 1);

      reopened.deleteForTransaction('u1', 'tx-1');
      expect(reopened.listForUser('u1'), isEmpty);
    },
  );
}
