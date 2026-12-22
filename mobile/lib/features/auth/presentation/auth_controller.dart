import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/auth_state.dart';

final authControllerProvider =
    NotifierProvider<AuthController, AuthState>(AuthController.new);

/// Manages consumer authentication lifecycle state without touching local SQLCipher records.
class AuthController extends Notifier<AuthState> {
  @override
  AuthState build() => const AuthState();

  void beginEmailVerification(String challengeId) {
    state = state.copyWith(
      status: AuthStatus.awaitingEmailOtp,
      challengeId: challengeId,
      isLoading: false,
      clearError: true,
    );
  }

  void markEmailVerifiedAwaitingPasskey() {
    state = state.copyWith(
      status: AuthStatus.awaitingPasskeyEnrollment,
      isLoading: false,
      clearChallenge: true,
      clearError: true,
    );
  }

  void setAuthenticated(AuthSessionSummary session) {
    state = AuthState(
      status: AuthStatus.authenticated,
      session: session,
    );
  }

  void setError(String message) {
    state = state.copyWith(
      isLoading: false,
      errorMessage: message,
    );
  }

  void logout() {
    state = const AuthState(status: AuthStatus.unauthenticated);
  }
}
