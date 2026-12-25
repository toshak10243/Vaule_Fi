import '../../../core/finance/money.dart';

enum InvestmentCategory {
  stocks,
  mutualFunds,
  fixedDeposit,
  recurringDeposit,
  gold,
  other,
}

class InvestmentHolding {
  const InvestmentHolding({
    required this.id,
    required this.userId,
    required this.name,
    required this.category,
    required this.quantity,
    required this.costBasis,
    required this.manualCurrentValue,
  });

  final String id;
  final String userId;
  final String name;
  final InvestmentCategory category;
  final int quantity;
  final Money costBasis;

  /// Explicitly manually entered valuation (no live market feed).
  final Money manualCurrentValue;

  Money get unrealizedGain =>
      Money.fromMinor(manualCurrentValue.minorUnits - costBasis.minorUnits);
}
