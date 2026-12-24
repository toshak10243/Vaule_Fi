import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/core/finance/clock.dart';
import 'package:valufi_app/features/reminders/data/reminder_repository.dart';
import 'package:valufi_app/features/reminders/domain/reminder_models.dart';
import 'package:valufi_app/features/security/data/locked_access_guard.dart';

void main() {
  test(
    'reminders isolate users, redact notification body by default, and fail closed when locked',
    () {
      var unlocked = true;
      final repo = InMemoryReminderRepository(
        guard: LockedAccessGuard(
          isUnlocked: () => unlocked,
          currentGrant: () => null,
        ),
      );
      final r = ReminderItem(
        id: 'rem-1',
        userId: 'u1',
        title: 'Pay rent INR 12,000',
        dueDate: LocalDate(2026, 12, 1),
        dueMinuteOfDay: 540,
      );
      repo.save(r);

      expect(
        r.notificationBody(),
        'You have an upcoming financial reminder in ValuFi.',
      );
      expect(r.isOverdue(LocalDate(2026, 12, 24)), isTrue);
      expect(repo.list('u1'), hasLength(1));
      expect(repo.list('u2'), isEmpty);

      final done = repo.complete('u1', 'rem-1');
      expect(done.status, ReminderStatus.completed);

      unlocked = false;
      expect(() => repo.list('u1'), throwsA(isA<LockedAccessException>()));
    },
  );
}
