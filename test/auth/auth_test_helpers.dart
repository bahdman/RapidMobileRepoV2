import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rapid_app/core/models/api_response.dart';
import 'package:rapid_app/core/services/push_notification_service.dart';
import 'package:rapid_app/core/services/user_service.dart';
import 'package:rapid_app/core/theme/app_theme.dart';
import 'package:rapid_app/core/utils/shared_prefs_helper.dart';
import 'package:rapid_app/core/utils/snackbar_utils.dart';
import 'package:rapid_app/features/auth/data/models/auth_models.dart';
import 'package:rapid_app/features/auth/domain/repositories/auth_repository.dart';
import 'package:rapid_app/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:rapid_app/router.dart';
import 'package:shared_preferences/shared_preferences.dart';

ApiResponse<T> ok<T>(T data) =>
    ApiResponse(isSuccess: true, statusCode: 200, message: '', data: data);

final credentials = AuthCredentials(
  accessToken: 'access',
  refreshToken: 'refresh',
  accessTokenExpiry: '2030-01-01T00:00:00Z',
  refreshTokenExpiry: '2030-02-01T00:00:00Z',
);

/// The error the backend sends with [code].
DioException apiError(int status, String code, [Map<String, dynamic>? data]) {
  final options = RequestOptions(path: '/');
  return DioException.badResponse(
    statusCode: status,
    requestOptions: options,
    response: Response(
      requestOptions: options,
      statusCode: status,
      data: {'errorCode': code, 'message': 'backend text', 'data': data},
    ),
  );
}

class FakeAuthRepository implements AuthRepository {
  /// Thrown by the matching request when set.
  Object? loginError;
  Object? createError;
  Object? statusError;
  Object? otpError;
  Object? logoutError;
  Object? resetError;
  final List<String> forgotEmails = [];
  final List<Map<String, dynamic>> resets = [];

  @override
  Future<void> forgotPassword(String email) async {
    forgotEmails.add(email);
    if (otpError != null) throw otpError!;
  }

  @override
  Future<void> resetPassword(ResetPasswordRequest request) async {
    resets.add(request.toJson());
    if (resetError != null) throw resetError!;
  }

  @override
  Future<ApiResponse<bool>> logout(LogoutRequest request) async {
    if (logoutError != null) throw logoutError!;
    return ok(true);
  }

  OnboardingProgress? status;
  final List<RequestOtpRequest> otpRequests = [];
  String? acceptedToken;
  final List<String> acceptedDobs = [];
  Object? termsError;
  Object? verifyError;

  @override
  Future<ApiResponse<AppAuthLoginResponse>> appAuthLogin(
    AppAuthLoginRequest request,
  ) async => throw loginError!;

  @override
  Future<ApiResponse<OnboardingProgress>> getOnboardingStatus(
    String onboardingToken,
  ) async {
    if (statusError != null) throw statusError!;
    return ok(status!);
  }

  @override
  Future<ApiResponse<RequestOtpResponse>> requestOtp(
    RequestOtpRequest request,
  ) async {
    otpRequests.add(request);
    if (otpError != null) throw otpError!;
    return ok(RequestOtpResponse(challengeId: 'challenge-${otpRequests.length + 1}'));
  }

  @override
  Future<ApiResponse<GoogleTermsData>> acceptGoogleTerms(
    String onboardingToken,
    String dob,
    bool acceptTerms,
  ) async {
    acceptedToken = onboardingToken;
    acceptedDobs.add(dob);
    if (termsError != null) throw termsError!;
    return ok(
      GoogleTermsData(
        id: 'user-1',
        firstName: 'Ada',
        lastName: 'Obi',
        authCredentials: credentials,
      ),
    );
  }

  CompleteOnboardingRequest? onboarding;

