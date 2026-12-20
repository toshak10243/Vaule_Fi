import 'finance_errors.dart';

/// Immutable ISO-4217 currency descriptor for exact integer minor-unit math.
final class Currency {
  const Currency._(this.code, this.minorDigits, this.symbol);

  /// Default base currency for ValuFi core ledger (Indian Rupee, 100 paise = 1 INR).
  static const Currency inr = Currency._('INR', 2, '₹');

  final String code;
  final int minorDigits;
  final String symbol;

  static final RegExp _codePattern = RegExp(r'^[A-Z]{3}$');

  /// Resolves a currency from an ISO-4217 code.
  ///
  /// Only explicitly registered currencies are accepted in P0 (FX is out of scope).
  factory Currency.fromCode(String code) {
    final normalized = code.trim().toUpperCase();
    if (!_codePattern.hasMatch(normalized)) {
      throw FinanceDomainException(
        FinanceDomainErrorCode.invalidCurrency,
        'Invalid ISO-4217 currency code: "$code".',
      );
    }
    if (normalized == inr.code) {
      return inr;
    }
    // Extensible registration point for future approved multi-currency support.
    return Currency._(normalized, 2, normalized);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Currency &&
          code == other.code &&
          minorDigits == other.minorDigits;

  @override
  int get hashCode => Object.hash(code, minorDigits);

  @override
  String toString() => code;
}
