import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/features/auth/presentation/login_screen.dart';

void main() {
  testWidgets('LoginScreen validates inputs and triggers callbacks', (
    tester,
  ) async {
    String? submittedName;
    String? submittedEmail;

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: LoginScreen(
            onStartSignup: (name, email) async {
              submittedName = name;
              submittedEmail = email;
              return 'ch-1';
            },
          ),
        ),
      ),
    );

    expect(find.text('Welcome to ValuFi'), findsOneWidget);
    expect(find.text('Sign in with Passkey'), findsOneWidget);

    await tester.tap(find.text('Continue with Email'));
    await tester.pump();
    expect(find.text('Enter your name'), findsOneWidget);
    expect(find.text('Enter a valid email address'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).at(0), 'Toshak');
    await tester.enterText(
      find.byType(TextFormField).at(1),
      'toshak@example.com',
    );
    await tester.tap(find.text('Continue with Email'));
    await tester.pump();

    expect(submittedName, 'Toshak');
    expect(submittedEmail, 'toshak@example.com');
  });
}
