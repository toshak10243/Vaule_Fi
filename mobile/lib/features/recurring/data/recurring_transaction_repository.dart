import '../../../core/finance/clock.dart';
import '../../security/data/locked_access_guard.dart';
import '../../transactions/data/finance_repository.dart';
import '../../transactions/domain/finance_models.dart';
import '../domain/recurring_transaction_models.dart';

class RecurrenceEngine {
  static int daysInMonth(int year, int month) {
    if (month == 2) {
      final isLeap = (year % 4 == 0 && year % 100 != 0) || (year % 400 == 0);
      return isLeap ? 29 : 28;
    }
    if (month == 4 || month == 6 || month == 9 || month == 11) return 30;
    return 31;
  }

  /// Advances [date] by one recurrence step, clamping month-end days
  /// (e.g. Jan 31 -> Feb 28/29 -> Mar 31 via anchorDay).
  static LocalDate nextOccurrence(
    LocalDate date,
    RecurrenceFrequency frequency, {
    int? anchorDay,
  }) {
    final anchor = anchorDay ?? date.day;
    switch (frequency) {
      case RecurrenceFrequency.daily:
        final d = DateTime.utc(
          date.year,
          date.month,
          date.day,
        ).add(const Duration(days: 1));
        return LocalDate(d.year, d.month, d.day);
      case RecurrenceFrequency.weekly:
        final d = DateTime.utc(
          date.year,
          date.month,
          date.day,
        ).add(const Duration(days: 7));
        return LocalDate(d.year, d.month, d.day);
      case RecurrenceFrequency.monthly:
        final nextMonth = date.month == 12 ? 1 : date.month + 1;
        final nextYear = date.month == 12 ? date.year + 1 : date.year;
        final maxDay = daysInMonth(nextYear, nextMonth);
        return LocalDate(
          nextYear,
          nextMonth,
          anchor > maxDay ? maxDay : anchor,
        );
      case RecurrenceFrequency.yearly:
        final nextYear = date.year + 1;
        final maxDay = daysInMonth(nextYear, date.month);
        return LocalDate(
          nextYear,
          date.month,
          anchor > maxDay ? maxDay : anchor,
        );
    }
  }
}

class RecurringTransactionService {
  RecurringTransactionService({
    required FinanceRepository financeRepo,
    LockedAccessGuard? guard,
  }) : _financeRepo = financeRepo,
       _guard = guard;

  final FinanceRepository _financeRepo;
  final LockedAccessGuard? _guard;
  final Map<String, RecurringRule> _rules = {};
  final Set<String> _postedOccurrenceIds = {};

  void saveRule(RecurringRule rule) {
    _guard?.requireUnlocked();
    if (rule.amount.minorUnits <= 0) {
      throw ArgumentError('Recurring amount must be positive.');
    }
    _rules[rule.id] = rule;
  }

  /// Idempotently posts all due occurrences up to [asOfDate].
  /// Returns the number of newly created canonical transactions.
  int reconcileDue({required String userId, required LocalDate asOfDate}) {
    _guard?.requireUnlocked();
    var created = 0;
    for (final rule in _rules.values) {
      if (rule.userId != userId || rule.isPaused || rule.isArchived) continue;
      final anchorDay = rule.startDate.day;
      var cursor = rule.startDate;
      while (cursor.toIsoString().compareTo(asOfDate.toIsoString()) <= 0) {
        if (rule.endDate != null &&
            cursor.toIsoString().compareTo(rule.endDate!.toIsoString()) > 0) {
          break;
        }
        final occId = 'rec-${rule.id}-${cursor.toIsoString()}';
        if (_postedOccurrenceIds.add(occId)) {
          _financeRepo.saveTransaction(
            FinanceTransaction(
              id: occId,
              userId: rule.userId,
              accountId: rule.accountId,
              categoryId: rule.categoryId,
              kind: rule.kind,
              channel: rule.channel,
              amount: rule.amount,
              date: cursor,
              remarks: rule.remarks,
            ),
          );
          created++;
        }
        cursor = RecurrenceEngine.nextOccurrence(
          cursor,
          rule.frequency,
          anchorDay: anchorDay,
        );
      }
    }
    return created;
  }
}
