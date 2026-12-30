import 'package:dio/dio.dart';

/// The `errorCode` values the backend sends. Use these for logic, never the
/// message text, which may change.
abstract final class ApiErrorCode {
  // Sign-in and onboarding
  static const onboardingIncomplete = 'ONBOARDING_INCOMPLETE';
  static const onboardingTokenInvalid = 'ONBOARDING_TOKEN_INVALID';
  /// The app did not send a device ID. Never expected.
  static const deviceRequired = 'DEVICE_REQUIRED';
  static const invalidCredentials = 'INVALID_CREDENTIALS';
  static const emailExists = 'EMAIL_EXISTS';
  static const accountNotFound = 'ACCOUNT_NOT_FOUND';
  static const accountLocked = 'ACCOUNT_LOCKED';
  static const accountDeactivated = 'ACCOUNT_DEACTIVATED';
  static const emailUsesPassword = 'EMAIL_USES_PASSWORD';
  static const emailUsesGoogle = 'EMAIL_USES_GOOGLE';
  static const googleEmailNotVerified = 'GOOGLE_EMAIL_NOT_VERIFIED';
  static const googleTokenInvalid = 'GOOGLE_TOKEN_INVALID';
  static const googleAccountConflict = 'GOOGLE_ACCOUNT_CONFLICT';
  /// The backend could not reach Google. Temporary, so offer another try.
  static const googleUnavailable = 'GOOGLE_UNAVAILABLE';
  static const dobRequired = 'DOB_REQUIRED';
  static const dobInvalid = 'DOB_INVALID';
  static const underAge = 'UNDER_AGE';

  // One-time codes
  static const otpInvalid = 'OTP_INVALID';
  static const otpExpired = 'OTP_EXPIRED';
  static const otpAttemptsExceeded = 'OTP_ATTEMPTS_EXCEEDED';
  static const otpCooldown = 'OTP_COOLDOWN';
  static const otpLimitReached = 'OTP_LIMIT_REACHED';
  static const rateLimited = 'RATE_LIMITED';

  // Sessions
  static const sessionEnded = 'SESSION_ENDED';
  static const sessionExpired = 'SESSION_EXPIRED';
  static const termsRequired = 'TERMS_REQUIRED';
  static const currentSession = 'CURRENT_SESSION';

  // Schedules
  static const scheduleInPast = 'SCHEDULE_IN_PAST';

  // Profile
  static const emailChangeRequiresVerification =
      'EMAIL_CHANGE_REQUIRES_VERIFICATION';
}

/// What the user sees for each code. Codes that are missing here fall back to
/// the message from the backend.
const Map<String, String> _messages = {
  ApiErrorCode.onboardingTokenInvalid:
      'Your sign-up session expired. Log in to continue.',
  ApiErrorCode.deviceRequired:
      "We couldn't sign you in. Update the app and try again.",
  ApiErrorCode.invalidCredentials: 'Wrong email or password.',
  ApiErrorCode.emailExists: 'You already have an account. Log in instead.',
  ApiErrorCode.accountNotFound:
      "We couldn't find an account for this email. Sign up to continue.",
  ApiErrorCode.accountLocked:
      'Too many wrong passwords. Try again in 15 minutes.',
  ApiErrorCode.accountDeactivated:
      'Your account has been deactivated. Please contact support.',
  ApiErrorCode.emailUsesPassword: 'This email uses a password',
  ApiErrorCode.emailUsesGoogle: 'This email uses Google sign-in',
  ApiErrorCode.googleEmailNotVerified:
      'Google has not verified this email. Verify it with Google and try again.',
  ApiErrorCode.googleTokenInvalid: 'Google sign-in expired. Please try again.',
  ApiErrorCode.googleAccountConflict:
      "This Google account doesn't match the one on record. Please contact support.",
  ApiErrorCode.googleUnavailable: 'Google sign-in is unavailable right now',
  ApiErrorCode.dobRequired: 'Enter your date of birth',
  ApiErrorCode.dobInvalid: 'Enter a valid date of birth',
  ApiErrorCode.underAge: 'You must be 18 or over to use RAPID',
  ApiErrorCode.otpInvalid: 'That code is wrong or already used. Check it, or request a new one.',
  ApiErrorCode.otpExpired: 'That code has expired. Request a new one.',
  ApiErrorCode.otpAttemptsExceeded:
      'Too many wrong codes. Request a new one.',
  ApiErrorCode.otpCooldown: 'Please wait a minute before asking for another code.',
  ApiErrorCode.otpLimitReached:
      "You've requested too many codes. Please try again later.",
  ApiErrorCode.rateLimited: 'Too many requests. Please try again shortly.',
  ApiErrorCode.scheduleInPast: 'Choose a future date and time',
  ApiErrorCode.emailChangeRequiresVerification:
      'Confirm your new email with a code before saving it.',
};

/// Throws when a response with a success status says the request failed. Used
/// where telling the user it worked would be harmful, as for passwords.
void ensureSuccess(Response<dynamic> response) {
  final body = response.data;
  if (body is Map<String, dynamic> && body['isSuccess'] == false) {
    throw DioException(
      requestOptions: response.requestOptions,
      response: response,
      type: DioExceptionType.badResponse,
    );
  }
}

/// The parts of a failed response the app uses.
class ApiError {
  final int? statusCode;

  /// Null for validation errors, some 401s and failures without a response.
  final String? code;
  final String message;

  /// The `data` object, which some errors include.
  final Map<String, dynamic>? data;

  const ApiError({this.statusCode, this.code, required this.message, this.data});

  factory ApiError.from(Object error) {
    if (error is! DioException) {
      return const ApiError(message: 'An unexpected error occurred');
    }
    final status = error.response?.statusCode;
    final body = error.response?.data;
    final map = body is Map<String, dynamic> ? body : const <String, dynamic>{};
    final code = map['errorCode']?.toString();
    final data = map['data'];
    return ApiError(
      statusCode: status,
      code: code,
      message:
          _messages[code] ??
          map['message']?.toString() ??
          _validationMessage(map['errors']) ??
          (error.response == null ? error.message : null) ??
          'Something went wrong. Please try again.',
      data: data is Map<String, dynamic> ? data : null,
    );
  }

  /// Validation errors can come as `{"errors": {"field": ["message"]}}`.
  static String? _validationMessage(Object? errors) {
    if (errors is! Map || errors.isEmpty) return null;
    final first = errors.values.first;
    return first is List && first.isNotEmpty ? first.first.toString() : null;
  }
}
