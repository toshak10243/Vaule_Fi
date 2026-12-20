/// Typed domain error codes for ValuFi's pure finance engine.
enum FinanceDomainErrorCode {
  invalidCurrency,
  currencyMismatch,
  invalidAmount,
  precisionExceeded,
  overflow,
  invalidDate,
  invalidDateRange,
  nonUtcTimestamp,
  invalidAccount,
  invalidPosting,
  unbalancedTransaction,
  invalidTransfer,
  invalidReversal,
}

/// Exception thrown when a financial domain invariant is violated.
///
/// The engine never silently rounds, repairs, or drops invalid amounts.
class FinanceDomainException implements Exception {
  const FinanceDomainException(this.code, this.message);

  final FinanceDomainErrorCode code;
  final String message;

  @override
  String toString() => 'FinanceDomainException(${code.name}): $message';
}
