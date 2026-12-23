import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/app/router/app_router.dart';
import 'package:valufi_app/features/auth/domain/auth_state.dart';
import 'package:valufi_app/features/security/presentation/app_lock_controller.dart';

void main() {
  test('authenticated locked user cannot bypass /lock to protected routes', () {
    for (final route in [
      AppRoutes.foundation,
      AppRoutes.transactions,
      AppRoutes.targets,
      AppRoutes.analytics,
      AppRoutes.vault,
      AppRoutes.profile,
    ]) {
      expect(
        computeAuthRedirect(
          status: AuthStatus.authenticated,
          location: route,
          lockStatus: AppLockStatus.locked,
        ),
        AppRoutes.lock,
        reason: 'Route $route must redirect to /lock when locked',
      );
      expect(
        computeAuthRedirect(
          status: AuthStatus.authenticated,
          location: route,
          lockStatus: AppLockStatus.unlocked,
        ),
        isNull,
        reason: 'Route $route must be allowed when unlocked',
      );
    }

    // Already on /lock stays on /lock (no redirect loop)
    expect(
      computeAuthRedirect(
        status: AuthStatus.authenticated,
        location: AppRoutes.lock,
        lockStatus: AppLockStatus.locked,
      ),
      isNull,
    );
  });
}
