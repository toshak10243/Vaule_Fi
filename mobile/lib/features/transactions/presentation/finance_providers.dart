import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/finance/clock.dart';
import '../../../core/finance/money.dart';
import '../data/finance_repository.dart';
import '../domain/finance_models.dart';

/// Canonical provider for the finance repository.
/// Override with `EncryptedFinanceStore` at app bootstrap using `DatabaseKeyManager`.
final financeRepositoryProvider = Provider<FinanceRepository>(
  (ref) => InMemoryFinanceRepository(),
);

class FinanceFilter {
  const FinanceFilter({this.kind, this.channel});

  final TransactionKind? kind;
  final PaymentChannel? channel;
}

class FinanceOverviewState {
  const FinanceOverviewState({
    required this.accounts,
    required this.balances,
    required this.transactions,
    required this.totalIncome,
    required this.totalExpense,
    this.filter = const FinanceFilter(),
  });

  final List<FinanceAccount> accounts;
  final Map<String, Money> balances;
  final List<FinanceTransaction> transactions;
  final Money totalIncome;
  final Money totalExpense;
  final FinanceFilter filter;
}

FinanceOverviewState loadFinanceOverview({
  required FinanceRepository repo,
  required String userId,
  FinanceFilter filter = const FinanceFilter(),
  DateRange? range,
}) {
  final accounts = repo.listAccounts(userId);
  final balances = {
    for (final a in accounts) a.id: repo.calculateAccountBalance(userId, a.id),
  };
  final transactions = repo.listTransactions(
    userId,
    kind: filter.kind,
    channel: filter.channel,
    range: range,
  );
  return FinanceOverviewState(
    accounts: accounts,
    balances: balances,
    transactions: transactions,
    totalIncome: repo.calculateTotalIncome(userId, range: range),
    totalExpense: repo.calculateTotalExpense(userId, range: range),
    filter: filter,
  );
}
