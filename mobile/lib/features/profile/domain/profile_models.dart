/// Typed models matching the Go `server/internal/profiles` API v1 contracts.
class UserProfile {
  const UserProfile({
    required this.userId,
    required this.email,
    required this.displayName,
    this.emailVerified = false,
  });

  final String userId;
  final String email;
  final String displayName;
  final bool emailVerified;

  /// Dynamic profile completion based strictly on documented eligible fields.
  int get completionPercent {
    var filled = 0;
    const total = 2;
    if (displayName.trim().isNotEmpty) filled++;
    if (emailVerified) filled++;
    return ((filled * 100) / total).round();
  }

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
    userId: json['user_id']?.toString() ?? '',
    email: json['email']?.toString() ?? '',
    displayName: json['display_name']?.toString() ?? '',
    emailVerified: json['email_verified'] == true,
  );
}

class UserPreferences {
  const UserPreferences({
    required this.preferredLanguage,
    required this.preferredCurrency,
    required this.timezone,
  });

  final String preferredLanguage;
  final String preferredCurrency;
  final String timezone;

  factory UserPreferences.fromJson(Map<String, dynamic> json) =>
      UserPreferences(
        preferredLanguage: json['preferred_language']?.toString() ?? 'en',
        preferredCurrency: json['preferred_currency']?.toString() ?? 'INR',
        timezone: json['timezone']?.toString() ?? 'Asia/Kolkata',
      );

  Map<String, dynamic> toJson() => {
    'preferred_language': preferredLanguage,
    'preferred_currency': preferredCurrency,
    'timezone': timezone,
  };
}

class ReferralInfo {
  const ReferralInfo({required this.code, required this.referralCount});

  final String code;
  final int referralCount;

  factory ReferralInfo.fromJson(Map<String, dynamic> json) => ReferralInfo(
    code: json['code']?.toString() ?? '',
    referralCount: (json['referral_count'] as num?)?.toInt() ?? 0,
  );
}
