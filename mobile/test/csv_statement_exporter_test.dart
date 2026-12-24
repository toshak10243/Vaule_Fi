import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/core/finance/clock.dart';
import 'package:valufi_app/core/finance/money.dart';
import 'package:valufi_app/features/csv_export/data/csv_statement_exporter.dart';
import 'package:valufi_app/features/security/data/locked_access_guard.dart';
import 'package:valufi_app/features/transactions/data/finance_repository.dart';
import 'package:valufi_app/features/transactions/domain/finance_models.dart';

void main() {
  test(
    'CsvStatementExporter mitigates formula injection, escapes commas/quotes, and fails closed when locked',
    () {
      var unlocked = true;
      final exporter = CsvStatementExporter(
        guard: LockedAccessGuard(
          isUnlocked: () => unlocked,
          currentGrant: () => null,
        ),
      );
      final repo = InMemoryFinanceRepository();
      repo.saveTransaction(
        FinanceTransaction(
          id: 'tx-1',
          userId: 'u1',
          accountId: 'bank-1',
          categoryId: 'cat-food',
          kind: TransactionKind.expense,
          channel: PaymentChannel.digital,
          amount: Money.fromMinor(12345),
          date: LocalDate(2026, 12, 24),
          remarks: '=SUM(A1:A2), "quote"',
        ),
      );

      final csv = exporter.exportTransactions(repo: repo, userId: 'u1');
      expect(csv, contains('123.45'));
      expect(csv, contains('"\'=SUM(A1:A2), ""quote"""'));

      unlocked = false;
      expect(
        () => exporter.exportTransactions(repo: repo, userId: 'u1'),
        throwsA(isA<LockedAccessException>()),
      );
    },
  );
}
