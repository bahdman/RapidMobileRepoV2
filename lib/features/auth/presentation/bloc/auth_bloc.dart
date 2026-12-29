import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:rapid_app/core/models/api_error.dart';
import 'package:rapid_app/core/services/push_notification_service.dart';
import 'package:rapid_app/core/services/user_service.dart';
import 'package:rapid_app/core/utils/shared_prefs_helper.dart';
import 'package:rapid_app/features/auth/domain/repositories/auth_repository.dart';
import 'package:rapid_app/features/auth/data/models/auth_models.dart';
import 'package:rapid_app/features/auth/presentation/bloc/auth_event.dart';
import 'package:rapid_app/features/auth/presentation/bloc/auth_state.dart';

class AuthBloc extends Bloc<AuthEvent, AuthState> {
  final AuthRepository _authRepository;
  final SharedPrefsHelper _prefsHelper;
  final UserService _userService;
  final PushNotificationService _pushNotificationService;
  final GoogleSignIn _googleSignIn = GoogleSignIn.instance;
  bool _isInitialized = false;

  AuthBloc(
    this._authRepository,
    this._prefsHelper,
    this._userService,
    this._pushNotificationService,
  ) : super(AuthInitial()) {
    on<GoogleSignInRequested>(_onGoogleSignIn);
    on<OnboardingResumeRequested>(_onOnboardingResume);
    on<TermsAccepted>(_onTermsAccepted);
    on<CreateEmailAccountRequested>(_onCreateEmailAccount);
    on<CompleteOnboardingRequested>(_onCompleteOnboarding);
    on<RequestOtpRequested>(_onRequestOtp);
    on<VerifyOtpRequested>(_onVerifyOtp);
    on<ForgotPasswordRequested>(_onForgotPassword);
    on<ResetPasswordRequested>(_onResetPassword);
    on<AppAuthLoginRequested>(_onAppAuthLogin);
    on<GenerateAccessTokenRequested>(_onGenerateAccessToken);
    on<LogoutRequested>(_onLogout);
  }

  Future<void> _onGoogleSignIn(
    GoogleSignInRequested event,
    Emitter<AuthState> emit,
  ) async {
    emit(AuthLoading());
    try {
      // 1. Authenticate with Google
      if (!_isInitialized) {
        await _googleSignIn.initialize();
        _isInitialized = true;
      }

      final GoogleSignInAccount googleUser;
      try {
        googleUser = await _googleSignIn.authenticate();
      } catch (e) {
        // User cancelled / aborted the Google sign-in sheet — not an API error
        emit(AuthError('Google Sign-In aborted: $e'));
        return;
      }

      final GoogleSignInAuthentication googleAuth = googleUser.authentication;
      final String? idToken = googleAuth.idToken;

      if (idToken == null) {
        emit(const AuthError('Failed to retrieve ID Token from Google.'));
        return;
      }

      // 2. Log in. New users, and those who have not accepted the terms, get
      //    an error that says so, which _handleError turns into the next step.
      try {
        final loginResponse = await _authRepository.googleLogin(idToken);
        final data = loginResponse.data;
        if (data != null && data.accessToken.isNotEmpty) {
          await _saveSession(
            accessToken: data.accessToken,
            refreshToken: data.refreshToken,
            accessTokenExpiry: data.accessTokenExpiry,
            refreshTokenExpiry: data.refreshTokenExpiry,
            userId: data.id,
            withGoogle: true,
          );

          emit(AuthAuthenticated());
          // Register device token with the backend after successful login
          unawaited(_pushNotificationService.registerDevice());
          return;
        } else {
          emit(const AuthError('Login failed: no session returned.', isApiError: true));
        }
      } on DioException catch (e, stackTrace) {
        await _handleError(e, stackTrace, emit, email: googleUser.email);
      }
    } catch (e, stackTrace) {
      await _handleError(e, stackTrace, emit);
    }
  }

  Future<void> _onOnboardingResume(
    OnboardingResumeRequested event,
    Emitter<AuthState> emit,
  ) async {
    final token = _prefsHelper.getOnboardingToken();
    if (token == null) return;
    emit(AuthLoading());
    try {
      final response = await _authRepository.getOnboardingStatus(token);
      final progress = response.data?.withDefaults(onboardingToken: token);
      if (progress == null) {
        emit(AuthInitial());
      } else if (progress.nextStep == OnboardingStep.done) {
        // Finished elsewhere. This endpoint returns no tokens, so log in.
        await _prefsHelper.clearOnboardingToken();
        emit(AuthInitial());
      } else {
        await _requireOnboarding(progress, emit);
      }
    } catch (e, stackTrace) {
      if (ApiError.from(e).code == ApiErrorCode.onboardingTokenInvalid) {
        await _handleError(e, stackTrace, emit);
      } else {
        // The user did not ask for this, so a network problem is not shown.
        // The token is kept for the next time the app opens.
        debugPrint('Could not check the unfinished sign-up: $e');
        emit(AuthInitial());
      }
    }
  }

