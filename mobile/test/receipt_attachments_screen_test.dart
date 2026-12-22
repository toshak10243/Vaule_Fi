import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/features/receipts/domain/receipt_models.dart';
import 'package:valufi_app/features/receipts/presentation/receipt_attachments_screen.dart';

void main() {
  testWidgets(
    'ReceiptAttachmentsScreen lists, triggers add/preview, and confirms delete',
    (tester) async {
      var addTapped = false;
      String? previewedId;
      String? deletedId;

      final att = ReceiptAttachment(
        id: 'att-1',
        userId: 'u1',
        transactionId: 'tx-1',
        displayName: 'grocery.pdf',
        mimeType: 'application/pdf',
        sizeBytes: 1024,
        createdAtUtc: DateTime.utc(2026, 12, 22),
        storageRef: 'enc/att-1.v1.enc',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: ReceiptAttachmentsScreen(
            transactionId: 'tx-1',
            attachments: [att],
            onAddReceipt: () => addTapped = true,
            onPreviewReceipt: (a) => previewedId = a.id,
            onDeleteReceipt: (a) => deletedId = a.id,
          ),
        ),
      );

      expect(find.text('grocery.pdf'), findsOneWidget);

      await tester.tap(find.text('grocery.pdf'));
      expect(previewedId, 'att-1');

      await tester.tap(find.byTooltip('Add receipt'));
      expect(addTapped, isTrue);

      await tester.tap(find.byTooltip('Delete receipt'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(deletedId, 'att-1');
    },
  );
}