  /// When set, completing onboarding waits until this finishes.
  Completer<void>? onboardingGate;
  VerifyOtpResponse verifyResponse = VerifyOtpResponse(
    progress: const OnboardingProgress(
      nextStep: OnboardingStep.completeProfile,
      onboardingToken: 'onboarding-token',
    ),
  );

  @override
  Future<ApiResponse<CreateEmailAccountResponse>> createEmailAccount(
    CreateEmailAccountRequest request,
  ) async {
    if (createError != null) throw createError!;
    return ok(
      CreateEmailAccountResponse(
        email: request.email,
        challengeId: 'challenge-1',
      ),
    );
  }

  @override
  Future<ApiResponse<VerifyOtpResponse>> verifyOtp(
    VerifyOtpRequest request,
  ) async {
    if (verifyError != null) throw verifyError!;
    return ok(verifyResponse);
  }

  @override
  Future<ApiResponse<CompleteOnboardingResponse>> completeOnboarding(
    CompleteOnboardingRequest request,
  ) async {
    onboarding = request;
    await onboardingGate?.future;
    return ok(
      CompleteOnboardingResponse(
        id: 'user-1',
        firstName: request.firstName,
        lastName: request.lastName,
        authCredentials: credentials,
      ),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeUserService implements UserService {
  /// Null makes the profile request fail.
  String? profileUserId = 'user-from-profile';
  String profileFirstName = '';

  @override
  Future<void> clearCache() async {}

  /// The phone number sent with each profile update.
  final List<String> updatedPhones = [];

  @override
  Future<UserProfile?> updateUserProfile({
    required String email,
    required String firstName,
    required String lastName,
    required String phoneNumber,
  }) async {
    updatedPhones.add(phoneNumber);
    return null;
  }

  @override
  Future<UserProfile?> getUserProfile({bool refresh = false}) async {
    if (profileUserId == null) throw Exception('offline');
    return UserProfile.fromJson({
      'userId': profileUserId,
      'firstName': profileFirstName,
      'phoneNumber': '0803',
    });
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakePushService implements PushNotificationService {
  @override
  Future<void> registerDevice() async {}

  @override
  Future<void> deleteLocalToken() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<SharedPrefsHelper> buildPrefs([Map<String, Object> values = const {}]) async {
  SharedPreferences.setMockInitialValues(values);
  return SharedPrefsHelper(await SharedPreferences.getInstance());
}

/// Runs the real router from [route] on a phone-sized screen.
Future<void> pumpApp(
  WidgetTester tester, {
  required SharedPrefsHelper prefs,
  AuthRepository? repository,
  String route = '/auth',
  ThemeMode themeMode = ThemeMode.light,
}) async {
  tester.view.physicalSize = const Size(430, 932);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final router = buildRouter(route);
  addTearDown(router.dispose);
  await tester.pumpWidget(
    RepositoryProvider.value(
      value: prefs,
      child: BlocProvider(
        create: (_) => AuthBloc(
          repository ?? FakeAuthRepository(),
          prefs,
          FakeUserService(),
          FakePushService(),
        ),
        child: ScreenUtilInit(
          designSize: const Size(430, 932),
          builder: (_, _) => MaterialApp.router(
            debugShowCheckedModeBanner: false,
            scaffoldMessengerKey: scaffoldMessengerKey,
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: themeMode,
            routerConfig: router,
          ),
        ),
      ),
    ),
  );
  await settle(tester);
}

/// The loading animation repeats forever, so pumpAndSettle cannot be used.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The default test font is much wider than the real one and causes false
/// layout overflows. Call from setUpAll.
Future<void> loadAppFonts() async {
  final bytes = await File(
    'assets/fonts/Inter-VariableFont_opsz,wght.ttf',
  ).readAsBytes();
  // Text without a font family falls back to the test font, so replace it too.
  for (final family in ['Inter', 'FlutterTest']) {
    final loader = FontLoader(family)
      ..addFont(Future.value(ByteData.sublistView(bytes)));
    await loader.load();
  }
}
