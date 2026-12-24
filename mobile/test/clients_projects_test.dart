import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/core/finance/clock.dart';
import 'package:valufi_app/core/finance/money.dart';
import 'package:valufi_app/features/clients_projects/data/client_project_repository.dart';
import 'package:valufi_app/features/clients_projects/domain/client_project_models.dart';
import 'package:valufi_app/features/transactions/data/finance_repository.dart';
import 'package:valufi_app/features/transactions/domain/finance_models.dart';

void main() {
  test(
    'Prompt 167 C5 acceptance scenario: project contract value, income, expense, and profit',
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
      final service = ClientProjectService(financeRepo: finance);
      service.saveClient(
        const ClientRecord(id: 'c-1', userId: 'u1', name: 'Example Client'),
      );
      service.saveProject(
        ProjectRecord(
          id: 'p-1',
          userId: 'u1',
          clientId: 'c-1',
          name: 'Website Redesign',
          contractValue: Money.fromMinor(8000000),
        ),
      );

      finance.saveTransaction(
        FinanceTransaction(
          id: 'tx-inc-1',
          userId: 'u1',
          accountId: 'bank-1',
          categoryId: 'cat-proj',
          kind: TransactionKind.income,
          channel: PaymentChannel.digital,
          amount: Money.fromMinor(5000000),
          date: LocalDate(2026, 12, 10),
        ),
      );
      finance.saveTransaction(
        FinanceTransaction(
          id: 'tx-exp-1',
          userId: 'u1',
          accountId: 'bank-1',
          categoryId: 'cat-proj',
          kind: TransactionKind.expense,
          channel: PaymentChannel.digital,
          amount: Money.fromMinor(1200000),
          date: LocalDate(2026, 12, 11),
        ),
      );
      service.linkTransaction(
        userId: 'u1',
        transactionId: 'tx-inc-1',
        projectId: 'p-1',
      );
      service.linkTransaction(
        userId: 'u1',
        transactionId: 'tx-exp-1',
        projectId: 'p-1',
      );

      final s1 = service.computeSummary('u1', 'p-1');
      expect(s1.receivedIncome.toDecimalString(), '50000.00');
      expect(s1.outstandingAmount.toDecimalString(), '30000.00');
      expect(s1.realizedProfit.toDecimalString(), '38000.00');

      // After a valid INR 10,000 settlement linked to the project:
      finance.saveTransaction(
        FinanceTransaction(
          id: 'tx-inc-2',
          userId: 'u1',
          accountId: 'bank-1',
          categoryId: 'cat-proj',
          kind: TransactionKind.income,
          channel: PaymentChannel.digital,
          amount: Money.fromMinor(1000000),
          date: LocalDate(2026, 12, 12),
        ),
      );
      service.linkTransaction(
        userId: 'u1',
        transactionId: 'tx-inc-2',
        projectId: 'p-1',
      );

      final s2 = service.computeSummary('u1', 'p-1');
      expect(s2.receivedIncome.toDecimalString(), '60000.00');
      expect(s2.outstandingAmount.toDecimalString(), '20000.00');
      expect(s2.realizedProfit.toDecimalString(), '48000.00');
    },
  );
}
