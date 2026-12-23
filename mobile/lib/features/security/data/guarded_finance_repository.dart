import '../../../core/finance/clock.dart';
import '../../../core/finance/money.dart';
import '../../transactions/data/finance_repository.dart';
import '../../transactions/domain/finance_models.dart';
import 'locked_access_guard.dart';

/// Live method-level security wrapper around any [FinanceRepository].
///
/// Unlike construction-only provider checks, every read and mutation invokes
/// [LockedAccessGuard.requireUnlocked] dynamically so an already-obtained
/// repository reference fails closed immediately after lock, logout, or
/// account switch.
class GuardedFinanceRepository implements FinanceRepository {
  const GuardedFinanceRepository({
    required FinanceRepository inner,
    required LockedAccessGuard guard,
  }) : _inner = inner,
       _guard = guard;

  final FinanceRepository _inner;
  final LockedAccessGuard _guard;

  @override
  List<FinanceAccount> listAccounts(String userId) {
    _guard.requireUnlocked();
    return _inner.listAccounts(userId);
  }

  @override
  void saveAccount(FinanceAccount account) {
    _guard.requireUnlocked();
    _inner.saveAccount(account);
  }

  @override
  List<FinanceCategory> listCategories(String userId) {
    _guard.requireUnlocked();
    return _inner.listCategories(userId);
  }

  @override
  void saveCategory(FinanceCategory category) {
    _guard.requireUnlocked();
    _inner.saveCategory(category);
  }

  @override
  List<FinanceTransaction> listTransactions(
    String userId, {
    TransactionKind? kind,
    PaymentChannel? channel,
    DateRange? range,
  }) {
    _guard.requireUnlocked();
    return _inner.listTransactions(
      userId,
      kind: kind,
      channel: channel,
      range: range,
    );
  }

  @override
  void saveTransaction(FinanceTransaction tx) {
    _guard.requireUnlocked();
    _inner.saveTransaction(tx);
  }

  @override
  void deleteTransaction(String userId, String txId) {
    _guard.requireUnlocked();
    _inner.deleteTransaction(userId, txId);
  }

  @override
  Money calculateAccountBalance(String userId, String accountId) {
    _guard.requireUnlocked();
    return _inner.calculateAccountBalance(userId, accountId);
  }

  @override
  Money calculateTotalIncome(String userId, {DateRange? range}) {
    _guard.requireUnlocked();
    return _inner.calculateTotalIncome(userId, range: range);
  }

  @override
  Money calculateTotalExpense(String userId, {DateRange? range}) {
    _guard.requireUnlocked();
    return _inner.calculateTotalExpense(userId, range: range);
  }
}
