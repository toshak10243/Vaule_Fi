import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/features/profile/domain/profile_models.dart';

void main() {
  test('parses Go profiles API contracts and computes completion honestly', () {
    final profile = UserProfile.fromJson({
      'user_id': 'u-1',
      'email': 'aarav@example.com',
      'display_name': 'Aarav',
      'email_verified': true,
    });
    expect(profile.userId, 'u-1');
    expect(profile.displayName, 'Aarav');
    expect(profile.completionPercent, 100);

    final partial = UserProfile.fromJson({
      'user_id': 'u-2',
      'email': 'new@example.com',
      'display_name': '',
      'email_verified': true,
    });
    expect(partial.completionPercent, 50);

    final prefs = UserPreferences.fromJson({
      'preferred_language': 'en',
      'preferred_currency': 'INR',
      'timezone': 'Asia/Kolkata',
    });
    expect(prefs.toJson(), {
      'preferred_language': 'en',
      'preferred_currency': 'INR',
      'timezone': 'Asia/Kolkata',
    });

    final referral = ReferralInfo.fromJson({
      'code': 'VALUFI2026',
      'referral_count': 3,
    });
    expect(referral.code, 'VALUFI2026');
    expect(referral.referralCount, 3);
  });
}
