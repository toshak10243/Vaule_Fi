import 'package:flutter_test/flutter_test.dart';
import 'package:valufi/core/finance/clock.dart';
import 'package:valufi/core/finance/money.dart';
import 'package:valufi/features/reports/domain/advanced_reports_models.dart';
import 'package:valufi/features/transactions/data/finance_repository.dart';
import 'package:valufi/features/transactions/domain/finance_models.dart';

void main() {
  const userId = 'user-1';
  const engine = AdvancedFinancialReportEngine();

  InMemoryFinanceRepository seedRepo() {
    final repo = InMemoryFinanceRepository();
    repo.createAccount(
      FinanceAccount(
        id: 'acc-bank',
        userId: userId,
        name: 'Bank',
        type: FinanceAccountType.bank,
        openingBalance: Money.zero(),
      ),
    );
    repo.createAccount(
      FinanceAccount(
        id: 'acc-cash',
        userId: userId,
        name: 'Cash Wallet',
        type: FinanceAccountType.cashWallet,
        openingBalance: Money.zero(),
      ),
    );
    repo.createCategory(
      const FinanceCategory(
        id: 'cat-salary',
        userId: userId,
        name: 'Salary',
        kind: TransactionKind.income,
      ),
    );
    repo.createCategory(
      const FinanceCategory(
        id: 'cat-food',
        userId: userId,
        name: 'Food',
        kind: TransactionKind.expense,
      ),
    );
    repo.createCategory(
      const FinanceCategory(
        id: 'cat-rent',
        userId: userId,
        name: 'Rent',
        kind: TransactionKind.expense,
      ),
    );
    repo.createCategory(
      const FinanceCategory(
        id: 'cat-transfer',
        userId: userId,
        name: 'Transfer',
        kind: TransactionKind.transfer,
      ),
    );

    // Previous month (November 2026)
    repo.recordTransaction(
      FinanceTransaction(
        id: 'tx-nov-inc',
        userId: userId,
        accountId: 'acc-bank',
        categoryId: 'cat-salary',
        kind: TransactionKind.income,
        channel: PaymentChannel.digital,
        amount: Money.fromMinor(400000), // 4000.00
        date: const LocalDate(2026, 11, 5),
      ),
    );
    repo.recordTransaction(
      FinanceTransaction(
        id: 'tx-nov-exp',
        userId: userId,
        accountId: 'acc-bank',
        categoryId: 'cat-rent',
        kind: TransactionKind.expense,
        channel: PaymentChannel.digital,
        amount: Money.fromMinor(150000), // 1500.00
        date: const LocalDate(2026, 11, 10),
      ),
    );

    // Current month (December 2026)
    repo.recordTransaction(
      FinanceTransaction(
        id: 'tx-dec-inc',
        userId: userId,
        accountId: 'acc-bank',
        categoryId: 'cat-salary',
        kind: TransactionKind.income,
        channel: PaymentChannel.digital,
        amount: Money.fromMinor(500050), // 5000.50
        date: const LocalDate(2026, 12, 1),
      ),
    );
    repo.recordTransaction(
      FinanceTransaction(
        id: 'tx-dec-rent',
        userId: userId,
        accountId: 'acc-bank',
        categoryId: 'cat-rent',
        kind: TransactionKind.expense,
        channel: PaymentChannel.digital,
        amount: Money.fromMinor(150000), // 1500.00
        date: const LocalDate(2026, 12, 5),
      ),
    );
    repo.recordTransaction(
      FinanceTransaction(
        id: 'tx-dec-food',
        userId: userId,
        accountId: 'acc-cash',
        categoryId: 'cat-food',
        kind: TransactionKind.expense,
        channel: PaymentChannel.cash,
        amount: Money.fromMinor(50025), // 500.25
        date: const LocalDate(2026, 12, 12),
      ),
    );
    repo.recordTransaction(
      FinanceTransaction(
        id: 'tx-dec-xfer',
        userId: userId,
        accountId: 'acc-bank',
        destinationAccountId: 'acc-cash',
        categoryId: 'cat-transfer',
        kind: TransactionKind.transfer,
        channel: PaymentChannel.digital,
        amount: Money.fromMinor(100000), // 1000.00 internal transfer
        date: const LocalDate(2026, 12, 8),
      ),
    );
    return repo;
  }

  test('computes exact Money cash flow and excludes internal transfers', () {
    final repo = seedRepo();
    final filter = ReportPeriodFilter.monthly(year: 2026, month: 12);
    final report = engine.generate(
      repository: repo,
      userId: userId,
      filter: filter,
    );

    expect(report.cashFlow.totalIncome.minorUnits, 500050);
    expect(report.cashFlow.totalExpense.minorUnits, 200025);
    expect(report.cashFlow.netCashFlow.minorUnits, 300025);
    expect(report.cashFlow.transferExcludedCount, 1);
  });

  test('computes category breakdown sorted by total descending', () {
    final repo = seedRepo();
    final report = engine.generate(
      repository: repo,
      userId: userId,
      filter: ReportPeriodFilter.monthly(year: 2026, month: 12),
    );

    expect(report.expenseCategories.length, 2);
    expect(report.expenseCategories[0].categoryName, 'Rent');
    expect(report.expenseCategories[0].total.minorUnits, 150000);
    expect(report.expenseCategories[1].categoryName, 'Food');
    expect(report.expenseCategories[1].total.minorUnits, 50025);
  });

  test('computes payment-channel breakdown excluding transfers', () {
    final repo = seedRepo();
    final report = engine.generate(
      repository: repo,
      userId: userId,
      filter: ReportPeriodFilter.monthly(year: 2026, month: 12),
    );

    final cash = report.channelBreakdown.firstWhere(
      (c) => c.channel == PaymentChannel.cash,
    );
    final digital = report.channelBreakdown.firstWhere(
      (c) => c.channel == PaymentChannel.digital,
    );

    expect(cash.expenseTotal.minorUnits, 50025);
    expect(cash.transactionCount, 1);
    expect(digital.incomeTotal.minorUnits, 500050);
    expect(digital.expenseTotal.minorUnits, 150000);
    expect(digital.transactionCount, 2);
  });

  test('supports custom date range filtering', () {
    final repo = seedRepo();
    final report = engine.generate(
      repository: repo,
      userId: userId,
      filter: ReportPeriodFilter.custom(
        range: const DateRange(
          start: LocalDate(2026, 12, 10),
          end: LocalDate(2026, 12, 20),
        ),
      ),
    );

    expect(report.cashFlow.totalIncome.minorUnits, 0);
    expect(report.cashFlow.totalExpense.minorUnits, 50025);
    expect(report.cashFlow.netCashFlow.minorUnits, -50025);
    expect(report.transactionCount, 1);
  });

  test('computes comparative deltas against previous period', () {
    final repo = seedRepo();
    final report = engine.generate(
      repository: repo,
      userId: userId,
      filter: ReportPeriodFilter.monthly(
        year: 2026,
        month: 12,
        includePreviousPeriod: true,
      ),
    );

    expect(report.cashFlow.previousIncome?.minorUnits, 400000);
    expect(report.cashFlow.previousExpense?.minorUnits, 150000);
    expect(report.cashFlow.incomeDelta?.minorUnits, 100050);
    expect(report.cashFlow.expenseDelta?.minorUnits, 50025);
    expect(report.cashFlow.netCashFlowDelta?.minorUnits, 50025);
  });
}
