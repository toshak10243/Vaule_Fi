/// Immutable consumer authentication state for ValuFi Mobile.
/// Never stores private financial records, PAN/CVV, PINs, or DB encryption keys.
enum AuthStatus {
  unauthenticated,
  awaitingEmailOtp,
  awaitingPasskeyEnrollment,
  authenticated,
}

class AuthSessionSummary {
  const AuthSessionSummary({
    required this.userId,
    required this.sessionId,
    required this.deviceId,
    required this.accessExpiresAt,
  });

  final String userId;
  final String sessionId;
  final String deviceId;
  final DateTime accessExpiresAt;
}

class AuthState {
  const AuthState({
    this.status = AuthStatus.unauthenticated,
    this.isLoading = false,
    this.challengeId,
    this.errorMessage,
    this.session,
  });

  final AuthStatus status;
  final bool isLoading;
  final String? challengeId;
  final String? errorMessage;
  final AuthSessionSummary? session;

  bool get isAuthenticated =>
      status == AuthStatus.authenticated && session != null;

  AuthState copyWith({
    AuthStatus? status,
    bool? isLoading,
    String? challengeId,
    String? errorMessage,
    AuthSessionSummary? session,
    bool clearError = false,
    bool clearChallenge = false,
    bool clearSession = false,
  }) {
    return AuthState(
      status: status ?? this.status,
      isLoading: isLoading ?? this.isLoading,
      challengeId: clearChallenge ? null : (challengeId ?? this.challengeId),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      session: clearSession ? null : (session ?? this.session),
    );
  }
}

/// Backend API v1 consumer authentication routes (no hardcoded production domain).
abstract final class ConsumerAuthRoutes {
  static const signupStart = '/api/v1/auth/signup/start';
  static const emailResend = '/api/v1/auth/email/resend';
  static const emailVerify = '/api/v1/auth/email/verify';
  static const passkeyRegisterBegin = '/api/v1/auth/passkeys/register/begin';
  static const passkeyRegisterFinish = '/api/v1/auth/passkeys/register/finish';
  static const passkeyLoginBegin = '/api/v1/auth/passkeys/login/begin';
  static const passkeyLoginFinish = '/api/v1/auth/passkeys/login/finish';
  static const sessionRefresh = '/api/v1/auth/session/refresh';
  static const logout = '/api/v1/auth/logout';
  static const mePasskeys = '/api/v1/me/passkeys';
  static const meProfile = '/api/v1/me/profile';
  static const mePreferences = '/api/v1/me/preferences';
  static const meReferral = '/api/v1/me/referral';
}
