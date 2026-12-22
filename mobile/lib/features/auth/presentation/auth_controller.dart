import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/finance_session_provider.dart';
import '../../profile/presentation/profile_controller.dart';
import '../data/auth_api_client.dart';
import '../data/auth_token_store.dart';
import '../data/passkey_adapter.dart';
import '../data/session_manager.dart';
import '../domain/auth_state.dart';

final authApiClientProvider = Provider<AuthApiClient>((ref) {
  final client = AuthApiClient();
  ref.onDispose(client.close);
  return client;
});

final authTokenStoreProvider = Provider<AuthTokenStore>(
  (ref) => SecureAuthTokenStore(),
);

final passkeyAdapterProvider = Provider<PasskeyAdapter>(
  (ref) => PlatformPasskeyAdapter(),
);

final sessionManagerProvider = Provider<SessionManager>((ref) {
  final api = ref.read(authApiClientProvider);
  final tokens = ref.read(authTokenStoreProvider);
  return SessionManager(
    onRefresh: () async {
      final refreshToken = await tokens.readRefreshToken();
      if (refreshToken == null || refreshToken.isEmpty) {
        return null;
      }
      try {
        final pair = await api.refreshSession(refreshToken: refreshToken);
        await tokens.writeRefreshToken(pair.refreshToken);
        return pair.accessToken;
      } catch (_) {
        await tokens.clearRefreshToken();
        return null;
      }
    },
  );
});

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);

/// Manages consumer authentication lifecycle state connected to AuthApiClient
/// and AuthTokenStore without touching encrypted local SQLCipher financial records.
class AuthController extends Notifier<AuthState> {
  @override
  AuthState build() => const AuthState();

  AuthApiClient get _api => ref.read(authApiClientProvider);
  AuthTokenStore get _tokens => ref.read(authTokenStoreProvider);
  PasskeyAdapter get _passkeys => ref.read(passkeyAdapterProvider);
  SessionManager get _sessions => ref.read(sessionManagerProvider);

  /// Runs begin -> native Credential Manager/AuthenticationServices -> finish
  /// for initial passkey enrollment. Never substitutes fake credentials.
  Future<bool> enrollPasskey({required String enrollmentToken}) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final begin = await _api.beginPasskeyRegistration(
        enrollmentToken: enrollmentToken,
      );
      final ceremonyId = begin['ceremony_id'] as String? ?? '';
      final options = (begin['options'] as Map?)?.cast<String, dynamic>() ?? {};
      final credential = await _passkeys.registerPasskey(
        creationOptions: options,
      );
      await _api.finishPasskeyRegistration(
        ceremonyId: ceremonyId,
        credentialResponse: credential,
      );
      state = state.copyWith(isLoading: false, clearError: true);
      return true;
    } on AuthApiException catch (e) {
      setError(e.message);
      return false;
    } on PasskeyAdapterException catch (e) {
      setError(e.message);
      return false;
    }
  }

  /// Runs begin -> native passkey assertion -> finish, persists the rotated
  /// refresh token securely, stores the in-memory access token, and transitions
  /// to authenticated state.
  Future<bool> loginWithPasskey() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final begin = await _api.beginPasskeyLogin();
      final ceremonyId = begin['ceremony_id'] as String? ?? '';
      final options = (begin['options'] as Map?)?.cast<String, dynamic>() ?? {};
      final assertion = await _passkeys.authenticateWithPasskey(
        requestOptions: options,
      );
      final pair = await _api.finishPasskeyLogin(
        ceremonyId: ceremonyId,
        assertionResponse: assertion,
      );
      await _tokens.writeRefreshToken(pair.refreshToken);
      _sessions.setAccessToken(pair.accessToken);
      state = state.copyWith(
        status: AuthStatus.authenticated,
        isLoading: false,
        clearError: true,
      );
      return true;
    } on AuthApiException catch (e) {
      setError(e.message);
      return false;
    } on PasskeyAdapterException catch (e) {
      setError(e.message);
      return false;
    }
  }

  /// Restores a session after app restart using the persisted refresh token.
  Future<bool> restoreSession() async {
    state = state.copyWith(isLoading: true, clearError: true);
    final refreshToken = await _tokens.readRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) {
      logout();
      return false;
    }
    final newAccessToken = await _sessions.refreshAccessToken();
    if (newAccessToken == null || newAccessToken.isEmpty) {
      logout();
      return false;
    }
    state = state.copyWith(
      status: AuthStatus.authenticated,
      isLoading: false,
      clearError: true,
    );
    return true;
  }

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

  Future<bool> submitSignup({
    required String name,
    required String email,
  }) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final res = await _api.startSignup(name: name, email: email);
      beginEmailVerification(res.challengeId);
      return true;
    } on AuthApiException catch (e) {
      setError(e.message);
      return false;
    }
  }

  Future<String?> submitOtpVerification({
    required String challengeId,
    required String code,
  }) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final res = await _api.verifyEmailOtp(
        challengeId: challengeId,
        code: code,
      );
      if (!res.verified) {
        setError('Verification failed. Check your code.');
        return null;
      }
      markEmailVerifiedAwaitingPasskey();
      return res.enrollmentToken;
    } on AuthApiException catch (e) {
      setError(e.message);
      return null;
    }
  }

  Future<bool> resendOtp({required String email}) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final res = await _api.resendEmailOtp(email: email);
      beginEmailVerification(res.challengeId);
      return true;
    } on AuthApiException catch (e) {
      setError(e.message);
      return false;
    }
  }

  void setAuthenticated(AuthSessionSummary session) {
    state = AuthState(status: AuthStatus.authenticated, session: session);
    ref.read(profileControllerProvider.notifier).clear();
    ref.read(financeRevisionProvider.notifier).bump();
  }

  void setError(String message) {
    state = state.copyWith(isLoading: false, errorMessage: message);
  }

  Future<void> logoutAndClearTokens({String? accessToken}) async {
    final token = accessToken ?? _sessions.accessToken;
    if (token != null && token.isNotEmpty) {
      try {
        await _api.logout(accessToken: token);
      } catch (_) {
        // Proceed with local token cleanup even when offline.
      }
    }
    _sessions.clear();
    await _tokens.clearRefreshToken();
    logout();
  }

  void logout() {
    state = const AuthState(status: AuthStatus.unauthenticated);
    ref.read(profileControllerProvider.notifier).clear();
    ref.read(financeRevisionProvider.notifier).bump();
  }
}
