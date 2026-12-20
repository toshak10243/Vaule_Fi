import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/boot/presentation/boot_screen.dart';
import '../../features/shell/presentation/foundation_home_screen.dart';

/// Named route paths for the P0 foundation shell.
abstract final class AppRoutes {
  static const String boot = '/boot';
  static const String foundation = '/foundation';
}

final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: AppRoutes.boot,
    routes: [
      GoRoute(
        path: AppRoutes.boot,
        name: 'boot',
        builder: (context, state) => const BootScreen(),
      ),
      GoRoute(
        path: AppRoutes.foundation,
        name: 'foundation',
        builder: (context, state) => const FoundationHomeScreen(),
      ),
    ],
  );
});
