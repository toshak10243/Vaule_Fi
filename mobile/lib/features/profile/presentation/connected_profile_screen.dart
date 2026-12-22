import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/profile_models.dart';
import 'profile_controller.dart';
import 'profile_screen.dart';

/// Live profile route connected directly to [profileControllerProvider].
class ConnectedProfileScreen extends ConsumerStatefulWidget {
  const ConnectedProfileScreen({required this.userId, super.key});

  final String userId;

  @override
  ConsumerState<ConnectedProfileScreen> createState() =>
      _ConnectedProfileScreenState();
}

class _ConnectedProfileScreenState
    extends ConsumerState<ConnectedProfileScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(profileControllerProvider.notifier).load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(profileControllerProvider);
    if (state.loading && state.profile == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final profile =
        state.profile ??
        UserProfile(userId: widget.userId, email: '', displayName: '');
    final prefs =
        state.preferences ??
        const UserPreferences(
          preferredLanguage: 'en',
          preferredCurrency: 'INR',
          timezone: 'Asia/Kolkata',
        );
    final referral =
        state.referral ?? const ReferralInfo(code: '', referralCount: 0);

    return ProfileScreen(
      profile: profile,
      preferences: prefs,
      referral: referral,
      onSaveDisplayName: (name) =>
          ref.read(profileControllerProvider.notifier).saveDisplayName(name),
      onSavePreferences: (p) =>
          ref.read(profileControllerProvider.notifier).savePreferences(p),
    );
  }
}
