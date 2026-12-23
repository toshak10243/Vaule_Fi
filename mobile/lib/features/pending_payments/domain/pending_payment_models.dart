import '../../../core/finance/clock.dart';
import '../../../core/finance/money.dart';

enum PendingPaymentKind { receivable, payable }

enum PendingPaymentStatus { open, partial, settled }

class PendingPayment {
  PendingPayment({
    required this.id,
    required this.userId,
    required this.kind,
    required this.counterparty,
    required this.originalAmount,
    required this.dueDate,
    Money? settledAmount,
    this.categoryId = 'cat-general',
    this.projectId,
    this.remarks = '',
    this.isArchived = false,
  }) : settledAmount = settledAmount ?? Money.zero();

  final String id;
  final String userId;
  final PendingPaymentKind kind;
  final String counterparty;
  final Money originalAmount;
  final Money settledAmount;
  final LocalDate dueDate;
  final String categoryId;
  final String? projectId;
  final String remarks;
  final bool isArchived;

  Money get remainingAmount =>
      Money.fromMinor(originalAmount.minorUnits - settledAmount.minorUnits);

  PendingPaymentStatus get status {
    if (settledAmount.minorUnits <= 0) return PendingPaymentStatus.open;
    if (settledAmount.minorUnits >= originalAmount.minorUnits) {
      return PendingPaymentStatus.settled;
    }
    return PendingPaymentStatus.partial;
  }

  bool isOverdue(LocalDate today) =>
      status != PendingPaymentStatus.settled &&
      dueDate.toIsoString().compareTo(today.toIsoString()) < 0;

  PendingPayment copyWith({Money? settledAmount, bool? isArchived}) =>
      PendingPayment(
        id: id,
        userId: userId,
        kind: kind,
        counterparty: counterparty,
        originalAmount: originalAmount,
        settledAmount: settledAmount ?? this.settledAmount,
        dueDate: dueDate,
        categoryId: categoryId,
        projectId: projectId,
        remarks: remarks,
        isArchived: isArchived ?? this.isArchived,
      );
}
