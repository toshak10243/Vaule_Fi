import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/features/profile/data/profile_api_client.dart';
import 'package:valufi_app/features/profile/domain/profile_models.dart';
import 'package:valufi_app/features/profile/presentation/profile_controller.dart';

class _DelayedProfileApiClient extends ProfileApiClient {
  _DelayedProfileApiClient(this.profileCompleter)
    : super(baseUrl: 'http://localhost', accessTokenProvider: () => 'tok');

  final Completer<UserProfile> profileCompleter;

  @override
  Future<UserProfile> getProfile() => profileCompleter.future;

  @override
  Future<UserPreferences> getPreferences() async => const UserPreferences(
    preferredLanguage: 'en',
    preferredCurrency: 'INR',
    timezone: 'Asia/Kolkata',
  );

  @override
  Future<ReferralInfo> getReferral() async =>
      const ReferralInfo(code: 'VALUFI2026', referralCount: 1);
}

void main() {
  test(
    'clear() rejects stale in-flight profile response after logout',
    () async {
      final completer = Completer<UserProfile>();
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final controller = container.read(profileControllerProvider.notifier);
      controller.attachClient(_DelayedProfileApiClient(completer));

      final loadFuture = controller.load();
      controller.clear();
      completer.complete(
        const UserProfile(
          userId: 'u1',
          email: 'u1@example.com',
          displayName: 'User One',
          emailVerified: true,
        ),
      );
      await loadFuture;

      expect(container.read(profileControllerProvider).profile, isNull);
      expect(container.read(profileControllerProvider).loading, isFalse);
    },
  );
}
