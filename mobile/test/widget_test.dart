import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/app/theme/theme_mode_provider.dart';
import 'package:valufi_app/app/theme/valufi_colors.dart';
import 'package:valufi_app/app/theme/valufi_theme.dart';
import 'package:valufi_app/main.dart';

void main() {
  test('ValuFi theme tokens match Brand Kit constants', () {
    final light = ValuFiTheme.light();
    final dark = ValuFiTheme.dark();

    expect(light.colorScheme.primary, ValuFiColors.brandGreen);
    expect(light.scaffoldBackgroundColor, ValuFiColors.lightBackground);
    expect(dark.colorScheme.primary, ValuFiColors.growthMint);
    expect(dark.scaffoldBackgroundColor, ValuFiColors.darkBackground);
    expect(
      light.extension<ValuFiSemanticColors>()?.brandSurface,
      ValuFiColors.deepEmerald,
    );
    expect(
      dark.extension<ValuFiSemanticColors>()?.brandSurface,
      ValuFiColors.deepEmerald,
    );
  });

  testWidgets(
    'Boot screen transitions to foundation screen and toggles theme',
    (tester) async {
      await tester.pumpWidget(const ProviderScope(child: ValuFiApp()));

      // Initial boot/splash displays tagline.
      expect(find.text('Value Your Money'), findsOneWidget);

      // Advance past boot reveal into foundation shell.
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();

      expect(find.text('Appearance'), findsOneWidget);
      expect(find.text('Privacy Boundary'), findsOneWidget);

      // Verify theme mode provider toggles cleanly via segmented control.
      final container = ProviderScope.containerOf(
        tester.element(find.text('Appearance')),
      );
      expect(container.read(themeModeProvider), ThemeMode.system);

      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();
      expect(container.read(themeModeProvider), ThemeMode.dark);

      await tester.tap(find.text('Light'));
      await tester.pumpAndSettle();
      expect(container.read(themeModeProvider), ThemeMode.light);
    },
  );
}
