/// Local application lock and fresh reauthentication models.
/// Never stores plaintext PINs, biometric templates, or database keys.
class AppLockPolicy {
  const AppLockPolicy({
    this.maxFailedAttempts = 5,
    this.lockoutDuration = const Duration(minutes: 5),
    this.inactivityTimeout = const Duration(minutes: 2),
    this.freshReauthTtl = const Duration(minutes: 5),
  });

  final int maxFailedAttempts;
  final Duration lockoutDuration;
  final Duration inactivityTimeout;
  final Duration freshReauthTtl;
}

class FreshReauthGrant {
  const FreshReauthGrant({required this.userId, required this.expiresAtUtc});

  final String userId;
  final DateTime expiresAtUtc;

  bool isValidFor(String expectedUserId, DateTime nowUtc) =>
      userId == expectedUserId && nowUtc.toUtc().isBefore(expiresAtUtc);
}