  /// Remembers the onboarding token and sends the user to the next step.
  Future<void> _requireOnboarding(
    OnboardingProgress progress,
    Emitter<AuthState> emit,
  ) async {
    final token = progress.onboardingToken;
    if (token != null && token.isNotEmpty) {
      await _prefsHelper.saveOnboardingToken(token);
    }
    emit(AuthOnboardingRequired(progress));
  }

  Future<void> _onTermsAccepted(
    TermsAccepted event,
    Emitter<AuthState> emit,
  ) async {
    emit(AuthLoading());
    try {
      final termsResponse = await _authRepository.acceptGoogleTerms(event.onboardingToken, event.dob, event.acceptTerms);
      if (termsResponse.data != null && termsResponse.data!.authCredentials != null) {
        final data = termsResponse.data!;
        final credentials = data.authCredentials!;
        await _saveCredentials(credentials, userId: data.id, withGoogle: true);
        await _fillMissingName(data, credentials.accessToken);

        emit(AuthAuthenticated());
        // Register device token with the backend after accepting terms
        unawaited(_pushNotificationService.registerDevice());
      } else {
        emit(const AuthError('Failed to retrieve tokens after accepting terms.', isApiError: true));
      }
    } catch (e, stackTrace) {
      await _handleError(e, stackTrace, emit);
    }
  }

  Future<void> _onCreateEmailAccount(
    CreateEmailAccountRequested event,
    Emitter<AuthState> emit,
  ) async {
    emit(AuthLoading());
    try {
      final response = await _authRepository.createEmailAccount(event.request);
      if (response.data != null) {
        emit(CreateEmailAccountSuccess(response.data!));
      } else {
        emit(const AuthError('Failed to create account: no data returned.', isApiError: true));
      }
    } catch (e, stackTrace) {
      await _handleError(e, stackTrace, emit, email: event.request.email);
    }
  }

  Future<void> _onCompleteOnboarding(
    CompleteOnboardingRequested event,
    Emitter<AuthState> emit,
  ) async {
    emit(AuthLoading());
    try {
      final response = await _authRepository.completeOnboarding(event.request);
      if (response.data != null && response.data!.authCredentials != null) {
        await _saveCredentials(
          response.data!.authCredentials!,
          userId: response.data!.id,
        );
        // Mark sign-up as fully completed
        await _prefsHelper.setHasRegistered(true);
        emit(AuthAuthenticated());
        // Register device token for email onboarding completion
        unawaited(_pushNotificationService.registerDevice());
      } else {
        emit(const AuthError('Failed to retrieve tokens after onboarding.', isApiError: true));
      }
    } catch (e, stackTrace) {
      await _handleError(e, stackTrace, emit);
    }
  }

  Future<void> _onRequestOtp(
    RequestOtpRequested event,
    Emitter<AuthState> emit,
  ) async {
    emit(AuthLoading());
    try {
      final response = await _authRepository.requestOtp(event.request);
      if (response.data != null) {
        emit(RequestOtpSuccess(response.data!));
      } else {
        emit(const AuthError('Failed to request OTP: no data returned.', isApiError: true));
      }
    } catch (e, stackTrace) {
      await _handleError(e, stackTrace, emit, email: event.request.contact);
    }
  }

  Future<void> _onVerifyOtp(
    VerifyOtpRequested event,
    Emitter<AuthState> emit,
  ) async {
    emit(AuthLoading());
    try {
      final response = await _authRepository.verifyOtp(event.request);
      if (response.data != null) {
        final data = response.data!;
        if (data.progress.nextStep != OnboardingStep.done) {
          await _requireOnboarding(data.progress, emit);
        } else if (data.authCredentials != null) {
          await _saveCredentials(data.authCredentials!);
          // OTP verified — sign-up is complete, mark it
          await _prefsHelper.setHasRegistered(true);
          emit(AuthAuthenticated());
          // Register device token after OTP verification
          unawaited(_pushNotificationService.registerDevice());
        } else {
          emit(const AuthError('Missing auth credentials for login.', isApiError: true));
        }
      } else {
        emit(const AuthError('Failed to verify OTP: no data returned.', isApiError: true));
      }
    } catch (e, stackTrace) {
      await _handleError(e, stackTrace, emit, email: event.email);
    }
  }

