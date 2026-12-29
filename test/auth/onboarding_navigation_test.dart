import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pinput/pinput.dart';
import 'package:rapid_app/core/models/api_error.dart';
import 'package:rapid_app/features/auth/data/models/auth_models.dart';
import 'package:rapid_app/features/auth/presentation/auth_navigation.dart';
import 'package:rapid_app/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:rapid_app/features/auth/presentation/bloc/auth_state.dart';
import 'package:rapid_app/features/auth/presentation/screens/auth_screen.dart';
import 'package:rapid_app/features/auth/presentation/screens/create_account_screen.dart';
import 'package:rapid_app/features/auth/presentation/screens/email_otp_screen.dart';
import 'package:rapid_app/features/auth/presentation/screens/login_screen.dart';
import 'package:rapid_app/features/auth/presentation/screens/personal_information_screen.dart';

import 'auth_test_helpers.dart';

void main() {
  setUpAll(loadAppFonts);

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder.hitTestable());
    await settle(tester);
  }

  Future<void> openLogin(WidgetTester tester) async {
    await tester.enterText(find.byType(TextField), 'ada@example.com');
    await tap(tester, find.textContaining('Already have an account?'));
  }

  Future<void> logIn(WidgetTester tester) async {
    await openLogin(tester);
    await tester.enterText(find.byType(TextField).at(1), 'Secret123!');
    await tap(tester, find.text('Sign in'));
  }

  Future<void> signUp(WidgetTester tester) async {
    await tester.enterText(find.byType(TextField), 'ada@example.com');
    await tap(tester, find.text('Continue'));
    await tester.enterText(find.byType(TextField).at(0), 'Secret123!');
    await tester.enterText(find.byType(TextField).at(1), 'Secret123!');
    await tap(tester, find.text('Continue'));
  }

  testWidgets('login continues an unfinished profile, once', (tester) async {
    await pumpApp(
      tester,
      prefs: await buildPrefs(),
      repository: FakeAuthRepository()
        ..loginError = apiError(403, 'ONBOARDING_INCOMPLETE', {
          'nextStep': 'COMPLETE_PROFILE',
          'onboardingToken': 't',
          'firstName': 'Ada',
        }),
    );
    await logIn(tester);
    expect(find.byType(CreateAccountScreen, skipOffstage: false), findsOneWidget);
    expect(find.text('Ada'), findsOneWidget);
  });

  testWidgets('login opens the code screen for an unverified email', (tester) async {
    await pumpApp(
      tester,
      prefs: await buildPrefs(),
      repository: FakeAuthRepository()
        ..loginError = apiError(403, 'ONBOARDING_INCOMPLETE', {
          'nextStep': 'VERIFY_OTP',
          'challengeId': 'c',
        }),
    );
    await logIn(tester);
    expect(find.byType(EmailOtpScreen), findsOneWidget);
    expect(find.textContaining('ada@example.com'), findsWidgets);
  });

  testWidgets('a Google-only email returns to the Google button', (tester) async {
    await pumpApp(
      tester,
      prefs: await buildPrefs(),
      repository: FakeAuthRepository()
        ..loginError = apiError(409, 'EMAIL_USES_GOOGLE'),
    );
    await logIn(tester);
    expect(find.byType(LoginScreen), findsNothing);
    expect(find.byType(AuthScreen), findsOneWidget);
    expect(find.text('This email uses Google sign-in'), findsOneWidget);
  });

  testWidgets('signing up with a finished account opens login', (tester) async {
    await pumpApp(
      tester,
      prefs: await buildPrefs(),
      repository: FakeAuthRepository()
        ..createError = apiError(409, 'EMAIL_EXISTS'),
    );
    await signUp(tester);
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('ada@example.com'), findsOneWidget);
  });

  testWidgets('a code for an unknown email opens sign-up', (tester) async {
    await pumpApp(
      tester,
      prefs: await buildPrefs(),
      repository: FakeAuthRepository()
        ..otpError = apiError(404, 'ACCOUNT_NOT_FOUND'),
    );
    await openLogin(tester);
    await tap(tester, find.textContaining('Email me a code'));
    expect(find.text('Get going with email'), findsOneWidget);
    expect(find.text('ada@example.com'), findsOneWidget);
  });

  testWidgets('code login has no challenge; each resend sends the latest', (tester) async {
    final repository = FakeAuthRepository();
    await pumpApp(tester, prefs: await buildPrefs(), repository: repository);
    await openLogin(tester);
    await tap(tester, find.textContaining('Email me a code'));
    expect(find.byType(EmailOtpScreen), findsOneWidget);

    for (var i = 0; i < 2; i++) {
      for (var s = 0; s < 62; s++) {
        await tester.pump(const Duration(seconds: 1));
      }
      await tap(tester, find.text('Resend code'));
    }
    expect(repository.otpRequests.map((r) => r.challengeId), [
      null,
      'challenge-2',
      'challenge-3',
    ]);
    expect(find.byType(EmailOtpScreen, skipOffstage: false), findsOneWidget);
    expect(find.byType(Pinput), findsOneWidget);
  });

  testWidgets('reopening the app continues at the terms step', (tester) async {
    await pumpApp(
      tester,
      prefs: await buildPrefs({'onboarding_token': 't'}),
      repository: FakeAuthRepository()
        ..status = const OnboardingProgress(
          nextStep: OnboardingStep.acceptTerms,
          firstName: 'Ada',
        ),
    );
    expect(find.byType(PersonalInformationScreen), findsOneWidget);
    expect(find.text('Ada'), findsOneWidget);
    expect(find.text('Oke'), findsNothing);
  });

  for (final (status, code, message) in [
    (400, 'DOB_REQUIRED', 'Enter your date of birth'),
    (400, 'DOB_INVALID', 'Enter a valid date of birth'),
    (403, 'UNDER_AGE', 'You must be 18 or over to use RAPID'),
  ]) {
    testWidgets('Google sign-up can be sent again after $code', (tester) async {
      final repository = FakeAuthRepository()
        ..status = const OnboardingProgress(
          nextStep: OnboardingStep.acceptTerms,
        )
        ..termsError = apiError(status, code);
      await pumpApp(
        tester,
        prefs: await buildPrefs({'onboarding_token': 't'}),
        repository: repository,
      );
      await tap(tester, find.text('Complete'));
      expect(repository.acceptedDobs, isEmpty);

      final now = DateTime.now();
      final dob = formatDob(DateTime(now.year - 18, now.month, now.day));
      await tap(tester, find.text('MM'));
      await tap(tester, find.text('Confirm'));
      await tap(tester, find.text('Complete'));
      expect(find.text(message), findsOneWidget);
      expect(find.byType(PersonalInformationScreen), findsOneWidget);

      // The message covers the button until it goes away
      await tester.pump(const Duration(seconds: 3));
      await settle(tester);
      await tap(tester, find.text('Complete'));
      expect(repository.acceptedDobs, [dob, dob]);
      expect(repository.acceptedToken, 't');
    });
  }

  testWidgets('the terms screen fits above the keyboard', (tester) async {
    await pumpApp(
      tester,
      prefs: await buildPrefs({'onboarding_token': 't'}),
      repository: FakeAuthRepository()
        ..status = const OnboardingProgress(
          nextStep: OnboardingStep.acceptTerms,
        ),
    );
    tester.view.viewInsets = const FakeViewPadding(bottom: 400);
    await settle(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('Complete').hitTestable(), findsOneWidget);
  });

  testWidgets('a cancelled sign-up returns to create account', (tester) async {
    await pumpApp(
      tester,
      prefs: await buildPrefs(),
      repository: FakeAuthRepository()
        ..verifyError = apiError(404, 'ACCOUNT_NOT_FOUND'),
    );
    await signUp(tester);
    await tester.enterText(find.byType(Pinput), '123456');
    await settle(tester);
    await tap(tester, find.text('Continue'));
    expect(find.text('Get going with email'), findsOneWidget);
    expect(find.text('ada@example.com'), findsOneWidget);
  });

  testWidgets('only an unavailable Google offers another try', (tester) async {
    await pumpApp(tester, prefs: await buildPrefs());
    final context = tester.element(find.byType(AuthScreen));
    final bloc = context.read<AuthBloc>();
    AuthError error(String code) => AuthError(
      ApiError.from(apiError(503, code)).message,
      isApiError: true,
      code: code,
    );

    showAuthError(context, error('GOOGLE_TOKEN_INVALID'));
    await settle(tester);
    expect(find.text('Try again'), findsNothing);

    showAuthError(context, error('GOOGLE_UNAVAILABLE'));
    await settle(tester);
    expect(find.text('Google sign-in is unavailable right now'), findsOneWidget);
    final loading = expectLater(bloc.stream, emits(isA<AuthLoading>()));
    await tap(tester, find.text('Try again'));
    await loading;
  });

  testWidgets('an expired sign-up says so on the first screen', (tester) async {
    await pumpApp(
      tester,
      prefs: await buildPrefs({'onboarding_token': 't'}),
      repository: FakeAuthRepository()
        ..statusError = apiError(401, 'ONBOARDING_TOKEN_INVALID'),
    );
    expect(find.byType(AuthScreen), findsOneWidget);
    expect(find.textContaining('sign-up session expired'), findsOneWidget);
  });
}
