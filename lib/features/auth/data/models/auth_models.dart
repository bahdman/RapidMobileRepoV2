/// What the user still has to do before they are signed in.
enum OnboardingStep {
  verifyOtp('VERIFY_OTP'),
  completeProfile('COMPLETE_PROFILE'),
  acceptTerms('ACCEPT_TERMS'),
  done('DONE'),

  /// A step this version of the app does not know.
  unknown('');

  final String code;
  const OnboardingStep(this.code);

  static OnboardingStep fromCode(String? code) =>
      values.firstWhere((s) => s.code == code, orElse: () => unknown);
}

/// Where an unfinished sign-up stopped, and what is needed to continue it.
class OnboardingProgress {
  final OnboardingStep nextStep;
  final String? challengeId;

  /// Lasts 60 minutes. Not an access token.
  final String? onboardingToken;
  final String? email;
  final String? firstName;
  final String? lastName;

  const OnboardingProgress({
    required this.nextStep,
    this.challengeId,
    this.onboardingToken,
    this.email,
    this.firstName,
    this.lastName,
  });

  factory OnboardingProgress.fromJson(Map<String, dynamic> json) {
    return OnboardingProgress(
      nextStep: OnboardingStep.fromCode(json['nextStep'] as String?),
      challengeId: json['challengeId'] as String?,
      onboardingToken: json['onboardingToken'] as String?,
      email: json['email'] as String?,
      firstName: json['firstName'] as String?,
      lastName: json['lastName'] as String?,
    );
  }

  /// Fills in values the response left out.
  OnboardingProgress withDefaults({String? onboardingToken, String? email}) {
    return OnboardingProgress(
      nextStep: nextStep,
      challengeId: challengeId,
      onboardingToken: this.onboardingToken ?? onboardingToken,
      email: this.email ?? email,
      firstName: firstName,
      lastName: lastName,
    );
  }
}

class AuthCredentials {
  final String accessToken;
  final String refreshToken;
  final String accessTokenExpiry;
  final String refreshTokenExpiry;

  AuthCredentials({
    required this.accessToken,
    required this.refreshToken,
    required this.accessTokenExpiry,
    required this.refreshTokenExpiry,
  });

  factory AuthCredentials.fromJson(Map<String, dynamic> json) {
    return AuthCredentials(
      accessToken: json['accessToken'] as String? ?? '',
      refreshToken: json['refreshToken'] as String? ?? '',
      accessTokenExpiry: json['accessTokenExpiry'] as String? ?? '',
      refreshTokenExpiry: json['refreshTokenExpiry'] as String? ?? '',
    );
  }
}

class GoogleTermsData {
  final String id;
  final String firstName;
  final String lastName;
  final String? dateAccepted;
  final AuthCredentials? authCredentials;

  GoogleTermsData({
    required this.id,
    required this.firstName,
    required this.lastName,
    this.dateAccepted,
    this.authCredentials,
  });

  factory GoogleTermsData.fromJson(Map<String, dynamic> json) {
    return GoogleTermsData(
      id: json['id'] as String? ?? '',
      firstName: json['firstName'] as String? ?? '',
      lastName: json['lastName'] as String? ?? '',
      dateAccepted: json['dateAccepted'] as String?,
      authCredentials: json['authCredentials'] != null
          ? AuthCredentials.fromJson(json['authCredentials'] as Map<String, dynamic>)
          : null,
    );
  }
}

class GoogleLoginData {
  final String id;
  final String name;
  final String accessToken;
  final String refreshToken;
  final String accessTokenExpiry;
  final String refreshTokenExpiry;

  GoogleLoginData({
    required this.id,
    required this.name,
    required this.accessToken,
    required this.refreshToken,
    required this.accessTokenExpiry,
    required this.refreshTokenExpiry,
  });

  factory GoogleLoginData.fromJson(Map<String, dynamic> json) {
    return GoogleLoginData(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      accessToken: json['accessToken'] as String? ?? '',
      refreshToken: json['refreshToken'] as String? ?? '',
      accessTokenExpiry: json['accessTokenExpiry'] as String? ?? '',
      refreshTokenExpiry: json['refreshTokenExpiry'] as String? ?? '',
    );
  }
}