  Future<void> _onForgotPassword(
    ForgotPasswordRequested event,
    Emitter<AuthState> emit,
  ) async {
    emit(AuthLoading());
    try {
      await _authRepository.forgotPassword(event.email);
      emit(PasswordResetCodeSent(event.email));
    } catch (e, stackTrace) {
      await _handleError(e, stackTrace, emit, email: event.email);
    }
  }

  Future<void> _onResetPassword(
    ResetPasswordRequested event,
    Emitter<AuthState> emit,
  ) async {
    emit(AuthLoading());
    try {
      await _authRepository.resetPassword(event.request);
      emit(PasswordResetSuccess(event.request.email));
    } catch (e, stackTrace) {
      await _handleError(e, stackTrace, emit, email: event.request.email);
    }
  }

  Future<void> _onAppAuthLogin(
    AppAuthLoginRequested event,
    Emitter<AuthState> emit,
  ) async {
    emit(AuthLoading());
    try {
      final response = await _authRepository.appAuthLogin(event.request);
      final data = response.data;
      if (data != null && data.accessToken.isNotEmpty) {
        await _saveSession(
          accessToken: data.accessToken,
          refreshToken: data.refreshToken,
          accessTokenExpiry: data.accessTokenExpiry,
          refreshTokenExpiry: data.refreshTokenExpiry,
          userId: data.userId,
        );
        // This device now has a known account, so offer login first next time
        await _prefsHelper.setHasRegistered(true);
        emit(AppAuthLoginSuccess(data));
        emit(AuthAuthenticated());
        // Register device token after app-auth login
        unawaited(_pushNotificationService.registerDevice());
      } else {
        emit(const AuthError('Login failed: no session returned.', isApiError: true));
      }
    } catch (e, stackTrace) {
      await _handleError(e, stackTrace, emit, email: event.request.email);
    }
  }

  Future<void> _onGenerateAccessToken(
    GenerateAccessTokenRequested event,
    Emitter<AuthState> emit,
  ) async {
    emit(AuthLoading());
    try {
      final response = await _authRepository.generateAccessToken(event.request);
      if (response.data != null) {
        final data = response.data!;
        await _saveSession(
          accessToken: data.accessToken,
          refreshToken: data.refreshToken,
          accessTokenExpiry: data.accessTokenExpiresAtUtc,
          refreshTokenExpiry: data.refreshTokenExpiresAtUtc,
          userId: event.request.userId,
          withGoogle: _prefsHelper.isSignedInWithGoogle(),
        );
        // We might not need to emit anything for a background refresh
        // But for completeness we can emit authenticated
        emit(AuthAuthenticated());
        // Re-register push token in case it was refreshed
        unawaited(_pushNotificationService.registerDevice());
      } else {
        emit(const AuthError('Failed to refresh token: no data returned.', isApiError: true));
      }
    } catch (e, stackTrace) {
      await _handleError(e, stackTrace, emit);
    }
  }

  Future<void> _onLogout(
    LogoutRequested event,
    Emitter<AuthState> emit,
  ) async {
    emit(AuthLoading());
    try {
      final refreshToken = _prefsHelper.getRefreshToken() ?? '';
      try {
        await _authRepository.logout(LogoutRequest(userId: event.userId, refreshToken: refreshToken));
      } catch (e) {
        // The session was already over, so only the local sign-out is left. The
        // refresh interceptor clears the token when it finds that out itself.
        final alreadyEnded =
            ApiError.from(e).code == ApiErrorCode.sessionEnded ||
            _prefsHelper.getRefreshToken() == null;
        if (!alreadyEnded) rethrow;
      }
      // The backend stops notifications for this session. Calling it again with
      // the ended session's token would look like a session ended remotely.
      await _pushNotificationService.deleteLocalToken();
      await _userService.clearCache();
      await _prefsHelper.clearAuth();
      emit(AuthLoggedOut());
    } catch (e, stackTrace) {
      await _handleError(e, stackTrace, emit);
    }
  }

  Future<void> _saveCredentials(
    AuthCredentials credentials, {
    String userId = '',
    bool withGoogle = false,
  }) {
    return _saveSession(
      accessToken: credentials.accessToken,
      refreshToken: credentials.refreshToken,
      accessTokenExpiry: credentials.accessTokenExpiry,
      refreshTokenExpiry: credentials.refreshTokenExpiry,
      userId: userId,
      withGoogle: withGoogle,
    );
  }

