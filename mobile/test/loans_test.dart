import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/core/finance/clock.dart';
import 'package:valufi_app/core/finance/money.dart';
import 'package:valufi_app/features/loans/data/loan_repository.dart';
import 'package:valufi_app/features/loans/domain/loan_models.dart';
import 'package:valufi_app/features/security/data/locked_access_guard.dart';

void main() {
  test(
    'LoanRepository tracks borrowed principal, partial repayment, early closure, overpayment rejection, and lock guard',
    () {
      var unlocked = true;
      final repo = LoanRepository(
        guard: LockedAccessGuard(
          isUnlocked: () => unlocked,
          currentGrant: () => null,
        ),
      );
      repo.save(
        LoanRecord(
          id: 'loan-1',
          userId: 'u1',
          kind: LoanKind.borrowed,
          counterparty: 'State Bank',
          principalAmount: Money.fromMinor(10000000),
          annualInterestBps: 900,
          durationMonths: 12,
          startDate: LocalDate(2026, 12, 1),
        ),
      );

      final p1 = repo.recordPrincipalRepayment(
        userId: 'u1',
        loanId: 'loan-1',
        amount: Money.fromMinor(4000000),
      );
      expect(p1.outstandingPrincipal.toDecimalString(), '60000.00');
      expect(p1.status, LoanStatus.active);

      expect(
        () => repo.recordPrincipalRepayment(
          userId: 'u1',
          loanId: 'loan-1',
          amount: Money.fromMinor(6000100),
        ),
        throwsArgumentError,
      );

      final p2 = repo.recordPrincipalRepayment(
        userId: 'u1',
        loanId: 'loan-1',
        amount: Money.fromMinor(6000000),
      );
      expect(p2.outstandingPrincipal.toDecimalString(), '0.00');
      expect(p2.status, LoanStatus.closed);

      expect(repo.list('u2'), isEmpty);
      unlocked = false;
      expect(() => repo.list('u1'), throwsA(isA<LockedAccessException>()));
    },
  );
}