class CreateEmailAccountRequest {
  final String email;
  final String password;
  final String confirmPassword;

  CreateEmailAccountRequest({
    required this.email,
    required this.password,
    required this.confirmPassword,
  });

  Map<String, dynamic> toJson() {
    return {
      'email': email,
      'password': password,
      'confirmPassword': confirmPassword,
    };
  }
}

/// The account itself is created only after the code is verified, so there is
/// no user ID yet.
class CreateEmailAccountResponse {
  final String email;
  final String challengeId;

  CreateEmailAccountResponse({required this.email, required this.challengeId});

  factory CreateEmailAccountResponse.fromJson(Map<String, dynamic> json) {
    return CreateEmailAccountResponse(
      email: json['email'] as String? ?? '',
      challengeId: json['challengeId'] as String? ?? '',
    );
  }
}

/// The form the backend takes a date of birth in: `YYYY-MM-DD`, with no time.
String formatDob(DateTime date) => date.toIso8601String().substring(0, 10);

class CompleteOnboardingRequest {
  final String onboardingToken;
  final String firstName;
  final String lastName;
  final String dob;
  final bool acceptTerms;

  CompleteOnboardingRequest({
    required this.onboardingToken,
    required this.firstName,
    required this.lastName,
    required this.dob,
    required this.acceptTerms,
  });

  Map<String, dynamic> toJson() {
    return {
      'onboardingToken': onboardingToken,
      'firstName': firstName,
      'lastName': lastName,
      'dob': dob,
      'acceptTerms': acceptTerms,
    };
  }
}

class CompleteOnboardingResponse {
  final String id;
  final String firstName;
  final String lastName;
  final AuthCredentials? authCredentials;

  CompleteOnboardingResponse({
    required this.id,
    required this.firstName,
    required this.lastName,
    this.authCredentials,
  });

  factory CompleteOnboardingResponse.fromJson(Map<String, dynamic> json) {
    return CompleteOnboardingResponse(
      id: json['id'] as String? ?? '',
      firstName: json['firstName'] as String? ?? '',
      lastName: json['lastName'] as String? ?? '',
      authCredentials: json['authCredentials'] != null
          ? AuthCredentials.fromJson(json['authCredentials'] as Map<String, dynamic>)
          : null,
    );
  }
}

class RequestOtpRequest {
  final String contact;

  /// The challenge being replaced by a resend. Left out for a new OTP login.
  final String? challengeId;

  RequestOtpRequest({required this.contact, this.challengeId});

  Map<String, dynamic> toJson() {
    return {'contact': contact, 'challengeId': ?challengeId};
  }
}

class RequestOtpResponse {
  final String challengeId;

  RequestOtpResponse({required this.challengeId});

  factory RequestOtpResponse.fromJson(Map<String, dynamic> json) {
    return RequestOtpResponse(
      challengeId: json['challengeId'] as String? ?? '',
    );
  }
}

class VerifyOtpRequest {
  final String challengeId;
  final String otp;

  VerifyOtpRequest({
    required this.challengeId,
    required this.otp,
  });

  Map<String, dynamic> toJson() {
    return {
      'challengeId': challengeId,
      'otp': otp,
    };
  }
}

class VerifyOtpResponse {
  final OnboardingProgress progress;

  /// Set when the next step is [OnboardingStep.done].
  final AuthCredentials? authCredentials;

  VerifyOtpResponse({required this.progress, this.authCredentials});

  factory VerifyOtpResponse.fromJson(Map<String, dynamic> json) {
    return VerifyOtpResponse(
      progress: OnboardingProgress.fromJson({
        ...json,
        // Until the new API is live, responses have no nextStep. A missing
        // session then means that the profile step is still to do.
        'nextStep':
            json['nextStep'] ??
            (json['authCredentials'] != null
                ? OnboardingStep.done.code
                : OnboardingStep.completeProfile.code),
      }),
      authCredentials: json['authCredentials'] != null
          ? AuthCredentials.fromJson(json['authCredentials'] as Map<String, dynamic>)
          : null,
    );
  }
}

