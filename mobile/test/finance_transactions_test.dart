import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/core/finance/clock.dart';
import 'package:valufi_app/core/finance/money.dart';
import 'package:valufi_app/features/transactions/data/finance_repository.dart';
import 'package:valufi_app/features/transactions/domain/finance_models.dart';

void main() {
  test(
    'balances account for opening, income, expense, transfers, edit, delete, and isolation',
    () {
      final repo = InMemoryFinanceRepository();
      repo.saveAccount(
        FinanceAccount(
          id: 'bank-1',
          userId: 'u1',
          name: 'HDFC Savings',
          type: FinanceAccountType.bank,
          openingBalance: Money.fromMinor(100000), // ₹1,000.00
        ),
      );
      repo.saveAccount(
        FinanceAccount(
          id: 'cash-1',
          userId: 'u1',
          name: 'Wallet',
          type: FinanceAccountType.cashWallet,
          openingBalance: Money.fromMinor(20000), // ₹200.00
        ),
      );
      repo.saveAccount(
        FinanceAccount(
          id: 'other-user-acc',
          userId: 'u2',
          name: 'Other',
          type: FinanceAccountType.bank,
          openingBalance: Money.fromMinor(50000),
        ),
      );

      final d1 = LocalDate(2026, 12, 1);
      repo.saveTransaction(
        FinanceTransaction(
          id: 'tx-inc',
          userId: 'u1',
          accountId: 'bank-1',
          categoryId: 'cat-salary',
          kind: TransactionKind.income,
          channel: PaymentChannel.digital,
          amount: Money.fromMinor(50000),
          date: d1,
        ),
      );
      repo.saveTransaction(
        FinanceTransaction(
          id: 'tx-exp',
          userId: 'u1',
          accountId: 'cash-1',
          categoryId: 'cat-food',
          kind: TransactionKind.expense,
          channel: PaymentChannel.cash,
          amount: Money.fromMinor(5000),
          date: d1,
        ),
      );
      repo.saveTransaction(
        FinanceTransaction(
          id: 'tx-trf',
          userId: 'u1',
          accountId: 'bank-1',
          destinationAccountId: 'cash-1',
          categoryId: 'cat-transfer',
          kind: TransactionKind.transfer,
          channel: PaymentChannel.cash,
          amount: Money.fromMinor(10000),
          date: d1,
        ),
      );

      // Bank: 1000 + 500 - 100 = 1400.00
      expect(repo.calculateAccountBalance('u1', 'bank-1').minorUnits, 140000);
      // Cash: 200 - 50 + 100 = 250.00
      expect(repo.calculateAccountBalance('u1', 'cash-1').minorUnits, 25000);
      // Transfers must NOT inflate income or expenses.
      expect(repo.calculateTotalIncome('u1').minorUnits, 50000);
      expect(repo.calculateTotalExpense('u1').minorUnits, 5000);

      // User isolation.
      expect(repo.listAccounts('u1').length, 2);
      expect(repo.listAccounts('u2').length, 1);
      expect(
        () => repo.calculateAccountBalance('u1', 'other-user-acc'),
        throwsStateError,
      );

      // Edit transaction amount and verify recalculation.
      repo.saveTransaction(
        FinanceTransaction(
          id: 'tx-exp',
          userId: 'u1',
          accountId: 'cash-1',
          categoryId: 'cat-food',
          kind: TransactionKind.expense,
          channel: PaymentChannel.cash,
          amount: Money.fromMinor(7500),
          date: d1,
        ),
      );
      expect(repo.calculateAccountBalance('u1', 'cash-1').minorUnits, 22500);

      // Delete transaction and verify recalculation.
      repo.deleteTransaction('u1', 'tx-exp');
      expect(repo.calculateAccountBalance('u1', 'cash-1').minorUnits, 30000);
      expect(repo.calculateTotalExpense('u1').minorUnits, 0);
    },
  );
}
