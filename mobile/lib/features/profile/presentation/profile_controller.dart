import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/data/auth_config.dart';
import '../../auth/presentation/auth_controller.dart';
import '../data/profile_api_client.dart';
import '../domain/profile_models.dart';

final profileApiClientProvider = Provider<ProfileApiClient>((ref) {
  final sessions = ref.watch(sessionManagerProvider);
  return ProfileApiClient(
    baseUrl: AuthConfig.apiBaseUrl,
    accessTokenProvider: () => sessions.accessToken,
  );
});

class ProfileState {
  const ProfileState({
    this.profile,
    this.preferences,
    this.referral,
    this.loading = false,
    this.error,
  });

  final UserProfile? profile;
  final UserPreferences? preferences;
  final ReferralInfo? referral;
  final bool loading;
  final String? error;
}

/// Manages authenticated profile, preferences, and referral state.
/// Uses a generation counter to reject stale async responses after logout
/// or account switching.
class ProfileController extends Notifier<ProfileState> {
  ProfileApiClient? _api;
  int _generation = 0;

  void attachClient(ProfileApiClient api) => _api = api;

  @override
  ProfileState build() {
    _api = ref.watch(profileApiClientProvider);
    return const ProfileState();
  }

  Future<void> load() async {
    final api = _api;
    if (api == null) return;
    final gen = ++_generation;
    state = ProfileState(
      profile: state.profile,
      preferences: state.preferences,
      referral: state.referral,
      loading: true,
    );
    try {
      final results = await Future.wait([
        api.getProfile(),
        api.getPreferences(),
        api.getReferral(),
      ]);
      if (gen != _generation) return;
      state = ProfileState(
        profile: results[0] as UserProfile,
        preferences: results[1] as UserPreferences,
        referral: results[2] as ReferralInfo,
      );
    } catch (_) {
      if (gen != _generation) return;
      state = ProfileState(
        profile: state.profile,
        preferences: state.preferences,
        referral: state.referral,
        error: 'Unable to load profile.',
      );
    }
  }

  Future<void> saveDisplayName(String displayName) async {
    final api = _api;
    if (api == null) return;
    final gen = ++_generation;
    final updated = await api.updateDisplayName(displayName);
    if (gen != _generation) return;
    state = ProfileState(
      profile: updated,
      preferences: state.preferences,
      referral: state.referral,
    );
  }

  Future<void> savePreferences(UserPreferences prefs) async {
    final api = _api;
    if (api == null) return;
    final gen = ++_generation;
    final updated = await api.updatePreferences(prefs);
    if (gen != _generation) return;
    state = ProfileState(
      profile: state.profile,
      preferences: updated,
      referral: state.referral,
    );
  }

  /// Clears user-scoped state immediately and invalidates in-flight requests.
  void clear() {
    _generation++;
    state = const ProfileState();
  }
}

final profileControllerProvider =
    NotifierProvider<ProfileController, ProfileState>(ProfileController.new);
