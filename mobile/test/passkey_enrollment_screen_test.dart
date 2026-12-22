import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/features/auth/presentation/passkey_enrollment_screen.dart';

void main() {
  testWidgets('PasskeyEnrollmentScreen triggers enrollment callback', (
    tester,
  ) async {
    var tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        home: PasskeyEnrollmentScreen(
          onEnrollPasskey: () async {
            tapped = true;
          },
        ),
      ),
    );

    expect(find.text('Create your passkey'), findsOneWidget);
    await tester.tap(find.text('Create Passkey'));
    await tester.pump();
    expect(tapped, isTrue);
  });
}
