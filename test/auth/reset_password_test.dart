import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pinput/pinput.dart';
import 'package:rapid_app/core/models/api_error.dart';
import 'package:rapid_app/core/utils/validators.dart';
import 'package:rapid_app/core/widgets/rapid_button.dart';
import 'package:rapid_app/features/auth/presentation/screens/auth_screen.dart';
import 'package:rapid_app/features/auth/presentation/screens/reset_password_screen.dart';

import 'auth_test_helpers.dart';

const _email = 'ada@example.com';
const _password = 'Secret123!';

void main() {
  setUpAll(loadAppFonts);

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder.hitTestable());
    await settle(tester);
  }

  /// Opens the screen from login and asks for a code.
  Future<void> requestCode(
    WidgetTester tester,
    FakeAuthRepository repository, [
    ThemeMode mode = ThemeMode.light,
  ]) async {
    await pumpApp(
      tester,
      prefs: await buildPrefs(),
      repository: repository,
      themeMode: mode,
    );
    await tester.enterText(find.byType(TextField), _email);
    await tap(tester, find.textContaining('Already have an account?'));
    await tap(tester, find.text('Forgot password?'));
    expect(find.byType(ResetPasswordScreen), findsOneWidget);
    expect(find.text(_email), findsOneWidget);
    await tap(tester, find.text('Send code'));
  }

  Future<void> submit(
    WidgetTester tester, {
    String code = '739204',
    String password = _password,
    String? confirmation,
  }) async {
    final fields = find.widgetWithText(TextField, 'New password');
    await tester.enterText(find.byType(Pinput), code);
    await tester.enterText(fields, password);
    await tester.enterText(
      find.widgetWithText(TextField, 'Re-type your new password'),
      confirmation ?? password,
    );
    await settle(tester);
    await tap(tester, find.widgetWithText(RapidButton, 'Reset password'));
  }

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('resets the password and returns to login ($mode)', (tester) async {
      final repository = FakeAuthRepository();
      await requestCode(tester, repository, mode);
      await submit(tester);
      expect(repository.forgotEmails, [_email]);
      expect(repository.resets.single, {
        'email': _email,
        'otp': '739204',
        'newPassword': _password,
        'confirmPassword': _password,
      });
      expect(find.text('Welcome back'), findsOneWidget);
      expect(find.text(_email), findsOneWidget);
      // The app hides a message repeated within 1.5 seconds, as in the second run
      if (mode == ThemeMode.light) {
        expect(find.textContaining('Password changed'), findsOneWidget);
      }
      expect(
        find.byType(ResetPasswordScreen, skipOffstage: false),
        findsNothing,
      );
    });
  }

  testWidgets('the first screen opens it with the email filled in', (tester) async {
    await pumpApp(tester, prefs: await buildPrefs());
    await tester.enterText(find.byType(TextField), _email);
    await tap(tester, find.text('Forgot password?'));
    expect(find.byType(ResetPasswordScreen), findsOneWidget);
    expect(find.text(_email), findsOneWidget);
  });

  testWidgets('both password fields hide what is typed', (tester) async {
    await requestCode(tester, FakeAuthRepository());
    for (final hint in ['New password', 'Re-type your new password']) {
      final field = tester.widget<TextField>(
        find.widgetWithText(TextField, hint),
      );
      expect(field.obscureText, isTrue, reason: hint);
    }
  });

  testWidgets('nothing is sent while the form is incomplete', (tester) async {
    final repository = FakeAuthRepository();
    await requestCode(tester, repository);
    await submit(tester, code: '73');
    expect(find.text('Enter the 6-digit code'), findsOneWidget);
    await submit(tester, password: 'secret123');
    await submit(tester, confirmation: 'Other123!');
    expect(repository.resets, isEmpty);
  });

  testWidgets('an expired code is cleared; a refused password keeps it', (tester) async {
    final repository = FakeAuthRepository();
    String code() =>
        tester.widget<Pinput>(find.byType(Pinput)).controller!.text;
    await requestCode(tester, repository);

    repository.resetError = apiError(400, '');
    await submit(tester);
    expect(code(), '739204');

    repository.resetError = apiError(400, 'OTP_EXPIRED');
    await submit(tester);
    expect(code(), isEmpty);
    expect(find.byType(ResetPasswordScreen), findsOneWidget);
    expect(find.text(_password, skipOffstage: false), findsWidgets);
  });

  testWidgets('a new code can be requested after a minute', (tester) async {
    final repository = FakeAuthRepository();
    await requestCode(tester, repository);
    await tap(tester, find.textContaining('Resend code in'));
    expect(repository.forgotEmails, hasLength(1));
    for (var s = 0; s < 62; s++) {
      await tester.pump(const Duration(seconds: 1));
    }
    await tap(tester, find.text('Resend code'));
    expect(repository.forgotEmails, [_email, _email]);
    expect(find.textContaining('Resend code in'), findsOneWidget);
  });

  testWidgets('a Google account goes back to the Google button', (tester) async {
    await requestCode(
      tester,
      FakeAuthRepository()..otpError = apiError(409, 'EMAIL_USES_GOOGLE'),
    );
    expect(find.byType(AuthScreen), findsOneWidget);
    expect(find.text('This email uses Google sign-in'), findsOneWidget);
  });

  testWidgets('an unknown email opens sign-up', (tester) async {
    await requestCode(
      tester,
      FakeAuthRepository()..otpError = apiError(404, 'ACCOUNT_NOT_FOUND'),
    );
    expect(find.text('Get going with email'), findsOneWidget);
  });

  test('new passwords follow the backend rules', () {
    expect(validateNewPassword(_password, _password), isNull);
    for (final bad in ['Se1!', 'secret123!', 'SECRET123!', 'Secretary!', 'Secret1234']) {
      expect(validateNewPassword(bad, bad), isNotNull, reason: bad);
    }
    expect(validateNewPassword(_password, 'x'), 'Passwords do not match');
  });

  test('validation errors show their own message, never a technical one', () {
    String message(Object? body) {
      final options = RequestOptions(path: '/');
      return ApiError.from(
        DioException.badResponse(
          statusCode: 400,
          requestOptions: options,
          response: Response(requestOptions: options, data: body, statusCode: 400),
        ),
      ).message;
    }

    expect(
      message(<String, dynamic>{
        'errors': {
          'NewPassword': ['Too weak'],
        },
      }),
      'Too weak',
    );
    expect(message(''), 'Something went wrong. Please try again.');
  });
}
