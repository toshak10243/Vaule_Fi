import 'currency.dart';
import 'finance_errors.dart';

/// Explicit integer rounding policy for exact rational scaling operations.
enum RoundingMode { halfUp, halfEven, towardZero }

/// Immutable monetary value backed by exact signed 64-bit integer minor units.
///
/// For INR, `125.50` is stored as `12550` paise.
/// Binary floating-point (`double`) is NEVER used for money arithmetic.
final class Money implements Comparable<Money> {
  const Money._(this.minorUnits, this.currency);

  /// Signed 64-bit integer bounds matching SQLite INTEGER and Go int64.
  static final BigInt minMinorUnits = BigInt.parse('-9223372036854775808');
  static final BigInt maxMinorUnits = BigInt.parse('9223372036854775807');

  static final RegExp _decimalPattern = RegExp(r'^([+-])?(\d+)(?:\.(\d+))?$');

  final int minorUnits;
  final Currency currency;

  /// Creates a [Money] value from exact integer minor units (e.g., paise).
  factory Money.fromMinor(int minorUnits, {Currency currency = Currency.inr}) {
    return Money._(minorUnits, currency);
  }

  /// Creates a zero-value [Money] instance for [currency].
  factory Money.zero({Currency currency = Currency.inr}) {
    return Money._(0, currency);
  }

  /// Strictly parses a decimal string (e.g., `"125.50"`, `"-10"`, `"0.05"`).
  ///
  /// Rejects scientific notation, commas, currency symbols, excess decimal
  /// precision beyond [currency.minorDigits], and 64-bit overflow.
  factory Money.parse(String input, {Currency currency = Currency.inr}) {
    final trimmed = input.trim();
    final match = _decimalPattern.firstMatch(trimmed);
    if (match == null) {
      throw FinanceDomainException(
        FinanceDomainErrorCode.invalidAmount,
        'Invalid decimal monetary input.',
      );
    }

    final sign = match.group(1) == '-' ? BigInt.from(-1) : BigInt.one;
    final wholePart = BigInt.parse(match.group(2)!);
    final rawFrac = match.group(3) ?? '';

    if (rawFrac.length > currency.minorDigits) {
      throw FinanceDomainException(
        FinanceDomainErrorCode.precisionExceeded,
        'Input exceeds allowed precision (${currency.minorDigits} decimal digits) for ${currency.code}.',
      );
    }

    final paddedFrac = rawFrac.padRight(currency.minorDigits, '0');
    final fracPart = paddedFrac.isEmpty
        ? BigInt.zero
        : BigInt.parse(paddedFrac);
    final scale = BigInt.from(10).pow(currency.minorDigits);

    final total = sign * (wholePart * scale + fracPart);
    return Money._checkedFromBigInt(total, currency);
  }

  /// Deserializes from a JSON map `{ "minor_units": int, "currency": "INR" }`.
  factory Money.fromJson(Map<String, Object?> json) {
    final rawMinor = json['minor_units'];
    final rawCurrency = json['currency'];
    if (rawMinor is! int || rawCurrency is! String) {
      throw const FinanceDomainException(
        FinanceDomainErrorCode.invalidAmount,
        'Invalid serialized Money payload.',
      );
    }
    return Money.fromMinor(rawMinor, currency: Currency.fromCode(rawCurrency));
  }

  Map<String, Object> toJson() => {
    'minor_units': minorUnits,
    'currency': currency.code,
  };

  bool get isZero => minorUnits == 0;
  bool get isNegative => minorUnits < 0;
  bool get isPositive => minorUnits > 0;

  Money operator +(Money other) {
    _requireSameCurrency(other);
    return Money._checkedFromBigInt(
      BigInt.from(minorUnits) + BigInt.from(other.minorUnits),
      currency,
    );
  }

  Money operator -(Money other) {
    _requireSameCurrency(other);
    return Money._checkedFromBigInt(
      BigInt.from(minorUnits) - BigInt.from(other.minorUnits),
      currency,
    );
  }

  Money negate() {
    return Money._checkedFromBigInt(-BigInt.from(minorUnits), currency);
  }

  Money abs() {
    return minorUnits < 0 ? negate() : this;
  }

  /// Multiplies by an exact integer rational `numerator / denominator` using
  /// an explicit [RoundingMode]. Zero floating-point arithmetic is used.
  Money multiplyByRatio({
    required int numerator,
    required int denominator,
    required RoundingMode rounding,
  }) {
    if (denominator == 0) {
      throw const FinanceDomainException(
        FinanceDomainErrorCode.invalidAmount,
        'Denominator must not be zero.',
      );
    }

    var num = BigInt.from(minorUnits) * BigInt.from(numerator);
    var den = BigInt.from(denominator);
    if (den.isNegative) {
      num = -num;
      den = -den;
    }

    final quotient = num ~/ den; // truncates toward zero
    final remainder = num.remainder(den).abs();
    if (remainder == BigInt.zero || rounding == RoundingMode.towardZero) {
      return Money._checkedFromBigInt(quotient, currency);
    }

    final twiceRem = remainder * BigInt.two;
    final sign = num.isNegative ? -BigInt.one : BigInt.one;
    final shouldRoundAway = switch (rounding) {
      RoundingMode.halfUp => twiceRem >= den,
      RoundingMode.halfEven =>
        twiceRem > den || (twiceRem == den && quotient.isOdd),
      RoundingMode.towardZero => false,
    };

    final adjusted = shouldRoundAway ? quotient + sign : quotient;
    return Money._checkedFromBigInt(adjusted, currency);
  }

  /// Formats as a fixed-decimal string (e.g., `"125.50"` or `"-10.05"`).
  String toDecimalString() {
    final isNeg = minorUnits < 0;
    final absVal = BigInt.from(minorUnits).abs();
    final scale = BigInt.from(10).pow(currency.minorDigits);
    final whole = absVal ~/ scale;
    final frac = (absVal % scale).toString().padLeft(currency.minorDigits, '0');
    final prefix = isNeg ? '-' : '';
    return currency.minorDigits == 0 ? '$prefix$whole' : '$prefix$whole.$frac';
  }

  void _requireSameCurrency(Money other) {
    if (currency != other.currency) {
      throw FinanceDomainException(
        FinanceDomainErrorCode.currencyMismatch,
        'Currency mismatch: cannot combine ${currency.code} and ${other.currency.code}.',
      );
    }
  }

  static Money _checkedFromBigInt(BigInt value, Currency currency) {
    if (value < minMinorUnits || value > maxMinorUnits) {
      throw const FinanceDomainException(
        FinanceDomainErrorCode.overflow,
        'Monetary calculation exceeded signed 64-bit minor-unit bounds.',
      );
    }
    return Money._(value.toInt(), currency);
  }

  @override
  int compareTo(Money other) {
    _requireSameCurrency(other);
    return minorUnits.compareTo(other.minorUnits);
  }

  bool operator <(Money other) => compareTo(other) < 0;
  bool operator <=(Money other) => compareTo(other) <= 0;
  bool operator >(Money other) => compareTo(other) > 0;
  bool operator >=(Money other) => compareTo(other) >= 0;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Money &&
          minorUnits == other.minorUnits &&
          currency == other.currency;

  @override
  int get hashCode => Object.hash(minorUnits, currency);

  @override
  String toString() => '${currency.code} ${toDecimalString()}';
}