class ResetPasswordRequest {
  final String email;
  final String otp;
  final String newPassword;
  final String confirmPassword;

  ResetPasswordRequest({
    required this.email,
    required this.otp,
    required this.newPassword,
    required this.confirmPassword,
  });

  Map<String, dynamic> toJson() {
    return {
      'email': email,
      'otp': otp,
      'newPassword': newPassword,
      'confirmPassword': confirmPassword,
    };
  }
}

class AppAuthLoginRequest {
  final String email;
  final String password;

  AppAuthLoginRequest({
    required this.email,
    required this.password,
  });

  Map<String, dynamic> toJson() {
    return {
      'email': email,
      'password': password,
    };
  }
}

class UserInfo {
  final String userId;
  final String email;
  final String firstName;
  final String lastName;
  final String createdAt;

  UserInfo({
    required this.userId,
    required this.email,
    required this.firstName,
    required this.lastName,
    required this.createdAt,
  });

  factory UserInfo.fromJson(Map<String, dynamic> json) {
    return UserInfo(
      userId: json['userId'] as String? ?? '',
      email: json['email'] as String? ?? '',
      firstName: json['firstName'] as String? ?? '',
      lastName: json['lastName'] as String? ?? '',
      createdAt: json['createdAt'] as String? ?? '',
    );
  }
}

class AppAuthLoginResponse {
  final String refreshToken;
  final String accessToken;
  final String accessTokenExpiry;
  final String refreshTokenExpiry;
  final String userId;
  final UserInfo? userInfo;

  AppAuthLoginResponse({
    required this.refreshToken,
    required this.accessToken,
    required this.accessTokenExpiry,
    required this.refreshTokenExpiry,
    required this.userId,
    this.userInfo,
  });

  factory AppAuthLoginResponse.fromJson(Map<String, dynamic> json) {
    return AppAuthLoginResponse(
      refreshToken: json['refreshToken'] as String? ?? '',
      accessToken: json['accessToken'] as String? ?? '',
      accessTokenExpiry: json['accessTokenExpiry'] as String? ?? '',
      refreshTokenExpiry: json['refreshTokenExpiry'] as String? ?? '',
      userId: json['userId'] as String? ?? '',
      userInfo: json['userInfo'] != null
          ? UserInfo.fromJson(json['userInfo'] as Map<String, dynamic>)
          : null,
    );
  }
}

class GenerateAccessTokenRequest {
  final String userId;
  final String refreshToken;

  GenerateAccessTokenRequest({
    required this.userId,
    required this.refreshToken,
  });

  Map<String, dynamic> toJson() {
    return {
      'userId': userId,
      'refreshToken': refreshToken,
    };
  }
}

class GenerateAccessTokenResponse {
  final String refreshToken;
  final String accessToken;
  final String accessTokenExpiresAtUtc;
  final String refreshTokenExpiresAtUtc;

  GenerateAccessTokenResponse({
    required this.refreshToken,
    required this.accessToken,
    required this.accessTokenExpiresAtUtc,
    required this.refreshTokenExpiresAtUtc,
  });

  factory GenerateAccessTokenResponse.fromJson(Map<String, dynamic> json) {
    return GenerateAccessTokenResponse(
      refreshToken: json['refreshToken'] as String? ?? '',
      accessToken: json['accessToken'] as String? ?? '',
      accessTokenExpiresAtUtc: json['accessTokenExpiresAtUtc'] as String? ?? '',
      refreshTokenExpiresAtUtc: json['refreshTokenExpiresAtUtc'] as String? ?? '',
    );
  }
}

class LogoutRequest {
  final String userId;
  final String refreshToken;

  LogoutRequest({
    required this.userId,
    required this.refreshToken,
  });

  Map<String, dynamic> toJson() {
    return {
      'userId': userId,
      'refreshToken': refreshToken,
    };
  }
}
