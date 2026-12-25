import '../../../core/finance/clock.dart';
import '../../../core/finance/money.dart';

enum EmiStatus { pending, paid, overdue, skipped }

class EmiInstallment {
  const EmiInstallment({
    required this.id,
    required this.userId,
    required this.loanId,
    required this.installmentNumber,
    required this.dueDate,
    required this.principalComponent,
    required this.interestComponent,
    this.status = EmiStatus.pending,
  });

  final String id;
  final String userId;
  final String loanId;
  final int installmentNumber;
  final LocalDate dueDate;
  final Money principalComponent;
  final Money interestComponent;
  final EmiStatus status;

  Money get totalAmount => Money.fromMinor(
    principalComponent.minorUnits + interestComponent.minorUnits,
  );

  EmiInstallment copyWith({EmiStatus? status}) => EmiInstallment(
    id: id,
    userId: userId,
    loanId: loanId,
    installmentNumber: installmentNumber,
    dueDate: dueDate,
    principalComponent: principalComponent,
    interestComponent: interestComponent,
    status: status ?? this.status,
  );
}
