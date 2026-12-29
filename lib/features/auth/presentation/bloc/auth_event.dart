import 'package:equatable/equatable.dart';
import 'package:rapid_app/features/auth/data/models/auth_models.dart';

abstract class AuthEvent extends Equatable {
  const AuthEvent();
  
  @override
  List<Object?> get props => [];
}

class GoogleSignInRequested extends AuthEvent {}

/// Continues a sign-up that was left unfinished when the app closed. Does
/// nothing when there is none.
class OnboardingResumeRequested extends AuthEvent {}

class TermsAccepted extends AuthEvent {
  final String onboardingToken;

  /// `YYYY-MM-DD`. Google does not provide it.
  final String dob;
  final bool acceptTerms;

  const TermsAccepted({
    required this.onboardingToken,
    required this.dob,
    required this.acceptTerms,
  });

  @override
  List<Object?> get props => [onboardingToken, dob, acceptTerms];
}

class CreateEmailAccountRequested extends AuthEvent {
  final CreateEmailAccountRequest request;

  const CreateEmailAccountRequested(this.request);

  @override
  List<Object?> get props => [request];
}

class CompleteOnboardingRequested extends AuthEvent {
  final CompleteOnboardingRequest request;

  const CompleteOnboardingRequested(this.request);

  @override
  List<Object?> get props => [request];
}

class RequestOtpRequested extends AuthEvent {
  final RequestOtpRequest request;

  const RequestOtpRequested(this.request);

  @override
  List<Object?> get props => [request];
}

class VerifyOtpRequested extends AuthEvent {
  final VerifyOtpRequest request;

  /// Where the code was sent, to fill in if the user has to start again.
  final String? email;

  const VerifyOtpRequested(this.request, {this.email});

  @override
  List<Object?> get props => [request, email];
}

class ForgotPasswordRequested extends AuthEvent {
  final String email;

  const ForgotPasswordRequested(this.email);

  @override
  List<Object?> get props => [email];
}

class ResetPasswordRequested extends AuthEvent {
  final ResetPasswordRequest request;

  const ResetPasswordRequested(this.request);

  @override
  List<Object?> get props => [request];
}

class AppAuthLoginRequested extends AuthEvent {
  final AppAuthLoginRequest request;

  const AppAuthLoginRequested(this.request);

  @override
  List<Object?> get props => [request];
}

class GenerateAccessTokenRequested extends AuthEvent {
  final GenerateAccessTokenRequest request;

  const GenerateAccessTokenRequested(this.request);

  @override
  List<Object?> get props => [request];
}

class LogoutRequested extends AuthEvent {
  final String userId;

  const LogoutRequested({required this.userId});

  @override
  List<Object?> get props => [userId];
}
