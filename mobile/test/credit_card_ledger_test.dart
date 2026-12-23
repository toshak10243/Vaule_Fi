import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/core/finance/money.dart';
import 'package:valufi_app/features/ledger/domain/credit_card_ledger.dart';

void main() {
  test(
    'exact INR credit-card scenario: 50k bank, 10k purchase, 4k repayment',
    () {
      final opening = CreditCardLedgerSnapshot(
        bankBalance: Money.fromMinor(5000000),
        outstandingLiability: Money.zero(),
        recognizedExpenses: Money.zero(),
      );

      final afterPurchase = opening.recordPurchase(Money.fromMinor(1000000));
      final afterRepayment = afterPurchase.recordRepayment(
        Money.fromMinor(400000),
      );

      expect(afterRepayment.bankBalance.toDecimalString(), '46000.00');
      expect(afterRepayment.outstandingLiability.toDecimalString(), '6000.00');
      expect(afterRepayment.recognizedExpenses.toDecimalString(), '10000.00');
      expect(afterRepayment.netAssets.toDecimalString(), '40000.00');
    },
  );
}
