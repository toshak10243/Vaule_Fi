import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/features/auth/presentation/otp_verification_screen.dart';

void main() {
  testWidgets('OtpVerificationScreen validates 6 digits and submits code', (
    tester,
  ) async {
    String? verifiedCode;

    await tester.pumpWidget(
      MaterialApp(
        home: OtpVerificationScreen(
          email: 'toshak@example.com',
          initialCooldownSeconds: 30,
          onVerify: (code) async {
            verifiedCode = code;
          },
        ),
      ),
    );

    expect(find.text('Resend code in 30s'), findsOneWidget);

    await tester.tap(find.text('Verify Code'));
    await tester.pump();
    expect(find.text('Enter the 6-digit code'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField), '482910');
    await tester.tap(find.text('Verify Code'));
    await tester.pump();
    expect(verifiedCode, '482910');
  });
}
