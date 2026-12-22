import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/core/finance/clock.dart';
import 'package:valufi_app/core/finance/money.dart';
import 'package:valufi_app/features/receipts/data/encrypted_receipt_blob_store.dart';
import 'package:valufi_app/features/receipts/data/encrypted_receipt_store.dart';
import 'package:valufi_app/features/receipts/data/receipt_service.dart';
import 'package:valufi_app/features/transactions/data/finance_repository.dart';
import 'package:valufi_app/features/transactions/domain/finance_models.dart';

void main() {
  test(
    'durable cleanup tombstones survive SQLCipher reopen, recover blobs idempotently, and isolate users',
    () async {
      final tempDir = await Directory.systemTemp.createTemp('valufi_cleanup_');
      addTearDown(() async {
        if (await tempDir.exists()) await tempDir.delete(recursive: true);
      });

      final dbFile = File('${tempDir.path}/receipts.db');
      final blobDir = Directory('${tempDir.path}/blobs');
      const keyHex =
          '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';

      final financeRepo = InMemoryFinanceRepository();
      financeRepo.saveTransaction(
        FinanceTransaction(
          id: 'tx-1',
          userId: 'u1',
          accountId: 'acc-1',
          categoryId: 'cat-1',
          kind: TransactionKind.expense,
          channel: PaymentChannel.cash,
          amount: Money.fromMinor(50000),
          date: LocalDate(2026, 12, 10),
        ),
      );

      final store1 = EncryptedReceiptStore.open(file: dbFile, keyHex: keyHex);
      final blobStore = EncryptedReceiptBlobStore(directory: blobDir);
      final service1 = ReceiptService(
        financeRepo: financeRepo,
        receiptRepo: store1,
        blobStore: blobStore,
      );

      final pngBytes = Uint8List.fromList([
        0x89,
        0x50,
        0x4E,
        0x47,
        0x0D,
        0x0A,
        0x1A,
        0x0A,
        0x00,
        0x00,
        0x00,
        0x0D,
      ]);
      final att = await service1.attachReceipt(
        keyHex: keyHex,
        userId: 'u1',
        transactionId: 'tx-1',
        rawFileName: 'bill.png',
        bytes: pngBytes,
      );

      // Simulate interrupted delete: tombstone written, metadata deleted, blob still on disk
      store1.queuePendingBlobDelete('u1', att.id);
      store1.deleteAttachment('u1', att.id);
      store1.close();

      // Reopen SQLCipher DB and verify tombstone survived restart
      final store2 = EncryptedReceiptStore.open(file: dbFile, keyHex: keyHex);
      addTearDown(store2.close);
      final service2 = ReceiptService(
        financeRepo: financeRepo,
        receiptRepo: store2,
        blobStore: blobStore,
      );

      // Cross-user recovery must NOT touch u1's tombstone
      expect(await service2.recoverPendingCleanup(userId: 'u2'), 0);
      expect(store2.listPendingBlobDeletes('u1'), [att.id]);

      // u1 recovery deletes blob and clears tombstone
      expect(await service2.recoverPendingCleanup(userId: 'u1'), 1);
      expect(store2.listPendingBlobDeletes('u1'), isEmpty);

      // Repeated recovery is idempotent
      expect(await service2.recoverPendingCleanup(userId: 'u1'), 0);
    },
  );
}
