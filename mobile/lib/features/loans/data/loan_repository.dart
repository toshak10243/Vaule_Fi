import '../../../core/finance/money.dart';
import '../../security/data/locked_access_guard.dart';
import '../domain/loan_models.dart';

class LoanRepository {
  LoanRepository({LockedAccessGuard? guard}) : _guard = guard;

  final LockedAccessGuard? _guard;
  final Map<String, LoanRecord> _loans = {};

  void save(LoanRecord loan) {
    _guard?.requireUnlocked();
    if (loan.principalAmount.minorUnits <= 0) {
      throw ArgumentError('Loan principal must be positive.');
    }
    _loans[loan.id] = loan;
  }

  List<LoanRecord> list(String userId) {
    _guard?.requireUnlocked();
    return _loans.values
        .where((l) => l.userId == userId)
        .toList(growable: false);
  }

  LoanRecord recordPrincipalRepayment({
    required String userId,
    required String loanId,
    required Money amount,
  }) {
    _guard?.requireUnlocked();
    final loan = _loans[loanId];
    if (loan == null || loan.userId != userId) {
      throw StateError('Loan not found for user.');
    }
    if (amount.minorUnits <= 0 ||
        amount.minorUnits > loan.outstandingPrincipal.minorUnits) {
      throw ArgumentError('Repayment exceeds outstanding principal.');
    }
    final newRepaid = Money.fromMinor(
      loan.repaidPrincipal.minorUnits + amount.minorUnits,
    );
    final closed = newRepaid.minorUnits >= loan.principalAmount.minorUnits;
    final updated = loan.copyWith(
      repaidPrincipal: newRepaid,
      status: closed ? LoanStatus.closed : LoanStatus.active,
    );
    _loans[loanId] = updated;
    return updated;
  }
}
