import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/router/app_router.dart';
import 'app/theme/theme_mode_provider.dart';
import 'app/theme/valufi_theme.dart';
import 'core/config/app_info.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: ValuFiApp()));
}

class ValuFiApp extends ConsumerWidget {
  const ValuFiApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp.router(
      title: AppInfo.name,
      debugShowCheckedModeBanner: false,
      theme: ValuFiTheme.light(),
      darkTheme: ValuFiTheme.dark(),
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}
