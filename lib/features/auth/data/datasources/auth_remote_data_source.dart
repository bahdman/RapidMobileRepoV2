import 'package:rapid_app/core/config/api_config.dart';
import 'package:rapid_app/core/models/api_error.dart';
import 'package:rapid_app/core/models/api_response.dart';
import 'package:rapid_app/core/services/api_service.dart';
import 'package:rapid_app/core/services/device_info_service.dart';
import 'package:rapid_app/features/auth/data/models/auth_models.dart';

abstract class AuthRemoteDataSource {
  Future<ApiResponse<GoogleTermsData>> acceptGoogleTerms(String onboardingToken, String dob, bool acceptTerms);
  Future<ApiResponse<GoogleLoginData>> googleLogin(String token);
  Future<ApiResponse<CreateEmailAccountResponse>> createEmailAccount(CreateEmailAccountRequest request);
  Future<ApiResponse<CompleteOnboardingResponse>> completeOnboarding(CompleteOnboardingRequest request);
  Future<ApiResponse<OnboardingProgress>> getOnboardingStatus(String onboardingToken);
  Future<ApiResponse<RequestOtpResponse>> requestOtp(RequestOtpRequest request);
  Future<ApiResponse<VerifyOtpResponse>> verifyOtp(VerifyOtpRequest request);
  Future<void> forgotPassword(String email);
  Future<void> resetPassword(ResetPasswordRequest request);
  Future<ApiResponse<AppAuthLoginResponse>> appAuthLogin(AppAuthLoginRequest request);
  Future<ApiResponse<GenerateAccessTokenResponse>> generateAccessToken(GenerateAccessTokenRequest request);
  Future<ApiResponse<bool>> logout(LogoutRequest request);
}

class AuthRemoteDataSourceImpl implements AuthRemoteDataSource {
  final ApiService _apiService;
  final DeviceInfoService _deviceInfo;

  AuthRemoteDataSourceImpl(this._apiService, this._deviceInfo);

  /// Adds the device details, which go with every request that returns tokens.
  Future<Map<String, dynamic>> _withDevice(Map<String, dynamic> body) async =>
      {...body, ...await _deviceInfo.payload()};

  @override
  Future<ApiResponse<GoogleTermsData>> acceptGoogleTerms(String onboardingToken, String dob, bool acceptTerms) async {
    final response = await _apiService.post(
      ApiConfig.googleAcceptTerms,
      data: await _withDevice({
        'onboardingToken': onboardingToken,
        'dob': dob,
        'acceptTerms': acceptTerms,
      }),
    );
    return ApiResponse<GoogleTermsData>.fromJson(
      response.data as Map<String, dynamic>,
      (json) => GoogleTermsData.fromJson(json as Map<String, dynamic>),
    );
  }

  @override
  Future<ApiResponse<GoogleLoginData>> googleLogin(String token) async {
    final response = await _apiService.post(
      ApiConfig.googleLogin,
      data: await _withDevice({'token': token}),
    );
    return ApiResponse<GoogleLoginData>.fromJson(
      response.data as Map<String, dynamic>,
      (json) => GoogleLoginData.fromJson(json as Map<String, dynamic>),
    );
  }

  @override
  Future<ApiResponse<CreateEmailAccountResponse>> createEmailAccount(CreateEmailAccountRequest request) async {
    final response = await _apiService.post(
      ApiConfig.createEmailAccount,
      data: request.toJson(),
    );
    return ApiResponse<CreateEmailAccountResponse>.fromJson(
      response.data as Map<String, dynamic>,
      (json) => CreateEmailAccountResponse.fromJson(json as Map<String, dynamic>),
    );
  }

  @override
  Future<ApiResponse<CompleteOnboardingResponse>> completeOnboarding(CompleteOnboardingRequest request) async {
    final response = await _apiService.post(
      ApiConfig.completeOnboarding,
      data: await _withDevice(request.toJson()),
    );
    return ApiResponse<CompleteOnboardingResponse>.fromJson(
      response.data as Map<String, dynamic>,
      (json) => CompleteOnboardingResponse.fromJson(json as Map<String, dynamic>),
    );
  }

  @override
  Future<ApiResponse<OnboardingProgress>> getOnboardingStatus(String onboardingToken) async {
    final response = await _apiService.post(
      ApiConfig.getOnboardingStatus,
      data: {'onboardingToken': onboardingToken},
    );
    return ApiResponse<OnboardingProgress>.fromJson(
      response.data as Map<String, dynamic>,
      (json) => OnboardingProgress.fromJson(json as Map<String, dynamic>),
    );
  }

  @override
  Future<ApiResponse<RequestOtpResponse>> requestOtp(RequestOtpRequest request) async {
    final response = await _apiService.post(
      ApiConfig.requestOtp,
      data: request.toJson(),
    );
    return ApiResponse<RequestOtpResponse>.fromJson(
      response.data as Map<String, dynamic>,
      (json) => RequestOtpResponse.fromJson(json as Map<String, dynamic>),
    );
  }

  @override
  Future<ApiResponse<VerifyOtpResponse>> verifyOtp(VerifyOtpRequest request) async {
    final response = await _apiService.post(
      ApiConfig.verifyOtp,
      data: await _withDevice(request.toJson()),
    );
    return ApiResponse<VerifyOtpResponse>.fromJson(
      response.data as Map<String, dynamic>,
      (json) => VerifyOtpResponse.fromJson(json as Map<String, dynamic>),
    );
  }

  @override
  Future<void> forgotPassword(String email) async {
    ensureSuccess(
      await _apiService.post(ApiConfig.forgotPassword, data: {'email': email}),
    );
  }

  @override
  Future<void> resetPassword(ResetPasswordRequest request) async {
    ensureSuccess(
      await _apiService.post(ApiConfig.resetPassword, data: request.toJson()),
    );
  }

  @override
  Future<ApiResponse<AppAuthLoginResponse>> appAuthLogin(AppAuthLoginRequest request) async {
    final response = await _apiService.post(
      ApiConfig.appAuthLogin,
      data: await _withDevice(request.toJson()),
    );
    return ApiResponse<AppAuthLoginResponse>.fromJson(
      response.data as Map<String, dynamic>,
      (json) => AppAuthLoginResponse.fromJson(json as Map<String, dynamic>),
    );
  }

  @override
  Future<ApiResponse<GenerateAccessTokenResponse>> generateAccessToken(GenerateAccessTokenRequest request) async {
    final response = await _apiService.post(
      ApiConfig.generateAccessToken,
      data: await _withDevice(request.toJson()),
    );
    return ApiResponse<GenerateAccessTokenResponse>.fromJson(
      response.data as Map<String, dynamic>,
      (json) => GenerateAccessTokenResponse.fromJson(json as Map<String, dynamic>),
    );
  }

  @override
  Future<ApiResponse<bool>> logout(LogoutRequest request) async {
    final response = await _apiService.post(
      ApiConfig.appAuthLogout,
      data: request.toJson(),
    );
    return ApiResponse<bool>.fromJson(
      response.data as Map<String, dynamic>,
      (json) => json as bool,
    );
  }
}
