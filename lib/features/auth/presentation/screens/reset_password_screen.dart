import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:rapid_app/core/models/api_error.dart';
import 'package:rapid_app/core/theme/app_colors.dart';
import 'package:rapid_app/core/utils/snackbar_utils.dart';
import 'package:rapid_app/core/utils/validators.dart';
import 'package:rapid_app/core/widgets/otp_code_field.dart';
import 'package:rapid_app/core/widgets/rapid_app_bar.dart';
import 'package:rapid_app/core/widgets/rapid_auth_animation.dart';
import 'package:rapid_app/core/widgets/rapid_button.dart';
import 'package:rapid_app/core/widgets/rapid_text_field.dart';
import 'package:rapid_app/features/auth/data/models/auth_models.dart';
import 'package:rapid_app/features/auth/presentation/auth_constants.dart';
import 'package:rapid_app/features/auth/presentation/auth_navigation.dart';
import 'package:rapid_app/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:rapid_app/features/auth/presentation/bloc/auth_event.dart';
import 'package:rapid_app/features/auth/presentation/bloc/auth_state.dart';

/// For a forgotten password: asks for the email, then for the code sent to it
/// together with the new password. Ends at login, because a reset signs the
/// user out everywhere.
class ResetPasswordScreen extends StatefulWidget {
  /// Email already typed on the login screen.
  final String? initialEmail;

  const ResetPasswordScreen({super.key, this.initialEmail});

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  late final _emailController = TextEditingController(
    text: widget.initialEmail,
  );
  final _codeController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  /// Where the code went. Null until one has been sent.
  String? _sentTo;
  Timer? _timer;
  int _resendIn = 0;

  @override
  void dispose() {
    _timer?.cancel();
    _emailController.dispose();
    _codeController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  void _startResendTimer() {
    _timer?.cancel();
    setState(() => _resendIn = otpResendSeconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() => _resendIn--);
      if (_resendIn <= 0) timer.cancel();
    });
  }

  void _sendCode() {
    final email = _sentTo ?? _emailController.text.trim();
    final emailError = validateEmail(email);
    if (emailError != null) {
      showGlobalSnackBar(emailError, isError: true);
      return;
    }
    FocusScope.of(context).unfocus();
    context.read<AuthBloc>().add(ForgotPasswordRequested(email));
  }

  void _resetPassword() {
    final error = _codeController.text.length != 6
        ? 'Enter the 6-digit code'
        : validateNewPassword(
            _passwordController.text,
            _confirmController.text,
          );
    if (error != null) {
      showGlobalSnackBar(error, isError: true);
      return;
    }
    FocusScope.of(context).unfocus();
    context.read<AuthBloc>().add(
      ResetPasswordRequested(
        ResetPasswordRequest(
          email: _sentTo!,
          otp: _codeController.text,
          newPassword: _passwordController.text,
          confirmPassword: _confirmController.text,
        ),
      ),
    );
  }

  void _onState(BuildContext context, AuthState state) {
    if (!isVisibleScreen(context)) return;
    if (state is PasswordResetCodeSent) {
      if (_sentTo != null) showGlobalSnackBar('Code sent again');
      _codeController.clear();
      setState(() => _sentTo = state.email);
      _startResendTimer();
    } else if (state is PasswordResetSuccess) {
      showGlobalSnackBar('Password changed. Log in with your new password.');
      openEmailForm(context, login: true, email: state.email);
    } else if (state is AuthError) {
      if (state.code == ApiErrorCode.otpExpired ||
          state.code == ApiErrorCode.otpAttemptsExceeded) {
        // This code can never work, but the typed password is worth keeping
        _codeController.clear();
      }
      showAuthError(context, state);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: const RapidAppBar(title: 'Reset password'),
      body: BlocConsumer<AuthBloc, AuthState>(
        listener: _onState,
        builder: (context, state) {
          return Stack(
            children: [
              SingleChildScrollView(
                padding: EdgeInsets.all(24.w),
                child: Column(
                  // Without a key per step, the re-typed password field takes
                  // over the email field's state and shows its text
                  key: ValueKey(_sentTo == null),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: _sentTo == null ? _emailStep() : _passwordStep(),
                ),
              ),
              RapidAuthLoadingOverlay(
                isVisible: state is AuthLoading,
                message: 'Just a moment...',
              ),
            ],
          );
        },
      ),
    );
  }

  List<Widget> _emailStep() {
    return [
      _text("Enter your email and we'll send you a 6-digit code."),
      SizedBox(height: 24.h),
      RapidTextField(
        controller: _emailController,
        hintText: 'some@email.com',
        keyboardType: TextInputType.emailAddress,
        backgroundColor: AppColors.primaryTxtFieldBg,
      ),
      SizedBox(height: 32.h),
      RapidButton(text: 'Send code', onPressed: _sendCode),
    ];
  }

  List<Widget> _passwordStep() {
    return [
      _text('Enter the code we sent to $_sentTo, then choose a new password.'),
      SizedBox(height: 24.h),
      OtpCodeField(controller: _codeController),
      SizedBox(height: 8.h),
      TextButton(
        onPressed: _resendIn > 0 ? null : _sendCode,
        child: Text(
          _resendIn > 0 ? 'Resend code in ${_resendIn}s' : 'Resend code',
        ),
      ),
      SizedBox(height: 16.h),
      RapidTextField(
        controller: _passwordController,
        hintText: 'New password',
        obscureText: true,
        backgroundColor: AppColors.primaryTxtFieldBg,
      ),
      SizedBox(height: 8.h),
      _text(newPasswordHint),
      SizedBox(height: 16.h),
      RapidTextField(
        controller: _confirmController,
        hintText: 'Re-type your new password',
        obscureText: true,
        backgroundColor: AppColors.primaryTxtFieldBg,
      ),
      SizedBox(height: 32.h),
      RapidButton(text: 'Reset password', onPressed: _resetPassword),
    ];
  }

  Widget _text(String text) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 14.sp,
        height: 1.4,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
  }
}
