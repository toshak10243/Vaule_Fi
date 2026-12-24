import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/core/finance/clock.dart';
import 'package:valufi_app/core/finance/money.dart';
import 'package:valufi_app/features/recurring/data/recurring_transaction_repository.dart';
import 'package:valufi_app/features/recurring/domain/recurring_transaction_models.dart';
import 'package:valufi_app/features/transactions/data/finance_repository.dart';
import 'package:valufi_app/features/transactions/domain/finance_models.dart';

void main() {
  test(
    'Prompt 167 D5 acceptance scenario: salary, rent, subscription, and idempotent reconciliation',
    () {
      final finance = InMemoryFinanceRepository();
      finance.saveAccount(
        FinanceAccount(
          id: 'bank-1',
          userId: 'u1',
          name: 'Bank',
          type: FinanceAccountType.bank,
          openingBalance: Money.zero(),
        ),
      );
      final service = RecurringTransactionService(financeRepo: finance);

      service.saveRule(
        RecurringRule(
          id: 'r-salary',
          userId: 'u1',
          accountId: 'bank-1',
          categoryId: 'cat-salary',
          kind: TransactionKind.income,
          channel: PaymentChannel.digital,
          amount: Money.fromMinor(5000000),
          frequency: RecurrenceFrequency.monthly,
          startDate: LocalDate(2026, 12, 1),
        ),
      );
      service.saveRule(
        RecurringRule(
          id: 'r-rent',
          userId: 'u1',
          accountId: 'bank-1',
          categoryId: 'cat-rent',
          kind: TransactionKind.expense,
          channel: PaymentChannel.digital,
          amount: Money.fromMinor(1200000),
          frequency: RecurrenceFrequency.monthly,
          startDate: LocalDate(2026, 12, 1),
        ),
      );
      service.saveRule(
        RecurringRule(
          id: 'r-sub',
          userId: 'u1',
          accountId: 'bank-1',
          categoryId: 'cat-sub',
          kind: TransactionKind.expense,
          channel: PaymentChannel.digital,
          amount: Money.fromMinor(99900),
          frequency: RecurrenceFrequency.monthly,
          startDate: LocalDate(2026, 12, 1),
        ),
      );

      final created1 = service.reconcileDue(
        userId: 'u1',
        asOfDate: LocalDate(2026, 12, 15),
      );
      expect(created1, 3);
      expect(finance.calculateTotalIncome('u1').toDecimalString(), '50000.00');
      expect(finance.calculateTotalExpense('u1').toDecimalString(), '12999.00');
      expect(
        finance.calculateAccountBalance('u1', 'bank-1').toDecimalString(),
        '37001.00',
      );

      // Re-running reconciliation for the same date creates 0 duplicates.
      final created2 = service.reconcileDue(
        userId: 'u1',
        asOfDate: LocalDate(2026, 12, 15),
      );
      expect(created2, 0);
    },
  );

  test('month-end and leap-year clamping preserves anchor day', () {
    final jan31 = LocalDate(2024, 1, 31);
    final feb = RecurrenceEngine.nextOccurrence(
      jan31,
      RecurrenceFrequency.monthly,
      anchorDay: 31,
    );
    expect(feb.toIsoString(), '2024-02-29'); // 2024 is leap year
    final mar = RecurrenceEngine.nextOccurrence(
      feb,
      RecurrenceFrequency.monthly,
      anchorDay: 31,
    );
    expect(mar.toIsoString(), '2024-03-31');
  });
}
