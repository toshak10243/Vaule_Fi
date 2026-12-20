import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_router.dart';
import '../../../app/theme/valufi_colors.dart';
import '../../../core/config/app_info.dart';
import '../../../core/widgets/valufi_logo.dart';

/// Branded boot/splash view (S01 foundation).
/// Respects system reduced-motion settings and avoids artificial loading delays.
class BootScreen extends StatefulWidget {
  const BootScreen({super.key, this.autoNavigate = true});

  /// Controls whether the screen transitions automatically after initial mount.
  final bool autoNavigate;

  @override
  State<BootScreen> createState() => _BootScreenState();
}

class _BootScreenState extends State<BootScreen> {
  @override
  void initState() {
    super.initState();
    if (widget.autoNavigate) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _advanceWhenReady();
      });
    }
  }

  Future<void> _advanceWhenReady() async {
    if (!mounted) return;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (!reduceMotion) {
      await Future<void>.delayed(const Duration(milliseconds: 280));
    }
    if (mounted) {
      context.go(AppRoutes.foundation);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final background = isDark
        ? ValuFiColors.deepEmerald
        : ValuFiColors.lightSurface;
    final subtitleColor = isDark
        ? ValuFiColors.paleMint
        : ValuFiColors.lightTextSecondary;

    return Scaffold(
      backgroundColor: background,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ValuFiLogo(width: 180, forceDarkVariant: isDark),
                const SizedBox(height: 16),
                Text(
                  AppInfo.tagline,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(color: subtitleColor),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
