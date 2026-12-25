import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/core/finance/money.dart';
import 'package:valufi_app/features/investments/domain/investment_models.dart';

void main() {
  test('InvestmentHolding computes exact manual unrealized gain/loss', () {
    final holding = InvestmentHolding(
      id: 'inv-h-1',
      userId: 'u1',
      name: 'Nifty 50 Index Fund',
      category: InvestmentCategory.mutualFunds,
      quantity: 100,
      costBasis: Money.fromMinor(2500000),
      manualCurrentValue: Money.fromMinor(2875000),
    );
    expect(holding.unrealizedGain.toDecimalString(), '3750.00');
  });
}
