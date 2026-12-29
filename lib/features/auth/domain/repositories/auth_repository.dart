import 'package:rapid_app/core/models/api_response.dart';
import 'package:rapid_app/features/auth/data/models/auth_models.dart';

abstract class AuthRepository {
  Future<ApiResponse<GoogleTermsData>> acceptGoogleTerms(String onboardingToken, String dob, bool acceptTerms);
  Future<ApiResponse<GoogleLoginData>> googleLogin(String token);
  Future<ApiResponse<CreateEmailAccountResponse>> createEmailAccount(CreateEmailAccountRequest request);
  Future<ApiResponse<CompleteOnboardingResponse>> completeOnboarding(CompleteOnboardingRequest request);
  Future<ApiResponse<OnboardingProgress>> getOnboardingStatus(String onboardingToken);
  Future<ApiResponse<RequestOtpResponse>> requestOtp(RequestOtpRequest request);
  Future<ApiResponse<VerifyOtpResponse>> verifyOtp(VerifyOtpRequest request);
  /// Emails a code for [resetPassword]. Calling it again replaces the code.
  Future<void> forgotPassword(String email);
  Future<void> resetPassword(ResetPasswordRequest request);
  Future<ApiResponse<AppAuthLoginResponse>> appAuthLogin(AppAuthLoginRequest request);
  Future<ApiResponse<GenerateAccessTokenResponse>> generateAccessToken(GenerateAccessTokenRequest request);
  Future<ApiResponse<bool>> logout(LogoutRequest request);
}
