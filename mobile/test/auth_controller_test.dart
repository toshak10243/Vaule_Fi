import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/features/auth/domain/auth_state.dart';
import 'package:valufi_app/features/auth/presentation/auth_controller.dart';

void main() {
  test('AuthController lifecycle transitions and logout clearing', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final notifier = container.read(authControllerProvider.notifier);
    expect(
      container.read(authControllerProvider).status,
      AuthStatus.unauthenticated,
    );
    expect(container.read(authControllerProvider).isAuthenticated, isFalse);

    notifier.beginEmailVerification('ch-123');
    final awaiting = container.read(authControllerProvider);
    expect(awaiting.status, AuthStatus.awaitingEmailOtp);
    expect(awaiting.challengeId, 'ch-123');

    notifier.markEmailVerifiedAwaitingPasskey();
    final enroll = container.read(authControllerProvider);
    expect(enroll.status, AuthStatus.awaitingPasskeyEnrollment);
    expect(enroll.challengeId, isNull);

    notifier.setAuthenticated(
      AuthSessionSummary(
        userId: 'u-1',
        sessionId: 's-1',
        deviceId: 'd-1',
        accessExpiresAt: DateTime.utc(2026, 12, 21, 12, 0),
      ),
    );
    expect(container.read(authControllerProvider).isAuthenticated, isTrue);

    notifier.setError('network offline');
    expect(
      container.read(authControllerProvider).errorMessage,
      'network offline',
    );

    notifier.logout();
    final loggedOut = container.read(authControllerProvider);
    expect(loggedOut.status, AuthStatus.unauthenticated);
    expect(loggedOut.session, isNull);
    expect(loggedOut.errorMessage, isNull);
  });
}
