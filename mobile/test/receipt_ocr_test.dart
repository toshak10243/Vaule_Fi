import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/core/finance/currency.dart';
import 'package:valufi_app/core/finance/money.dart';
import 'package:valufi_app/features/receipt_ocr/domain/receipt_ocr_models.dart';
import 'package:valufi_app/features/receipt_ocr/presentation/receipt_ocr_screen.dart';
import 'package:valufi_app/features/security/data/locked_access_guard.dart';

void main() {
  const parser = DeterministicReceiptOcrParser();

  group('DeterministicReceiptOcrParser', () {
    test('parses merchant, date, INR amount in exact paise, and category', () {
      const raw = '''
Blue Tokai Coffee Roasters
Tax Invoice #1042
Date: 15/12/2026
Cappuccino    ₹240.00
Croissant     ₹185.50
Grand Total: ₹1,425.75
Thank you for visiting!
''';

      final result = parser.parse(raw);

      expect(result.merchant.value, 'Blue Tokai Coffee Roasters');
      expect(result.merchant.confidence, greaterThanOrEqualTo(80));
      expect(result.date.value, DateTime.utc(2026, 12, 15));
      expect(result.date.confidence, greaterThanOrEqualTo(80));
      expect(
        result.totalAmount.value,
        Money.fromMinor(142575, currency: Currency.inr),
      );
      expect(result.totalAmount.confidence, 95);
      expect(result.suggestedCategory.value, 'Food & Dining');
      expect(result.warnings, isEmpty);
    });

    test('parses ISO date and Rs. prefix', () {
      const raw = '''
Apollo Pharmacy
2026-11-03
Total Amount: Rs. 320.50
''';

      final result = parser.parse(raw);

      expect(result.merchant.value, 'Apollo Pharmacy');
      expect(result.date.value, DateTime.utc(2026, 11, 3));
      expect(
        result.totalAmount.value,
        Money.fromMinor(32050, currency: Currency.inr),
      );
      expect(result.suggestedCategory.value, 'Health & Pharmacy');
    });

    test('handles empty text safely with warnings', () {
      final result = parser.parse('   \n  ');

      expect(result.isEmpty, isTrue);
      expect(result.merchant.confidence, 0);
      expect(result.date.confidence, 0);
      expect(result.totalAmount.confidence, 0);
      expect(result.warnings, isNotEmpty);
    });

    test('handles malformed text safely without throwing', () {
      final result = parser.parse('99999\n31/02/2026\nTotal: invalid\n###');

      expect(result.date.value, isNull);
      expect(result.totalAmount.value, isNull);
      expect(result.warnings.length, greaterThanOrEqualTo(2));
    });
  });

  group('LocalReceiptOcrService', () {
    test('blocks scan and confirm when app is locked', () async {
      final guard = LockedAccessGuard(
        isUnlocked: () => false,
        currentGrant: () => null,
      );
      final service = LocalReceiptOcrService(accessGuard: guard);

      expect(
        () => service.scanText('DMart\nTotal: ₹500.00'),
        throwsA(isA<LockedAccessException>()),
      );
      expect(
        () => service.confirmDraft(
          draft: ConfirmedReceiptDraft(
            submissionKey: 'k-1',
            merchant: 'DMart',
            date: DateTime.utc(2026, 12, 1),
            totalAmount: Money.fromMinor(50000, currency: Currency.inr),
            category: 'Groceries',
            rawText: 'DMart\nTotal: ₹500.00',
          ),
          onCommit: (_) async {},
        ),
        throwsA(isA<LockedAccessException>()),
      );
    });

    test('prevents duplicate submissions for the same submissionKey', () async {
      final service = LocalReceiptOcrService();
      var commitCount = 0;
      final draft = ConfirmedReceiptDraft(
        submissionKey: 'dup-key-1',
        merchant: 'Swiggy',
        date: DateTime.utc(2026, 12, 10),
        totalAmount: Money.fromMinor(45000, currency: Currency.inr),
        category: 'Food & Dining',
        rawText: 'Swiggy\nTotal: ₹450.00',
      );

      await service.confirmDraft(
        draft: draft,
        onCommit: (_) async {
          commitCount++;
        },
      );
      expect(commitCount, 1);

      expect(
        () => service.confirmDraft(
          draft: draft,
          onCommit: (_) async {
            commitCount++;
          },
        ),
        throwsA(
          isA<ReceiptOcrException>().having(
            (e) => e.code,
            'code',
            'DUPLICATE_SUBMISSION',
          ),
        ),
      );
      expect(commitCount, 1);
    });
  });

  group('ReceiptOcrScreen', () {
    testWidgets('requires explicit confirmation before creating transaction', (
      tester,
    ) async {
      ConfirmedReceiptDraft? confirmed;
      final service = LocalReceiptOcrService();

      await tester.pumpWidget(
        MaterialApp(
          home: ReceiptOcrScreen(
            userId: 'user-1',
            service: service,
            onConfirmTransaction: (draft) async {
              confirmed = draft;
            },
          ),
        ),
      );

      await tester.enterText(
        find.byKey(const Key('receipt_ocr_raw_text')),
        'Fresh Mart\nDate: 2026-12-20\nGrand Total: ₹299.50',
      );
      await tester.tap(find.byKey(const Key('receipt_ocr_extract_btn')));
      await tester.pumpAndSettle();

      // Extraction alone must NOT auto-create a transaction.
      expect(confirmed, isNull);
      expect(find.text('Fresh Mart'), findsOneWidget);
      expect(find.text('299.50'), findsOneWidget);

      final confirmBtn = find.byKey(const Key('receipt_ocr_confirm_btn'));
      await tester.ensureVisible(confirmBtn);
      await tester.pumpAndSettle();
      await tester.tap(confirmBtn);
      await tester.pumpAndSettle();

      expect(confirmed, isNotNull);
      expect(confirmed!.merchant, 'Fresh Mart');
      expect(
        confirmed!.totalAmount,
        Money.fromMinor(29950, currency: Currency.inr),
      );
      expect(confirmed!.category, 'Groceries');
      expect(find.byKey(const Key('receipt_ocr_status')), findsOneWidget);
    });
  });
}
