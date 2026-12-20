import 'finance_errors.dart';

/// Testable clock abstraction returning UTC timestamps.
abstract interface class Clock {
  DateTime nowUtc();
}

/// Production clock backed by the device OS clock in UTC.
final class SystemClock implements Clock {
  const SystemClock();

  @override
  DateTime nowUtc() => DateTime.now().toUtc();
}

/// Deterministic clock for unit tests and ledger replay.
final class FixedClock implements Clock {
  FixedClock(DateTime instant) : _instantUtc = _requireUtc(instant);

  final DateTime _instantUtc;

  @override
  DateTime nowUtc() => _instantUtc;

  static DateTime _requireUtc(DateTime instant) {
    if (!instant.isUtc) {
      throw const FinanceDomainException(
        FinanceDomainErrorCode.nonUtcTimestamp,
        'Clock timestamps must be UTC.',
      );
    }
    return instant;
  }
}

/// Calendar date without time-of-day or timezone offset.
///
/// Used as the effective accounting/reporting date so reports stay consistent
/// across timezone changes (docs/01_PRODUCT_REQUIREMENTS.md [P-05]).
final class LocalDate implements Comparable<LocalDate> {
  factory LocalDate(int year, int month, int day) {
    if (year < 1900 || year > 9999) {
      throw FinanceDomainException(
        FinanceDomainErrorCode.invalidDate,
        'Year $year is outside supported range (1900..9999).',
      );
    }
    if (month < 1 || month > 12) {
      throw FinanceDomainException(
        FinanceDomainErrorCode.invalidDate,
        'Month $month is invalid.',
      );
    }
    final maxDay = daysInMonth(year, month);
    if (day < 1 || day > maxDay) {
      throw FinanceDomainException(
        FinanceDomainErrorCode.invalidDate,
        'Day $day is invalid for $year-$month.',
      );
    }
    return LocalDate._(year, month, day);
  }

  const LocalDate._(this.year, this.month, this.day);

  final int year;
  final int month;
  final int day;

  /// Creates a [LocalDate] from the calendar components of a UTC timestamp.
  factory LocalDate.fromUtc(DateTime utcInstant) {
    if (!utcInstant.isUtc) {
      throw const FinanceDomainException(
        FinanceDomainErrorCode.nonUtcTimestamp,
        'Timestamp must be UTC when converting to LocalDate.',
      );
    }
    return LocalDate(utcInstant.year, utcInstant.month, utcInstant.day);
  }

  static bool isLeapYear(int year) =>
      (year % 4 == 0 && year % 100 != 0) || (year % 400 == 0);

  static int daysInMonth(int year, int month) {
    return switch (month) {
      1 || 3 || 5 || 7 || 8 || 10 || 12 => 31,
      4 || 6 || 9 || 11 => 30,
      2 => isLeapYear(year) ? 29 : 28,
      _ => throw FinanceDomainException(
        FinanceDomainErrorCode.invalidDate,
        'Month $month is invalid.',
      ),
    };
  }

  /// ISO weekday: Monday = 1 .. Sunday = 7.
  int get weekday => DateTime.utc(year, month, day).weekday;

  LocalDate addDays(int days) {
    final shifted = DateTime.utc(year, month, day + days);
    return LocalDate(shifted.year, shifted.month, shifted.day);
  }

  String toIsoString() =>
      '${year.toString().padLeft(4, '0')}-'
      '${month.toString().padLeft(2, '0')}-'
      '${day.toString().padLeft(2, '0')}';

  @override
  int compareTo(LocalDate other) {
    final byYear = year.compareTo(other.year);
    if (byYear != 0) return byYear;
    final byMonth = month.compareTo(other.month);
    if (byMonth != 0) return byMonth;
    return day.compareTo(other.day);
  }

  bool operator <(LocalDate other) => compareTo(other) < 0;
  bool operator <=(LocalDate other) => compareTo(other) <= 0;
  bool operator >(LocalDate other) => compareTo(other) > 0;
  bool operator >=(LocalDate other) => compareTo(other) >= 0;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LocalDate &&
          year == other.year &&
          month == other.month &&
          day == other.day;

  @override
  int get hashCode => Object.hash(year, month, day);

  @override
  String toString() => toIsoString();
}

/// Half-open reporting interval: `[startInclusive, endExclusive)`.
final class DateRange {
  DateRange({required this.startInclusive, required this.endExclusive}) {
    if (endExclusive <= startInclusive) {
      throw const FinanceDomainException(
        FinanceDomainErrorCode.invalidDateRange,
        'DateRange endExclusive must be strictly after startInclusive.',
      );
    }
  }

  final LocalDate startInclusive;
  final LocalDate endExclusive;

  bool contains(LocalDate date) =>
      date >= startInclusive && date < endExclusive;

  static DateRange daily(LocalDate date) =>
      DateRange(startInclusive: date, endExclusive: date.addDays(1));

  /// Weekly range starting on [weekStartWeekday] (default Monday = 1 per R-07).
  static DateRange weekly(LocalDate date, {int weekStartWeekday = 1}) {
    if (weekStartWeekday < 1 || weekStartWeekday > 7) {
      throw const FinanceDomainException(
        FinanceDomainErrorCode.invalidDateRange,
        'weekStartWeekday must be between 1 (Monday) and 7 (Sunday).',
      );
    }
    final delta = (date.weekday - weekStartWeekday + 7) % 7;
    final start = date.addDays(-delta);
    return DateRange(startInclusive: start, endExclusive: start.addDays(7));
  }

  static DateRange monthly(int year, int month) {
    final start = LocalDate(year, month, 1);
    final end = month == 12
        ? LocalDate(year + 1, 1, 1)
        : LocalDate(year, month + 1, 1);
    return DateRange(startInclusive: start, endExclusive: end);
  }

  static DateRange calendarYear(int year) => DateRange(
    startInclusive: LocalDate(year, 1, 1),
    endExclusive: LocalDate(year + 1, 1, 1),
  );

  /// Financial year starting in [startMonth] (default April = 4 per R-07: Apr–Mar).
  static DateRange fiscalYear(LocalDate date, {int startMonth = 4}) {
    if (startMonth < 1 || startMonth > 12) {
      throw const FinanceDomainException(
        FinanceDomainErrorCode.invalidDateRange,
        'startMonth must be between 1 and 12.',
      );
    }
    final fyStartYear = date.month >= startMonth ? date.year : date.year - 1;
    return DateRange(
      startInclusive: LocalDate(fyStartYear, startMonth, 1),
      endExclusive: LocalDate(fyStartYear + 1, startMonth, 1),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DateRange &&
          startInclusive == other.startInclusive &&
          endExclusive == other.endExclusive;

  @override
  int get hashCode => Object.hash(startInclusive, endExclusive);

  @override
  String toString() => '[$startInclusive, $endExclusive)';
}
