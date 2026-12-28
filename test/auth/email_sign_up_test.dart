import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pinput/pinput.dart';
import 'package:rapid_app/features/auth/presentation/screens/create_account_screen.dart';
import 'package:rapid_app/features/auth/presentation/screens/create_password_screen.dart';
import 'package:rapid_app/features/auth/presentation/screens/email_otp_screen.dart';
import 'package:rapid_app/features/auth/presentation/screens/login_screen.dart';

import 'auth_test_helpers.dart';

void main() {
  setUpAll(loadAppFonts);

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder.hitTestable());
    await settle(tester);
  }

  testWidgets('first screen asks for an email, not a phone number', (tester) async {
    await pumpApp(tester, prefs: await buildPrefs());
    expect(find.text('Enter your email'), findsOneWidget);
    expect(find.text('Sign in with Google'), findsOneWidget);
    expect(find.text('Enter your number'), findsNothing);
    expect(find.textContaining('+234'), findsNothing);
  });

  testWidgets('an invalid email is refused', (tester) async {
    await pumpApp(tester, prefs: await buildPrefs());
    await tester.enterText(find.byType(TextField), 'ada');
    await tap(tester, find.text('Continue'));
    expect(find.text('Please enter a valid email address'), findsOneWidget);
    expect(find.byType(CreatePasswordScreen), findsNothing);
  });

  testWidgets('Log in opens the login form with the email filled in', (tester) async {
    await pumpApp(tester, prefs: await buildPrefs());
    await tester.enterText(find.byType(TextField), 'ada@example.com');
    await tap(tester, find.textContaining('Already have an account?'));
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('ada@example.com'), findsOneWidget);
  });

  testWidgets('Continue opens login on a device used before', (tester) async {
    await pumpApp(tester, prefs: await buildPrefs({'hasRegistered': true}));
    await tester.enterText(find.byType(TextField), 'ada@example.com');
    await tap(tester, find.text('Continue'));
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('ada@example.com'), findsOneWidget);
  });

  testWidgets('email sign-up asks for the password once', (tester) async {
    final repository = FakeAuthRepository()
      // Home needs services this test does not provide, so sign-up is held here.
      ..onboardingGate = Completer<void>();
    await pumpApp(tester, prefs: await buildPrefs(), repository: repository);

    await tester.enterText(find.byType(TextField), 'ada@example.com');
    await tap(tester, find.text('Continue'));
    expect(find.byType(CreatePasswordScreen), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(0), 'Secret123!');
    await tester.enterText(find.byType(TextField).at(1), 'Secret123!');
    await tap(tester, find.text('Continue'));
    expect(find.byType(EmailOtpScreen), findsOneWidget);
    // About a second has passed since the 60-second countdown began.
    expect(find.textContaining(RegExp(r'Resend code in (5\d|60)s')), findsOneWidget);

    await tester.enterText(find.byType(Pinput), '123456');
    await settle(tester);
    await tap(tester, find.text('Continue'));
    expect(find.byType(CreateAccountScreen), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(0), 'Ada');
    await tester.enterText(find.byType(TextField).at(1), 'Obi');
    await tap(tester, find.text('MM'));
    await tap(tester, find.text('Confirm'));
    await tap(tester, find.byType(Checkbox));
    await tap(tester, find.text('Continue'));

    expect(repository.onboarding, isNotNull);
    expect(repository.onboarding!.onboardingToken, 'onboarding-token');
    expect(repository.onboarding!.firstName, 'Ada');
    expect(repository.onboarding!.toJson().containsKey('password'), isFalse);
    expect(find.byType(CreatePasswordScreen), findsNothing);
    expect(find.text('Creating your account...').hitTestable(), findsOneWidget);
  });
}
