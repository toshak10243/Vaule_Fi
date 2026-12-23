import '../domain/app_lock_models.dart';

class LockedAccessException implements Exception {
  const LockedAccessException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => 'LockedAccessException($code): $message';
}

/// Centralized fail-closed access guard enforced at sensitive repository and
/// vault service boundaries while the application is locked.
class LockedAccessGuard {
  const LockedAccessGuard({
    required bool Function() isUnlocked,
    required FreshReauthGrant? Function() currentGrant,
  }) : _isUnlocked = isUnlocked,
       _currentGrant = currentGrant;

  final bool Function() _isUnlocked;
  final FreshReauthGrant? Function() _currentGrant;

  void requireUnlocked() {
    if (!_isUnlocked()) {
      throw const LockedAccessException(
        'APP_LOCKED',
        'Unlock ValuFi before accessing encrypted financial data.',
      );
    }
  }

  void requireFreshReauth(String userId, {DateTime? nowUtc}) {
    requireUnlocked();
    final grant = _currentGrant();
    final now = (nowUtc ?? DateTime.now()).toUtc();
    if (grant == null || !grant.isValidFor(userId, now)) {
      throw const LockedAccessException(
        'FRESH_REAUTH_REQUIRED',
        'Fresh reauthentication is required for this sensitive operation.',
      );
    }
  }
}
