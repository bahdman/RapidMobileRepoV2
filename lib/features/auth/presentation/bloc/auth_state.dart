import 'package:equatable/equatable.dart';
import 'package:rapid_app/core/models/api_error.dart';
import 'package:rapid_app/features/auth/data/models/auth_models.dart';

abstract class AuthState extends Equatable {
  const AuthState();
  
  @override
  List<Object?> get props => [];
}

class AuthInitial extends AuthState {}

class AuthLoading extends AuthState {}

class AuthAuthenticated extends AuthState {}

class AuthError extends AuthState {
  final String message;
  /// True when the error originates from an API call (show snackbar).
  /// False for 3rd-party SDK errors like a cancelled Google Sign-In.
  final bool isApiError;

  /// An [ApiErrorCode], when the backend sent one.
  final String? code;

  /// The email the failed request was about, if known.
  final String? email;

  const AuthError(this.message, {this.isApiError = false, this.code, this.email});

  @override
  List<Object?> get props => [message, isApiError, code, email];
}

class CreateEmailAccountSuccess extends AuthState {
  final CreateEmailAccountResponse response;

  const CreateEmailAccountSuccess(this.response);

  @override
  List<Object?> get props => [response];
}

class RequestOtpSuccess extends AuthState {
  final RequestOtpResponse response;

  const RequestOtpSuccess(this.response);

  @override
  List<Object?> get props => [response];
}

/// The user is known but has steps to finish before they are signed in.
class AuthOnboardingRequired extends AuthState {
  final OnboardingProgress progress;

  const AuthOnboardingRequired(this.progress);

  @override
  List<Object?> get props => [progress];
}

class PasswordResetCodeSent extends AuthState {
  final String email;

  const PasswordResetCodeSent(this.email);

  @override
  List<Object?> get props => [email];
}

/// The new password is set. The user still has to log in with it.
class PasswordResetSuccess extends AuthState {
  final String email;

  const PasswordResetSuccess(this.email);

  @override
  List<Object?> get props => [email];
}

class AppAuthLoginSuccess extends AuthState {
  final AppAuthLoginResponse response;

  const AppAuthLoginSuccess(this.response);

  @override
  List<Object?> get props => [response];
}

class AuthLoggedOut extends AuthState {}
