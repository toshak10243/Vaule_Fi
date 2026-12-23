import '../../../core/finance/money.dart';

/// Canonical credit-card liability accounting snapshot using exact integer
/// minor-unit [Money] arithmetic.
///
/// Invariants:
/// - Credit limits are never assets or available cash.
/// - Credit purchases increase outstanding liability AND recognized expenses once.
/// - Repayments reduce paying asset balance AND outstanding liability, with
///   ZERO increase to recognized expenses (no double counting).
/// - Net assets = assetBalance - outstandingLiability.
class CreditCardLedgerSnapshot {
  const CreditCardLedgerSnapshot({
    required this.bankBalance,
    required this.outstandingLiability,
    required this.recognizedExpenses,
  });

  final Money bankBalance;
  final Money outstandingLiability;
  final Money recognizedExpenses;

  Money get netAssets =>
      Money.fromMinor(bankBalance.minorUnits - outstandingLiability.minorUnits);

  CreditCardLedgerSnapshot recordPurchase(Money amount) {
    if (amount.minorUnits <= 0) {
      throw ArgumentError('Purchase amount must be positive.');
    }
    return CreditCardLedgerSnapshot(
      bankBalance: bankBalance,
      outstandingLiability: Money.fromMinor(
        outstandingLiability.minorUnits + amount.minorUnits,
      ),
      recognizedExpenses: Money.fromMinor(
        recognizedExpenses.minorUnits + amount.minorUnits,
      ),
    );
  }

  CreditCardLedgerSnapshot recordRepayment(Money amount) {
    if (amount.minorUnits <= 0) {
      throw ArgumentError('Repayment amount must be positive.');
    }
    return CreditCardLedgerSnapshot(
      bankBalance: Money.fromMinor(bankBalance.minorUnits - amount.minorUnits),
      outstandingLiability: Money.fromMinor(
        outstandingLiability.minorUnits - amount.minorUnits,
      ),
      recognizedExpenses: recognizedExpenses,
    );
  }
}
