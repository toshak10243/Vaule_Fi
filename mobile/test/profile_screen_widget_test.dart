import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/features/profile/domain/profile_models.dart';
import 'package:valufi_app/features/profile/presentation/profile_screen.dart';

void main() {
  testWidgets(
    'ProfileScreen displays completion, saves display name, and shows referral',
    (tester) async {
      String? savedName;
      UserPreferences? savedPrefs;

      await tester.pumpWidget(
        MaterialApp(
          home: ProfileScreen(
            profile: const UserProfile(
              userId: 'u1',
              email: 'aarav@example.com',
              displayName: 'Aarav',
              emailVerified: true,
            ),
            preferences: const UserPreferences(
              preferredLanguage: 'en',
              preferredCurrency: 'INR',
              timezone: 'Asia/Kolkata',
            ),
            referral: const ReferralInfo(code: 'VALUFI2026', referralCount: 2),
            onSaveDisplayName: (name) async => savedName = name,
            onSavePreferences: (prefs) async => savedPrefs = prefs,
          ),
        ),
      );

      expect(find.text('100% complete'), findsOneWidget);
      expect(find.text('VALUFI2026'), findsOneWidget);
      expect(find.text('Referrals: 2'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Aarav Sharma');
      await tester.tap(find.text('Save Profile'));
      await tester.pumpAndSettle();

      expect(savedName, 'Aarav Sharma');
      expect(find.text('Profile saved.'), findsOneWidget);
      expect(savedPrefs, isNull);
    },
  );
}
