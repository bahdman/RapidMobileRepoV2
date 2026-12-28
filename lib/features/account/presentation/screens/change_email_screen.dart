import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:rapid_app/core/models/api_error.dart';
import 'package:rapid_app/core/services/user_service.dart';
import 'package:rapid_app/core/theme/app_colors.dart';
import 'package:rapid_app/core/utils/shared_prefs_helper.dart';
import 'package:rapid_app/core/utils/snackbar_utils.dart';
import 'package:rapid_app/core/utils/validators.dart';
import 'package:rapid_app/core/widgets/otp_code_field.dart';
import 'package:rapid_app/core/widgets/rapid_app_bar.dart';
import 'package:rapid_app/core/widgets/rapid_button.dart';
import 'package:rapid_app/core/widgets/rapid_text_field.dart';
import 'package:rapid_app/features/auth/presentation/auth_constants.dart';

/// Changes the account email: the new address first, then the code sent to it.
/// Returns the new email when it has taken effect.
class ChangeEmailScreen extends StatefulWidget {
  const ChangeEmailScreen({super.key});

  @override
  State<ChangeEmailScreen> createState() => _ChangeEmailScreenState();
}

class _ChangeEmailScreenState extends State<ChangeEmailScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _codeController = TextEditingController();

  late final UserService _userService = context.read<UserService>();

  /// Google users have no password to confirm.
  late final bool _needsPassword = !context
      .read<SharedPrefsHelper>()
      .isSignedInWithGoogle();

  /// Set once a code has been sent.
  String? _challengeId;
  bool _isBusy = false;
  Timer? _timer;
  int _resendIn = 0;

  String get _newEmail => _emailController.text.trim();

  @override
  void dispose() {
    _timer?.cancel();
    _emailController.dispose();
    _passwordController.dispose();
    _codeController.dispose();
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

  /// Also used to resend: each request replaces the previous code.
  Future<void> _sendCode() async {
    final emailError = validateEmail(_newEmail);
    if (emailError != null) {
      showGlobalSnackBar(emailError, isError: true);
      return;
    }
    if (_needsPassword && _passwordController.text.isEmpty) {
      showGlobalSnackBar('Please enter your password', isError: true);
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() => _isBusy = true);
    try {
      final challengeId = await _userService.requestEmailChange(
        newEmail: _newEmail,
        currentPassword: _needsPassword ? _passwordController.text : null,
      );
      if (!mounted) return;
      _codeController.clear();
      setState(() => _challengeId = challengeId);
      _startResendTimer();
    } catch (e) {
      showGlobalSnackBar(_messageFor(e), isError: true);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  /// The sign-in wording for these codes would be misleading here.
  String _messageFor(Object e) {
    final error = ApiError.from(e);
    return switch (error.code) {
      ApiErrorCode.invalidCredentials => 'That password is wrong.',
      ApiErrorCode.emailExists ||
      ApiErrorCode.emailUsesGoogle ||
      ApiErrorCode.emailUsesPassword => 'That email is already in use.',
      _ => error.message,
    };
  }

  Future<void> _confirm() async {
    setState(() => _isBusy = true);
    try {
      await _userService.confirmEmailChange(
        challengeId: _challengeId!,
        otp: _codeController.text,
      );
      if (!mounted) return;
      showGlobalSnackBar('Email changed');
      context.pop(_newEmail);
    } catch (e) {
      showGlobalSnackBar(_messageFor(e), isError: true);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: const RapidAppBar(title: 'Change email'),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(24.w),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: _challengeId == null ? _emailStep() : _codeStep(),
        ),
      ),
    );
  }

  List<Widget> _emailStep() {
    return [
      _text("We'll send a 6-digit code to your new email to confirm it."),
      SizedBox(height: 24.h),
      RapidTextField(
        controller: _emailController,
        hintText: 'New email',
        keyboardType: TextInputType.emailAddress,
        backgroundColor: AppColors.primaryTxtFieldBg,
      ),
      if (_needsPassword) ...[
        SizedBox(height: 16.h),
        RapidTextField(
          controller: _passwordController,
          hintText: 'Current password',
          obscureText: true,
          backgroundColor: AppColors.primaryTxtFieldBg,
        ),
      ],
      SizedBox(height: 32.h),
      RapidButton(text: 'Send code', isLoading: _isBusy, onPressed: _sendCode),
    ];
  }

  List<Widget> _codeStep() {
    return [
      _text('Enter the code we sent to $_newEmail.'),
      SizedBox(height: 24.h),
      OtpCodeField(
        controller: _codeController,
        onChanged: (_) => setState(() {}),
      ),
      SizedBox(height: 16.h),
      TextButton(
        onPressed: _resendIn > 0 || _isBusy ? null : _sendCode,
        child: Text(
          _resendIn > 0 ? 'Resend code in ${_resendIn}s' : 'Resend code',
        ),
      ),
      SizedBox(height: 24.h),
      RapidButton(
        text: 'Confirm',
        isLoading: _isBusy,
        onPressed: _codeController.text.length == 6 ? _confirm : null,
      ),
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
