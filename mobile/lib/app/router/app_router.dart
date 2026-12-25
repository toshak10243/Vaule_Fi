import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/domain/auth_state.dart';
import '../../features/auth/presentation/auth_controller.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/otp_verification_screen.dart';
import '../../features/auth/presentation/passkey_enrollment_screen.dart';
import '../../features/boot/presentation/boot_screen.dart';
import '../../features/analytics/presentation/analytics_screen.dart';
import '../../features/budgets/presentation/budgets_goals_screen.dart';
import '../../features/clients_projects/presentation/clients_projects_screen.dart';
import '../../features/pending_payments/presentation/pending_payments_screen.dart';
import '../../features/recurring/presentation/recurring_transactions_screen.dart';
import '../../features/investments/presentation/investments_screen.dart';
import '../../features/shell/presentation/foundation_home_screen.dart';
import '../../features/targets/presentation/monthly_targets_screen.dart';
import '../../features/profile/presentation/connected_profile_screen.dart';
import '../../features/security/presentation/app_lock_controller.dart';
import '../../features/security/presentation/app_lock_screen.dart';
import '../../features/transactions/presentation/accounts_transactions_screen.dart';
import '../../features/vault/presentation/bank_cards_vault_screen.dart';

/// Named route paths for ValuFi.
abstract final class AppRoutes {
  static const String boot = '/boot';
  static const String foundation = '/foundation';
  static const String login = '/login';
  static const String otp = '/otp';
  static const String passkeyEnroll = '/passkey-enroll';
  static const String transactions = '/transactions';
  static const String targets = '/targets';
  static const String analytics = '/analytics';
  static const String vault = '/vault';
  static const String profile = '/profile';
  static const String lock = '/lock';
  static const String budgets = '/budgets';
  static const String clients = '/clients';
  static const String pendingPayments = '/pending-payments';
  static const String recurring = '/recurring';
  static const String investments = '/investments';
}

/// Pure route-guard predicate used by GoRouter and unit tests.
String? computeAuthRedirect({
  required AuthStatus status,
  required String location,
  AppLockStatus lockStatus = AppLockStatus.unlocked,
}) {
  if (location == AppRoutes.boot) return null;

  final isAuthRoute =
      location == AppRoutes.login ||
      location == AppRoutes.otp ||
      location == AppRoutes.passkeyEnroll;

  if (status == AuthStatus.authenticated) {
    if (lockStatus == AppLockStatus.locked ||
        lockStatus == AppLockStatus.unconfigured) {
      return location == AppRoutes.lock ? null : AppRoutes.lock;
    }
    if (location == AppRoutes.lock) {
      return AppRoutes.foundation;
    }
    return isAuthRoute ? AppRoutes.foundation : null;
  }

  if (status == AuthStatus.awaitingEmailOtp && location == AppRoutes.otp) {
    return null;
  }

  if (status == AuthStatus.awaitingPasskeyEnrollment &&
      location == AppRoutes.passkeyEnroll) {
    return null;
  }

  return isAuthRoute ? null : AppRoutes.login;
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final authState = ref.watch(authControllerProvider);
  final lockState = ref.watch(appLockControllerProvider);
  return GoRouter(
    initialLocation: AppRoutes.boot,
    redirect: (context, state) => computeAuthRedirect(
      status: authState.status,
      location: state.matchedLocation,
      lockStatus: lockState.status,
    ),
    routes: [
      GoRoute(
        path: AppRoutes.boot,
        name: 'boot',
        builder: (context, state) => const BootScreen(),
      ),
      GoRoute(
        path: AppRoutes.login,
        name: 'login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: AppRoutes.otp,
        name: 'otp',
        builder: (context, state) => OtpVerificationScreen(
          email: state.uri.queryParameters['email'] ?? '',
          onVerify: (code) async {
            final challengeId = authState.challengeId;
            if (challengeId == null || challengeId.isEmpty) return;
            await ref
                .read(authControllerProvider.notifier)
                .submitOtpVerification(challengeId: challengeId, code: code);
          },
        ),
      ),
      GoRoute(
        path: AppRoutes.passkeyEnroll,
        name: 'passkeyEnroll',
        builder: (context, state) => PasskeyEnrollmentScreen(
          onEnrollPasskey: () async {
            // Native passkey ceremony requires production RP ID & domain association.
          },
        ),
      ),
      GoRoute(
        path: AppRoutes.foundation,
        name: 'foundation',
        builder: (context, state) => const FoundationHomeScreen(),
      ),
      GoRoute(
        path: AppRoutes.transactions,
        name: 'transactions',
        builder: (context, state) => AccountsTransactionsScreen(
          userId: authState.session?.userId ?? 'anonymous',
        ),
      ),
      GoRoute(
        path: AppRoutes.targets,
        name: 'targets',
        builder: (context, state) {
          final now = DateTime.now().toUtc();
          return MonthlyTargetsScreen(
            userId: authState.session?.userId ?? 'anonymous',
            initialYear: now.year,
            initialMonth: now.month,
          );
        },
      ),
      GoRoute(
        path: AppRoutes.analytics,
        name: 'analytics',
        builder: (context, state) {
          final now = DateTime.now().toUtc();
          return AnalyticsStatementsScreen(
            userId: authState.session?.userId ?? 'anonymous',
            initialYear: now.year,
            initialMonth: now.month,
          );
        },
      ),
      GoRoute(
        path: AppRoutes.vault,
        name: 'vault',
        builder: (context, state) => BankCardsVaultScreen(
          userId: authState.session?.userId ?? 'anonymous',
        ),
      ),
      GoRoute(
        path: AppRoutes.profile,
        name: 'profile',
        builder: (context, state) => ConnectedProfileScreen(
          userId: authState.session?.userId ?? 'anonymous',
        ),
      ),
      GoRoute(
        path: AppRoutes.lock,
        name: 'lock',
        builder: (context, state) =>
            AppLockScreen(userId: authState.session?.userId ?? 'anonymous'),
      ),
      GoRoute(
        path: AppRoutes.budgets,
        name: 'budgets',
        builder: (context, state) => BudgetsGoalsScreen(
          userId: authState.session?.userId ?? 'anonymous',
        ),
      ),
      GoRoute(
        path: AppRoutes.clients,
        name: 'clients',
        builder: (context, state) => ClientsProjectsScreen(
          userId: authState.session?.userId ?? 'anonymous',
        ),
      ),
      GoRoute(
        path: AppRoutes.pendingPayments,
        name: 'pendingPayments',
        builder: (context, state) => PendingPaymentsScreen(
          userId: authState.session?.userId ?? 'anonymous',
        ),
      ),
      GoRoute(
        path: AppRoutes.recurring,
        name: 'recurring',
        builder: (context, state) => RecurringTransactionsScreen(
          userId: authState.session?.userId ?? 'anonymous',
        ),
      ),
      GoRoute(
        path: AppRoutes.investments,
        name: 'investments',
        builder: (context, state) =>
            InvestmentsScreen(userId: authState.session?.userId ?? 'anonymous'),
      ),
    ],
  );
});
