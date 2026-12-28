import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:pinput/pinput.dart';
import 'package:rapid_app/core/theme/app_colors.dart';
import 'package:rapid_app/core/widgets/rapid_button.dart';
import 'package:rapid_app/core/widgets/rapid_auth_animation.dart';
import 'package:rapid_app/route_names.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rapid_app/features/auth/presentation/auth_constants.dart';
import 'package:rapid_app/features/auth/presentation/auth_navigation.dart';
import 'package:rapid_app/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:rapid_app/features/auth/presentation/bloc/auth_event.dart';
import 'package:rapid_app/features/auth/presentation/bloc/auth_state.dart';
import 'package:rapid_app/features/auth/data/models/auth_models.dart';
import 'package:rapid_app/core/utils/snackbar_utils.dart';

class PhoneOtpScreen extends StatefulWidget {
  final String challengeId;
  final String contact;

  const PhoneOtpScreen({
    super.key,
    required this.challengeId,
    required this.contact,
  });

  @override
  State<PhoneOtpScreen> createState() => _PhoneOtpScreenState();
}

class _PhoneOtpScreenState extends State<PhoneOtpScreen> {
  final TextEditingController _pinController = TextEditingController();
  final FocusNode _pinFocusNode = FocusNode();
  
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

  void _unfocus() {
    FocusScope.of(context).unfocus();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pinController.dispose();
    _pinFocusNode.dispose();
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

    return GestureDetector(
      onTap: _unfocus,
      child: Scaffold(
        backgroundColor: isDark ? AppColors.darkScaffoldBg : Colors.white,
        appBar: AppBar(
        toolbarHeight: 75.h,
          backgroundColor: isDark ? AppColors.darkScaffoldBg : Colors.white,
          elevation: 0,
          leading: IconButton(
            icon: Icon(Icons.arrow_back, color: isDark ? AppColors.darkTextPrimary : Colors.black, size: 24.w),
            onPressed: () => context.pop(),
          ),
        ),
        body: SafeArea(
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
                 _startTimer();
              } else if (state is AuthError) {
                 showGlobalSnackBar(state.message, isError: true);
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
                      SizedBox(height: 16.h),
                      Text(
                        'Enter the code',
                        style: TextStyle(
                          fontSize: 21.sp,
                          fontWeight: FontWeight.bold,
                          color: isDark ? AppColors.darkTextPrimary : Colors.black,
                        ),
                      ),
                      SizedBox(height: 32.h),

                      // Pinput for 4 digit OTP
                      Center(
                        child: Pinput(
                          length: 6,
                          controller: _pinController,
                          focusNode: _pinFocusNode,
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
                      SizedBox(height: 32.h),

                      // Resend Code
                      GestureDetector(
                        onTap: _countdownSeconds > 0
                            ? null
                            : () {
                                context.read<AuthBloc>().add(
                                  RequestOtpRequested(RequestOtpRequest(
                                    contact: widget.contact,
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

                      // Continue Button
                      if (_isCodeComplete)
                        RapidButton(
                          text: 'Continue',
                          isLoading: state is AuthLoading,
                          onPressed: () {
                            context.read<AuthBloc>().add(
                              VerifyOtpRequested(VerifyOtpRequest(
                                challengeId: _challengeId,
                                otp: _pinController.text,
                              )),
                            );
                          },
                        ),
                    ],
                  ).animate().fadeIn(duration: 400.ms).slideY(begin: 0.05, end: 0),
                ),
                  ),
                  RapidAuthLoadingOverlay(
                    isVisible: state is AuthLoading,
                    message: 'Verifying code...',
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
