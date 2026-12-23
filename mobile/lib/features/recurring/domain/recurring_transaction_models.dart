import '../../../core/finance/clock.dart';
import '../../../core/finance/money.dart';
import '../../transactions/domain/finance_models.dart';

enum RecurrenceFrequency { daily, weekly, monthly, yearly }

class RecurringRule {
  const RecurringRule({
    required this.id,
    required this.userId,
    required this.accountId,
    required this.categoryId,
    required this.kind,
    required this.channel,
    required this.amount,
    required this.frequency,
    required this.startDate,
    this.endDate,
    this.remarks = '',
    this.isPaused = false,
    this.isArchived = false,
  });

  final String id;
  final String userId;
  final String accountId;
  final String categoryId;
  final TransactionKind kind;
  final PaymentChannel channel;
  final Money amount;
  final RecurrenceFrequency frequency;
  final LocalDate startDate;
  final LocalDate? endDate;
  final String remarks;
  final bool isPaused;
  final bool isArchived;
}
