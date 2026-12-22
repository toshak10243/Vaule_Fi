import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/core/finance/clock.dart';
import 'package:valufi_app/core/finance/money.dart';
import 'package:valufi_app/features/analytics/data/analytics_engine.dart';
import 'package:valufi_app/features/analytics/data/pdf_statement_generator.dart';
import 'package:valufi_app/features/transactions/domain/finance_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('generates valid local PDF bytes for populated INR statement', () async {
    final range = DateRange(
      startInclusive: LocalDate(2026, 12, 1),
      endExclusive: LocalDate(2027, 1, 1),
    );
    final stmt = AnalyticsEngine.buildStatement(
      userId: 'u1',
      range: range,
      transactions: [
        FinanceTransaction(
          id: 't1',
          userId: 'u1',
          accountId: 'bank-1',
          categoryId: 'cat-salary',
          kind: TransactionKind.income,
          channel: PaymentChannel.digital,
          amount: Money.fromMinor(3500000),
          date: LocalDate(2026, 12, 10),
          remarks: 'December Salary',
        ),
      ],
    );

    final bytes = await PdfStatementGenerator.generate(
      statement: stmt,
      currencyCode: 'INR',
    );
    expect(bytes.length, greaterThan(500));
    expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
  });

  test('generates valid local PDF bytes for empty statement', () async {
    final range = DateRange(
      startInclusive: LocalDate(2026, 11, 1),
      endExclusive: LocalDate(2026, 12, 1),
    );
    final stmt = AnalyticsEngine.buildStatement(
      userId: 'u1',
      range: range,
      transactions: const [],
    );

    final bytes = await PdfStatementGenerator.generate(
      statement: stmt,
      currencyCode: 'INR',
    );
    expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
  });
}
