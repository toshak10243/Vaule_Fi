import '../../targets/data/target_repository.dart';
import '../../targets/domain/monthly_target_models.dart';
import 'locked_access_guard.dart';

/// Live method-level security wrapper around any [TargetRepository].
class GuardedTargetRepository implements TargetRepository {
  const GuardedTargetRepository({
    required TargetRepository inner,
    required LockedAccessGuard guard,
  }) : _inner = inner,
       _guard = guard;

  final TargetRepository _inner;
  final LockedAccessGuard _guard;

  @override
  void saveTarget(MonthlyIncomeTarget target) {
    _guard.requireUnlocked();
    _inner.saveTarget(target);
  }

  @override
  MonthlyIncomeTarget? getTarget(String userId, int year, int month) {
    _guard.requireUnlocked();
    return _inner.getTarget(userId, year, month);
  }

  @override
  List<MonthlyIncomeTarget> listTargets(String userId) {
    _guard.requireUnlocked();
    return _inner.listTargets(userId);
  }
}
