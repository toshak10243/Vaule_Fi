import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/core/finance/clock.dart';
import 'package:valufi_app/core/finance/money.dart';
import 'package:valufi_app/features/receipts/data/encrypted_receipt_blob_store.dart';
import 'package:valufi_app/features/receipts/data/encrypted_receipt_store.dart';
import 'package:valufi_app/features/receipts/data/receipt_service.dart';
import 'package:valufi_app/features/receipts/domain/receipt_models.dart';
import 'package:valufi_app/features/transactions/data/finance_repository.dart';
import 'package:valufi_app/features/transactions/domain/finance_models.dart';

void main() {
  test(
    'ReceiptService validates ownership, encrypts blob + metadata, reads back, and cleans up on delete',
    () async {
      final dir = await Directory.systemTemp.createTemp('valufi_rsvc_');
      addTearDown(() async {
        if (await dir.exists()) await dir.delete(recursive: true);
      });
      final key = '0123456789abcdef' * 4;
      final finRepo = InMemoryFinanceRepository();
      final rcptStore = EncryptedReceiptStore.open(
        file: File('${dir.path}/receipts.db'),
        keyHex: key,
      );
      addTearDown(rcptStore.close);
      final blobStore = EncryptedReceiptBlobStore(directory: dir);
      final service = ReceiptService(
        financeRepo: finRepo,
        receiptRepo: rcptStore,
        blobStore: blobStore,
      );

      finRepo.saveTransaction(
        FinanceTransaction(
          id: 'tx-1',
          userId: 'u1',
          accountId: 'bank-1',
          categoryId: 'cat-1',
          kind: TransactionKind.expense,
          channel: PaymentChannel.digital,
          amount: Money.fromMinor(50000),
          date: LocalDate(2026, 12, 22),
        ),
      );

      final pdfBytes = Uint8List.fromList(utf8.encode('%PDF-1.4 DEMO'));

      // Cross-user transaction linking rejected.
      await expectLater(
        () => service.attachReceipt(
          keyHex: key,
          userId: 'u2',
          transactionId: 'tx-1',
          rawFileName: 'bill.pdf',
          bytes: pdfBytes,
        ),
        throwsA(isA<ReceiptValidationException>()),
      );

      // Nonexistent transaction rejected.
      await expectLater(
        () => service.attachReceipt(
          keyHex: key,
          userId: 'u1',
          transactionId: 'tx-missing',
          rawFileName: 'bill.pdf',
          bytes: pdfBytes,
        ),
        throwsA(isA<ReceiptValidationException>()),
      );

      // Valid attach & authorized read roundtrip.
      final attached = await service.attachReceipt(
        keyHex: key,
        userId: 'u1',
        transactionId: 'tx-1',
        rawFileName: 'bill.pdf',
        bytes: pdfBytes,
      );
      final decrypted = await service.readAuthorizedReceipt(
        keyHex: key,
        userId: 'u1',
        transactionId: 'tx-1',
        attachmentId: attached.id,
      );
      expect(decrypted, pdfBytes);

      // Cross-user read rejected.
      await expectLater(
        () => service.readAuthorizedReceipt(
          keyHex: key,
          userId: 'u2',
          transactionId: 'tx-1',
          attachmentId: attached.id,
        ),
        throwsA(isA<ReceiptValidationException>()),
      );

      // Transaction delete removes both metadata and encrypted blob.
      await service.deleteForTransaction(userId: 'u1', transactionId: 'tx-1');
      expect(rcptStore.listForUser('u1'), isEmpty);
      expect(await blobStore.fileFor(attached.id).exists(), isFalse);
    },
  );
}
