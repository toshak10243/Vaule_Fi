import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/features/receipts/data/receipt_repository.dart';
import 'package:valufi_app/features/receipts/domain/receipt_models.dart';

void main() {
  test(
    'validates PDF/PNG/JPEG magic bytes and rejects spoofed or oversized files',
    () {
      final pdf = Uint8List.fromList([0x25, 0x50, 0x44, 0x46, 0x2D, 0x31]);
      final png = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A]);
      final jpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0]);
      final spoofed = Uint8List.fromList([0x41, 0x42, 0x43, 0x44]);

      expect(
        ReceiptValidation.detectAndValidateMimeType(pdf),
        'application/pdf',
      );
      expect(ReceiptValidation.detectAndValidateMimeType(png), 'image/png');
      expect(ReceiptValidation.detectAndValidateMimeType(jpeg), 'image/jpeg');
      expect(
        () => ReceiptValidation.detectAndValidateMimeType(spoofed),
        throwsA(isA<ReceiptValidationException>()),
      );
      expect(
        () => ReceiptValidation.detectAndValidateMimeType(
          Uint8List(ReceiptValidation.maxFileSizeBytes + 1),
        ),
        throwsA(isA<ReceiptValidationException>()),
      );
    },
  );

  test('sanitizes filenames and blocks path traversal', () {
    expect(
      ReceiptValidation.sanitizeDisplayName(r'C:\fakepath\bill.pdf'),
      'bill.pdf',
    );
    expect(
      () => ReceiptValidation.sanitizeDisplayName('../secret.pdf'),
      throwsA(isA<ReceiptValidationException>()),
    );
    expect(
      () => ReceiptValidation.sanitizeDisplayName('..'),
      throwsA(isA<ReceiptValidationException>()),
    );
  });

  test('isolates attachments by user and cleans up on transaction delete', () {
    final repo = InMemoryReceiptRepository();
    repo.saveAttachment(
      ReceiptAttachment(
        id: 'att-1',
        userId: 'u1',
        transactionId: 'tx-1',
        displayName: 'bill.pdf',
        mimeType: 'application/pdf',
        sizeBytes: 1024,
        createdAtUtc: DateTime.utc(2026, 12, 22),
        storageRef: 'enc/att-1.bin',
      ),
    );
    expect(repo.listForTransaction('u1', 'tx-1').length, 1);
    expect(repo.listForTransaction('u2', 'tx-1'), isEmpty);

    // u2 cannot delete u1 attachment.
    repo.deleteAttachment('u2', 'att-1');
    expect(repo.listForTransaction('u1', 'tx-1').length, 1);

    // Transaction delete cleans up owned attachments.
    repo.deleteForTransaction('u1', 'tx-1');
    expect(repo.listForUser('u1'), isEmpty);
  });
}
