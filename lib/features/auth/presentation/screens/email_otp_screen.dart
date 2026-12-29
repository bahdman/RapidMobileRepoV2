import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:pinput/pinput.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:rapid_app/core/theme/app_colors.dart';
import 'package:rapid_app/core/widgets/rapid_button.dart';
import 'package:rapid_app/core/widgets/rapid_auth_animation.dart';
import 'package:rapid_app/core/utils/snackbar_utils.dart';
import 'package:rapid_app/route_names.dart';
import 'package:rapid_app/core/models/api_error.dart';
import 'package:rapid_app/features/auth/presentation/auth_constants.dart';
import 'package:rapid_app/features/auth/presentation/auth_navigation.dart';
import 'package:rapid_app/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:rapid_app/features/auth/presentation/bloc/auth_event.dart';
import 'package:rapid_app/features/auth/presentation/bloc/auth_state.dart';
import 'package:rapid_app/features/auth/data/models/auth_models.dart';

class EmailOtpScreen extends StatefulWidget {
  final String challengeId;
  final String contact;

  const EmailOtpScreen({
    super.key,
    required this.challengeId,
    required this.contact,
  });

  @override
  State<EmailOtpScreen> createState() => _EmailOtpScreenState();
}

class _EmailOtpScreenState extends State<EmailOtpScreen> {
  final TextEditingController _pinController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  
  Timer? _timer;
  int _countdownSeconds = otpResendSeconds;
  late String _challengeId;
  bool _isCodeComplete = false;

  @override
  void initState() {
    super.initState();
    _challengeId = widget.challengeId;
    _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    setState(() {
      _countdownSeconds = otpResendSeconds;
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      if (_countdownSeconds > 0) {
        setState(() {
          _countdownSeconds--;
        });
      } else {
        _timer?.cancel();
      }
    });
  }

  void _clearCode() {
    _pinController.clear();
    setState(() => _isCodeComplete = false);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pinController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final defaultPinTheme = PinTheme(
      width: 72.w,
      height: 83.1.h,
      textStyle: TextStyle(
        fontSize: 35.sp,
        fontWeight: FontWeight.w500,
        color: isDark ? AppColors.darkTextPrimary : Colors.black,
      ),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : Colors.white,
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(color: isDark ? AppColors.darkBorder : AppColors.grey200, width: 1),
      ),
    );

    return Scaffold(
      backgroundColor: isDark ? AppColors.darkScaffoldBg : Colors.white,
      appBar: AppBar(
        toolbarHeight: 75.h,
        backgroundColor: isDark ? AppColors.darkScaffoldBg : Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        leadingWidth: 100.w,
        leading: GestureDetector(
          onTap: () => context.pop(),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.arrow_back_ios_new_rounded,
                color: AppColors.primary,
                size: 20.w,
              ),
              SizedBox(width: 4.w),
              Text(
                'Back',
                style: TextStyle(
                  color: AppColors.primary,
                  fontSize: 16.sp,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
      body: SafeArea(
        child: GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          child: BlocConsumer<AuthBloc, AuthState>(
            listener: (context, state) {
              if (!isVisibleScreen(context)) return;
              if (state is AuthOnboardingRequired) {
                openOnboardingStep(context, state.progress);
              } else if (state is AuthAuthenticated) {
                context.goNamed(AppRoutes.home);
              } else if (state is RequestOtpSuccess) {
                showGlobalSnackBar('Verification code resent successfully!');
                setState(() {
                  _challengeId = state.response.challengeId;
                });
                _clearCode();
                _startTimer();
              } else if (state is AuthError) {
                if (state.code == ApiErrorCode.otpExpired ||
                    state.code == ApiErrorCode.otpAttemptsExceeded) {
                  // This code can never work, so leave only the resend option
                  _clearCode();
                }
                showAuthError(context, state);
              }
            },
            builder: (context, state) {
              return Stack(
                children: [
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 24.w),
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(height: 24.h),
                          Text(
                            'Enter the code',
                            style: TextStyle(
                              fontSize: 21.sp,
                              fontWeight: FontWeight.w700,
                              color: isDark ? AppColors.darkTextPrimary : Colors.black,
                            ),
                          ),
                          SizedBox(height: 8.h),
                          Text(
                            widget.contact.isNotEmpty
                                ? 'We sent a 6-digit verification code to ${widget.contact}.'
                                : 'We sent a 6-digit verification code to your email/phone.',
                            style: TextStyle(
                              fontSize: 14.sp,
                              color: isDark ? AppColors.darkTextSub : AppColors.textMediumGrey,
                              height: 1.4,
                            ),
                          ),
                          SizedBox(height: 24.h),
                          
                          // OTP Input Boxes
                          Center(
                            child: Pinput(
                              length: 6,
                              controller: _pinController,
                              focusNode: _focusNode,
                              defaultPinTheme: defaultPinTheme,
                              focusedPinTheme: defaultPinTheme.copyWith(
                                decoration: defaultPinTheme.decoration!.copyWith(
                                  border: Border.all(
                                    color: AppColors.primary,
                                    width: 1.5,
                                  ),
                                  color: isDark ? AppColors.darkSurface : Colors.white,
                                ),
                              ),
                              submittedPinTheme: defaultPinTheme.copyWith(
                                decoration: defaultPinTheme.decoration!.copyWith(
                                  border: Border.all(
                                    color: AppColors.primary,
                                    width: 1.5,
                                  ),
                                  color: isDark ? AppColors.darkSurface : Colors.white,
                                ),
                              ),
                              onChanged: (value) {
                                setState(() {
                                  _isCodeComplete = value.length == 6;
                                });
                              },
                              onCompleted: (pin) {
                                setState(() {
                                  _isCodeComplete = true;
                                });
                              },
                            ),
                          ),
                          SizedBox(height: 24.h),

                          GestureDetector(
                            onTap: _countdownSeconds > 0
                                ? null
                                : () {
                                    context.read<AuthBloc>().add(
                                          RequestOtpRequested(RequestOtpRequest(
                                            contact: widget.contact,
                                            challengeId: _challengeId.isEmpty
                                                ? null
                                                : _challengeId,
                                          )),
                                        );
                                  },
                            child: Text(
                              _countdownSeconds > 0
                                  ? 'Resend code in ${_countdownSeconds}s'
                                  : 'Resend code',
                              style: TextStyle(
                                fontSize: 16.sp,
                                fontWeight: FontWeight.w400,
                                color: _countdownSeconds > 0
                                    ? AppColors.grey500
                                    : AppColors.primary,
                              ),
                            ),
                          ),

                          SizedBox(height: 48.h),

                          // Animated Continue Button
                          if (_isCodeComplete)
                            RapidButton(
                              text: 'Continue',
                              isLoading: state is AuthLoading,
                              onPressed: () {
                                context.read<AuthBloc>().add(
                                      VerifyOtpRequested(
                                        VerifyOtpRequest(
                                          challengeId: _challengeId,
                                          otp: _pinController.text,
                                        ),
                                        email: widget.contact,
                                      ),
                                    );
                              },
                            ),
                          SizedBox(height: 32.h),
                        ],
                      ).animate().fadeIn(duration: 400.ms).slideY(begin: 0.05, end: 0),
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
        ),
      ),
    );
  }
}
