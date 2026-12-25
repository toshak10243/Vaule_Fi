import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/core/finance/clock.dart';
import 'package:valufi_app/core/finance/money.dart';
import 'package:valufi_app/features/emi/domain/emi_models.dart';

void main() {
  test('EmiInstallment computes exact total from principal and interest', () {
    final emi = EmiInstallment(
      id: 'emi-1',
      userId: 'u1',
      loanId: 'loan-1',
      installmentNumber: 1,
      dueDate: LocalDate(2027, 1, 5),
      principalComponent: Money.fromMinor(800000),
      interestComponent: Money.fromMinor(75000),
    );
    expect(emi.totalAmount.toDecimalString(), '8750.00');
    expect(emi.copyWith(status: EmiStatus.paid).status, EmiStatus.paid);
  });
}
