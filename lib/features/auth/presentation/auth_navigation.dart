import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:rapid_app/core/models/api_error.dart';
import 'package:rapid_app/core/utils/snackbar_utils.dart';
import 'package:rapid_app/features/auth/data/models/auth_models.dart';
import 'package:rapid_app/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:rapid_app/features/auth/presentation/bloc/auth_event.dart';
import 'package:rapid_app/features/auth/presentation/bloc/auth_state.dart';
import 'package:rapid_app/route_names.dart';

/// All sign-in screens share one AuthBloc, and those lower in the stack still
/// hear its states. Only the visible screen should react.
bool isVisibleScreen(BuildContext context) =>
    ModalRoute.of(context)?.isCurrent ?? false;

/// Opens the screen for the step the user still has to finish.
void openOnboardingStep(BuildContext context, OnboardingProgress progress) {
  switch (progress.nextStep) {
    case OnboardingStep.verifyOtp:
      context.pushNamed(
        AppRoutes.emailOtp,
        extra: {
          'challengeId': progress.challengeId ?? '',
          'contact': progress.email ?? '',
        },
      );
    case OnboardingStep.completeProfile:
      context.pushNamed(AppRoutes.createAccount, extra: progress);
    case OnboardingStep.acceptTerms:
      context.pushNamed(AppRoutes.personalInfo, extra: progress);
    case OnboardingStep.done:
    case OnboardingStep.unknown:
      showGlobalSnackBar(
        'Please update the app to finish signing up.',
        isError: true,
      );
  }
}

/// Shows a failed request, and moves the user to the screen where they can do
/// something about it.
void showAuthError(BuildContext context, AuthError error) {
  if (!error.isApiError) return;
  final bloc = context.read<AuthBloc>();
  showGlobalSnackBar(
    error.message,
    isError: true,
    onRetry: error.code == ApiErrorCode.googleUnavailable
        ? () => bloc.add(GoogleSignInRequested())
        : null,
  );

  switch (error.code) {
    case ApiErrorCode.emailUsesPassword:
    case ApiErrorCode.emailExists:
      openEmailForm(context, login: true, email: error.email);
    case ApiErrorCode.accountNotFound:
      openEmailForm(context, login: false, email: error.email);
    case ApiErrorCode.emailUsesGoogle:
    case ApiErrorCode.onboardingTokenInvalid:
      // The first screen offers both Google and email login.
      _backToFirstScreen(context);
  }
}

void _backToFirstScreen(BuildContext context) =>
    Navigator.of(context).popUntil((route) => route.isFirst);

/// Goes back to the first screen and opens the email form on top of it.
void openEmailForm(
  BuildContext context, {
  required bool login,
  String? email,
}) {
  // Read before going back, which removes this screen.
  final router = GoRouter.of(context);
  _backToFirstScreen(context);
  router.pushNamed(
    AppRoutes.login,
    extra: {'email': email, 'startInLogin': login},
  );
}
