import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/core/finance/clock.dart';
import 'package:valufi_app/core/finance/money.dart';
import 'package:valufi_app/features/analytics/data/pdf_export_adapter.dart';
import 'package:valufi_app/features/analytics/presentation/analytics_screen.dart';
import 'package:valufi_app/features/targets/data/target_repository.dart';
import 'package:valufi_app/features/targets/presentation/target_providers.dart';
import 'package:valufi_app/features/transactions/data/finance_repository.dart';
import 'package:valufi_app/features/transactions/domain/finance_models.dart';
import 'package:valufi_app/features/transactions/presentation/finance_providers.dart';

class _FakePdfExportAdapter implements PdfExportAdapter {
  _FakePdfExportAdapter({this.result = true});

  final bool result;
  int calls = 0;
  String? lastFileName;
  Uint8List? lastBytes;

  @override
  Future<bool> exportPdf({
    required String suggestedFileName,
    required Uint8List bytes,
  }) async {
    calls++;
    lastFileName = suggestedFileName;
    lastBytes = bytes;
    return result;
  }
}

void main() {
  testWidgets(
    'Export PDF shows plaintext warning, cancel skips adapter, confirm exports valid PDF',
    (tester) async {
      final repo = InMemoryFinanceRepository();
      repo.saveTransaction(
        FinanceTransaction(
          id: 'tx-1',
          userId: 'u1',
          accountId: 'acc-1',
          categoryId: 'salary',
          kind: TransactionKind.income,
          channel: PaymentChannel.digital,
          amount: Money.parse('25000'),
          date: LocalDate(2026, 12, 10),
          remarks: 'Salary',
        ),
      );
      final fakeAdapter = _FakePdfExportAdapter(result: true);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            financeRepositoryProvider.overrideWithValue(repo),
            targetRepositoryProvider.overrideWithValue(
              InMemoryTargetRepository(),
            ),
            pdfExportAdapterProvider.overrideWithValue(fakeAdapter),
          ],
          child: const MaterialApp(
            home: AnalyticsStatementsScreen(
              userId: 'u1',
              initialYear: 2026,
              initialMonth: 12,
            ),
          ),
        ),
      );

      // Tap Export PDF -> warning appears
      await tester.tap(find.byTooltip('Export PDF'));
      await tester.pumpAndSettle();
      expect(find.text('Export Statement PDF'), findsOneWidget);
      expect(find.textContaining('unencrypted'), findsOneWidget);

      // Cancel -> adapter is NOT called
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(fakeAdapter.calls, 0);

      // Tap Export PDF again -> confirm -> adapter IS called with valid PDF
      await tester.tap(find.byTooltip('Export PDF'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Export'));
      await tester.pumpAndSettle();

      expect(fakeAdapter.calls, 1);
      expect(fakeAdapter.lastFileName, 'valufi-statement-2026-12.pdf');
      expect(fakeAdapter.lastBytes, isNotNull);
      expect(fakeAdapter.lastBytes!.length, greaterThan(100));
      expect(
        String.fromCharCodes(fakeAdapter.lastBytes!.sublist(0, 5)),
        '%PDF-',
      );
      expect(find.text('Statement PDF exported.'), findsOneWidget);
    },
  );

  testWidgets('Export PDF handles adapter failure gracefully', (tester) async {
    final repo = InMemoryFinanceRepository();
    final fakeAdapter = _FakePdfExportAdapter(result: false);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          financeRepositoryProvider.overrideWithValue(repo),
          targetRepositoryProvider.overrideWithValue(
            InMemoryTargetRepository(),
          ),
          pdfExportAdapterProvider.overrideWithValue(fakeAdapter),
        ],
        child: const MaterialApp(
          home: AnalyticsStatementsScreen(
            userId: 'u1',
            initialYear: 2026,
            initialMonth: 12,
          ),
        ),
      ),
    );

    await tester.tap(find.byTooltip('Export PDF'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Export'));
    await tester.pumpAndSettle();

    expect(fakeAdapter.calls, 1);
    expect(
      find.text('PDF export canceled or unavailable on this platform.'),
      findsOneWidget,
    );
  });
}
