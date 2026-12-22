import '../../../core/finance/clock.dart';
import '../../../core/finance/money.dart';
import '../domain/finance_models.dart';

abstract class FinanceRepository {
  List<FinanceAccount> listAccounts(String userId);
  void saveAccount(FinanceAccount account);
  List<FinanceCategory> listCategories(String userId);
  void saveCategory(FinanceCategory category);
  List<FinanceTransaction> listTransactions(
    String userId, {
    TransactionKind? kind,
    PaymentChannel? channel,
    DateRange? range,
  });
  void saveTransaction(FinanceTransaction tx);
  void deleteTransaction(String userId, String txId);
  Money calculateAccountBalance(String userId, String accountId);
  Money calculateTotalIncome(String userId, {DateRange? range});
  Money calculateTotalExpense(String userId, {DateRange? range});
}

/// Canonical user-isolated in-memory finance repository using exact Money math.
/// Transfers adjust account balances without inflating income or expense totals.
class InMemoryFinanceRepository implements FinanceRepository {
  final Map<String, FinanceAccount> _accounts = {};
  final Map<String, FinanceCategory> _categories = {};
  final Map<String, FinanceTransaction> _transactions = {};

  @override
  List<FinanceAccount> listAccounts(String userId) =>
      _accounts.values.where((a) => a.userId == userId).toList(growable: false);

  @override
  void saveAccount(FinanceAccount account) {
    _accounts[account.id] = account;
  }

  @override
  List<FinanceCategory> listCategories(String userId) => _categories.values
      .where((c) => c.userId == userId)
      .toList(growable: false);

  @override
  void saveCategory(FinanceCategory category) {
    _categories[category.id] = category;
  }

  @override
  List<FinanceTransaction> listTransactions(
    String userId, {
    TransactionKind? kind,
    PaymentChannel? channel,
    DateRange? range,
  }) {
    return _transactions.values
        .where((tx) {
          if (tx.userId != userId) return false;
          if (kind != null && tx.kind != kind) return false;
          if (channel != null && tx.channel != channel) return false;
          if (range != null && !range.contains(tx.date)) return false;
          return true;
        })
        .toList(growable: false);
  }

  @override
  void saveTransaction(FinanceTransaction tx) {
    if (tx.amount.minorUnits <= 0) {
      throw ArgumentError('Transaction amount must be positive.');
    }
    if (tx.kind == TransactionKind.transfer &&
        (tx.destinationAccountId == null ||
            tx.destinationAccountId == tx.accountId)) {
      throw ArgumentError('Transfer requires a distinct destination account.');
    }
    _transactions[tx.id] = tx;
  }

  @override
  void deleteTransaction(String userId, String txId) {
    final existing = _transactions[txId];
    if (existing != null && existing.userId == userId) {
      _transactions.remove(txId);
    }
  }

  @override
  Money calculateAccountBalance(String userId, String accountId) {
    final account = _accounts[accountId];
    if (account == null || account.userId != userId) {
      throw StateError('Account not found for user.');
    }
    var balance = account.openingBalance;
    for (final tx in _transactions.values) {
      if (tx.userId != userId) continue;
      if (tx.kind == TransactionKind.income && tx.accountId == accountId) {
        balance = balance + tx.amount;
      } else if (tx.kind == TransactionKind.expense &&
          tx.accountId == accountId) {
        balance = balance - tx.amount;
      } else if (tx.kind == TransactionKind.transfer) {
        if (tx.accountId == accountId) {
          balance = balance - tx.amount;
        } else if (tx.destinationAccountId == accountId) {
          balance = balance + tx.amount;
        }
      }
    }
    return balance;
  }

  @override
  Money calculateTotalIncome(String userId, {DateRange? range}) {
    var total = Money.zero();
    for (final tx in listTransactions(
      userId,
      kind: TransactionKind.income,
      range: range,
    )) {
      total = total + tx.amount;
    }
    return total;
  }

  @override
  Money calculateTotalExpense(String userId, {DateRange? range}) {
    var total = Money.zero();
    for (final tx in listTransactions(
      userId,
      kind: TransactionKind.expense,
      range: range,
    )) {
      total = total + tx.amount;
    }
    return total;
  }
}
