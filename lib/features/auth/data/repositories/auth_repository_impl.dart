import 'package:rapid_app/core/models/api_response.dart';
import 'package:rapid_app/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:rapid_app/features/auth/data/models/auth_models.dart';
import 'package:rapid_app/features/auth/domain/repositories/auth_repository.dart';

class AuthRepositoryImpl implements AuthRepository {
  final AuthRemoteDataSource _remoteDataSource;

  AuthRepositoryImpl(this._remoteDataSource);

  @override
  Future<ApiResponse<GoogleTermsData>> acceptGoogleTerms(String onboardingToken, String dob, bool acceptTerms) async {
    try {
      return await _remoteDataSource.acceptGoogleTerms(onboardingToken, dob, acceptTerms);
    } catch (e) {
      rethrow;
    }
  }

  @override
  Future<ApiResponse<GoogleLoginData>> googleLogin(String token) async {
    try {
      return await _remoteDataSource.googleLogin(token);
    } catch (e) {
      rethrow;
    }
  }

  @override
  Future<ApiResponse<CreateEmailAccountResponse>> createEmailAccount(CreateEmailAccountRequest request) async {
    try {
      return await _remoteDataSource.createEmailAccount(request);
    } catch (e) {
      rethrow;
    }
  }

  @override
  Future<ApiResponse<CompleteOnboardingResponse>> completeOnboarding(CompleteOnboardingRequest request) async {
    try {
      return await _remoteDataSource.completeOnboarding(request);
    } catch (e) {
      rethrow;
    }
  }

  @override
  Future<ApiResponse<OnboardingProgress>> getOnboardingStatus(String onboardingToken) {
    return _remoteDataSource.getOnboardingStatus(onboardingToken);
  }

  @override
  Future<ApiResponse<RequestOtpResponse>> requestOtp(RequestOtpRequest request) async {
    try {
      return await _remoteDataSource.requestOtp(request);
    } catch (e) {
      rethrow;
    }
  }

  @override
  Future<ApiResponse<VerifyOtpResponse>> verifyOtp(VerifyOtpRequest request) async {
    try {
      return await _remoteDataSource.verifyOtp(request);
    } catch (e) {
      rethrow;
    }
  }

  @override
  Future<void> forgotPassword(String email) =>
      _remoteDataSource.forgotPassword(email);

  @override
  Future<void> resetPassword(ResetPasswordRequest request) =>
      _remoteDataSource.resetPassword(request);

  @override
  Future<ApiResponse<AppAuthLoginResponse>> appAuthLogin(AppAuthLoginRequest request) async {
    try {
      return await _remoteDataSource.appAuthLogin(request);
    } catch (e) {
      rethrow;
    }
  }

  @override
  Future<ApiResponse<GenerateAccessTokenResponse>> generateAccessToken(GenerateAccessTokenRequest request) async {
    try {
      return await _remoteDataSource.generateAccessToken(request);
    } catch (e) {
      rethrow;
    }
  }

  @override
  Future<ApiResponse<bool>> logout(LogoutRequest request) async {
    try {
      return await _remoteDataSource.logout(request);
    } catch (e) {
      rethrow;
    }
  }
}
