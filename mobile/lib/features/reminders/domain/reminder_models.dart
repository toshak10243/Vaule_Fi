import '../../../core/finance/clock.dart';

enum ReminderStatus { scheduled, completed, snoozed, cancelled }

class ReminderItem {
  const ReminderItem({
    required this.id,
    required this.userId,
    required this.title,
    required this.dueDate,
    required this.dueMinuteOfDay,
    this.linkedPendingPaymentId,
    this.linkedRecurringRuleId,
    this.showSensitiveAmount = false,
    this.status = ReminderStatus.scheduled,
  });

  final String id;
  final String userId;
  final String title;
  final LocalDate dueDate;
  final int dueMinuteOfDay;
  final String? linkedPendingPaymentId;
  final String? linkedRecurringRuleId;

  /// Defaults to false so lock-screen notifications stay generic.
  final bool showSensitiveAmount;
  final ReminderStatus status;

  String notificationBody() => showSensitiveAmount
      ? title
      : 'You have an upcoming financial reminder in ValuFi.';

  bool isOverdue(LocalDate today) =>
      status == ReminderStatus.scheduled &&
      dueDate.toIsoString().compareTo(today.toIsoString()) < 0;

  ReminderItem copyWith({
    ReminderStatus? status,
    LocalDate? dueDate,
    int? dueMinuteOfDay,
  }) => ReminderItem(
    id: id,
    userId: userId,
    title: title,
    dueDate: dueDate ?? this.dueDate,
    dueMinuteOfDay: dueMinuteOfDay ?? this.dueMinuteOfDay,
    linkedPendingPaymentId: linkedPendingPaymentId,
    linkedRecurringRuleId: linkedRecurringRuleId,
    showSensitiveAmount: showSensitiveAmount,
    status: status ?? this.status,
  );
}
