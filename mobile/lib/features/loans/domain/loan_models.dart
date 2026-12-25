import '../../../core/finance/clock.dart';
import '../../../core/finance/money.dart';

enum LoanKind { borrowed, lent }

enum LoanStatus { active, closed }

class LoanRecord {
  LoanRecord({
    required this.id,
    required this.userId,
    required this.kind,
    required this.counterparty,
    required this.principalAmount,
    required this.annualInterestBps,
    required this.durationMonths,
    required this.startDate,
    Money? repaidPrincipal,
    this.status = LoanStatus.active,
  }) : repaidPrincipal = repaidPrincipal ?? Money.zero();

  final String id;
  final String userId;
  final LoanKind kind;
  final String counterparty;
  final Money principalAmount;
  final int annualInterestBps;
  final int durationMonths;
  final LocalDate startDate;
  final Money repaidPrincipal;
  final LoanStatus status;

  Money get outstandingPrincipal {
    final diff = principalAmount.minorUnits - repaidPrincipal.minorUnits;
    return Money.fromMinor(diff > 0 ? diff : 0);
  }

  LoanRecord copyWith({Money? repaidPrincipal, LoanStatus? status}) =>
      LoanRecord(
        id: id,
        userId: userId,
        kind: kind,
        counterparty: counterparty,
        principalAmount: principalAmount,
        annualInterestBps: annualInterestBps,
        durationMonths: durationMonths,
        startDate: startDate,
        repaidPrincipal: repaidPrincipal ?? this.repaidPrincipal,
        status: status ?? this.status,
      );
}
