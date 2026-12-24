import '../../../core/finance/clock.dart';
import '../../security/data/locked_access_guard.dart';
import '../domain/reminder_models.dart';

class InMemoryReminderRepository {
  InMemoryReminderRepository({LockedAccessGuard? guard}) : _guard = guard;

  final LockedAccessGuard? _guard;
  final Map<String, ReminderItem> _items = {};

  void save(ReminderItem item) {
    _guard?.requireUnlocked();
    if (item.title.trim().isEmpty) {
      throw ArgumentError('Reminder title cannot be empty.');
    }
    _items[item.id] = item;
  }

  List<ReminderItem> list(String userId) {
    _guard?.requireUnlocked();
    return _items.values
        .where((r) => r.userId == userId)
        .toList(growable: false);
  }

  ReminderItem complete(String userId, String id) {
    _guard?.requireUnlocked();
    final existing = _items[id];
    if (existing == null || existing.userId != userId) {
      throw StateError('Reminder not found for user.');
    }
    final updated = existing.copyWith(status: ReminderStatus.completed);
    _items[id] = updated;
    return updated;
  }

  ReminderItem snooze(String userId, String id, LocalDate newDate) {
    _guard?.requireUnlocked();
    final existing = _items[id];
    if (existing == null || existing.userId != userId) {
      throw StateError('Reminder not found for user.');
    }
    final updated = existing.copyWith(
      status: ReminderStatus.snoozed,
      dueDate: newDate,
    );
    _items[id] = updated;
    return updated;
  }

  void delete(String userId, String id) {
    _guard?.requireUnlocked();
    final existing = _items[id];
    if (existing != null && existing.userId == userId) {
      _items.remove(id);
    }
  }
}
