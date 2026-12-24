import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/core/finance/clock.dart';
import 'package:valufi_app/core/finance/money.dart';
import 'package:valufi_app/features/pending_payments/data/pending_payment_repository.dart';
import 'package:valufi_app/features/pending_payments/domain/pending_payment_models.dart';
import 'package:valufi_app/features/transactions/data/finance_repository.dart';
import 'package:valufi_app/features/transactions/domain/finance_models.dart';

void main() {
  test(
    'Prompt 167 B5 acceptance scenario: partial settlements, idempotency, and over-settlement rejection',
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
      final service = PendingPaymentService(financeRepo: finance);

      service.savePayment(
        PendingPayment(
          id: 'pp-rec',
          userId: 'u1',
          kind: PendingPaymentKind.receivable,
          counterparty: 'Acme Corp',
          originalAmount: Money.fromMinor(3000000),
          dueDate: LocalDate(2026, 12, 31),
        ),
      );
      service.savePayment(
        PendingPayment(
          id: 'pp-pay',
          userId: 'u1',
          kind: PendingPaymentKind.payable,
          counterparty: 'Vendor',
          originalAmount: Money.fromMinor(1200000),
          dueDate: LocalDate(2026, 12, 20),
        ),
      );

      // Receive INR 10,000
      final recAfter = service.settle(
        userId: 'u1',
        paymentId: 'pp-rec',
        settlementId: 's-1',
        accountId: 'bank-1',
        amount: Money.fromMinor(1000000),
        date: LocalDate(2026, 12, 15),
      );
      expect(recAfter.remainingAmount.toDecimalString(), '20000.00');
      expect(recAfter.status, PendingPaymentStatus.partial);
      expect(finance.calculateTotalIncome('u1').toDecimalString(), '10000.00');

      // Repeating same settlementId must be idempotent.
      service.settle(
        userId: 'u1',
        paymentId: 'pp-rec',
        settlementId: 's-1',
        accountId: 'bank-1',
        amount: Money.fromMinor(1000000),
        date: LocalDate(2026, 12, 15),
      );
      expect(finance.calculateTotalIncome('u1').toDecimalString(), '10000.00');

      // Pay INR 5,000
      final payAfter = service.settle(
        userId: 'u1',
        paymentId: 'pp-pay',
        settlementId: 's-2',
        accountId: 'bank-1',
        amount: Money.fromMinor(500000),
        date: LocalDate(2026, 12, 16),
      );
      expect(payAfter.remainingAmount.toDecimalString(), '7000.00');
      expect(payAfter.status, PendingPaymentStatus.partial);
      expect(finance.calculateTotalExpense('u1').toDecimalString(), '5000.00');
      expect(payAfter.isOverdue(LocalDate(2026, 12, 23)), isTrue);

      // Over-settlement of INR 20,001 must be rejected with no state change.
      expect(
        () => service.settle(
          userId: 'u1',
          paymentId: 'pp-rec',
          settlementId: 's-over',
          accountId: 'bank-1',
          amount: Money.fromMinor(2000100),
          date: LocalDate(2026, 12, 17),
        ),
        throwsArgumentError,
      );
      expect(finance.calculateTotalIncome('u1').toDecimalString(), '10000.00');
    },
  );
}