  /// Saves the Google name if the backend has none. A saved profile is left
  /// alone, because returning users can also be asked to accept the terms.
  Future<void> _fillMissingName(GoogleTermsData data, String accessToken) async {
    if (data.firstName.isEmpty) return;
    try {
      final profile = await _userService
          .getUserProfile(refresh: true)
          .timeout(const Duration(seconds: 10));
      if (profile == null || profile.firstName.isNotEmpty) return;
      await _userService.updateUserProfile(
        email: profile.email.isNotEmpty
            ? profile.email
            : _getEmailFromJwt(accessToken) ?? '',
        firstName: data.firstName,
        lastName: data.lastName,
        phoneNumber: profile.phoneNumber,
      );
    } catch (e) {
      debugPrint('Failed to save the Google name: $e');
    }
  }

  /// Stores everything needed to stay signed in. The user ID is required to
  /// refresh the session, so when a response has none it is read from the profile.
  Future<void> _saveSession({
    required String accessToken,
    required String refreshToken,
    required String accessTokenExpiry,
    required String refreshTokenExpiry,
    required String userId,
    bool withGoogle = false,
  }) async {
    await _prefsHelper.clearOnboardingToken();
    await _prefsHelper.setSignedInWithGoogle(withGoogle);
    await _prefsHelper.saveToken(accessToken);
    await _prefsHelper.saveRefreshToken(refreshToken);
    await _prefsHelper.saveAccessTokenExpiry(accessTokenExpiry);
    await _prefsHelper.saveRefreshTokenExpiry(refreshTokenExpiry);

    var id = userId;
    if (id.isEmpty) {
      try {
        final profile = await _userService
            .getUserProfile(refresh: true)
            .timeout(const Duration(seconds: 10));
        id = profile?.userId ?? '';
      } catch (e) {
        // Must not block sign-in; the session just cannot be refreshed later
        debugPrint('Failed to read the user ID after sign-in: $e');
      }
    }
    if (id.isNotEmpty) await _prefsHelper.saveUser(id);
  }

  String? _getEmailFromJwt(String token) {
    try {
      final parts = token.split('.');
      if (parts.length != 3) return null;
      final payload = parts[1];
      final normalized = base64Url.normalize(payload);
      final decodedString = utf8.decode(base64Url.decode(normalized));
      final decodedMap = json.decode(decodedString) as Map<String, dynamic>;
      return decodedMap['http://schemas.xmlsoap.org/ws/2005/05/identity/claims/name'] as String?;
    } catch (e) {
      debugPrint('Error parsing email from JWT: $e');
      return null;
    }
  }

  /// Emits the next step when sign-up is unfinished, otherwise an error.
  /// [email] is the address the request was about.
  Future<void> _handleError(
    Object error,
    StackTrace stackTrace,
    Emitter<AuthState> emit, {
    String? email,
  }) async {
    final apiError = ApiError.from(error);
    if (apiError.code == ApiErrorCode.onboardingIncomplete &&
        apiError.data != null) {
      await _requireOnboarding(
        OnboardingProgress.fromJson(apiError.data!).withDefaults(email: email),
        emit,
      );
      return;
    }
    if (apiError.code == ApiErrorCode.onboardingTokenInvalid) {
      await _prefsHelper.clearOnboardingToken();
    }

    if (error is DioException) {
      final statusCode = error.response?.statusCode;
      debugPrint('================ DEVELOPER LOG ================');
      debugPrint('Source: AuthBloc API Call');
      debugPrint('Type: DioException');
      debugPrint('Status Code: $statusCode');
      debugPrint('Path: ${error.requestOptions.path}');
      debugPrint('Error: ${error.message}');
      if (kDebugMode && error.response?.data != null) {
        debugPrint('Response Body: ${error.response?.data}');
      }
      debugPrint('Stacktrace: $stackTrace');
      debugPrint('==============================================');
    } else {
      debugPrint('================ DEVELOPER LOG ================');
      debugPrint('Source: AuthBloc Internal');
      debugPrint('Error: $error');
      debugPrint('Stacktrace: $stackTrace');
      debugPrint('==============================================');
    }

    emit(
      AuthError(
        apiError.message,
        isApiError: error is DioException,
        code: apiError.code,
        email: email,
      ),
    );
  }
}
