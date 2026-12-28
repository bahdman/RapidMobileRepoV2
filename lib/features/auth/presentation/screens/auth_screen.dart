import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:rapid_app/features/auth/presentation/auth_navigation.dart';
import 'package:rapid_app/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:rapid_app/features/auth/presentation/bloc/auth_event.dart';
import 'package:rapid_app/features/auth/presentation/bloc/auth_state.dart';
import 'package:rapid_app/core/config/app_assets.dart';
import 'package:rapid_app/core/theme/app_colors.dart';
import 'package:rapid_app/core/widgets/rapid_button.dart';
import 'package:rapid_app/core/widgets/rapid_auth_animation.dart';
import 'package:rapid_app/core/utils/shared_prefs_helper.dart';
import 'package:rapid_app/core/utils/snackbar_utils.dart';
import 'package:rapid_app/core/utils/validators.dart';
import 'package:rapid_app/route_names.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final TextEditingController _emailController = TextEditingController();

  /// True when an account has been used on this device before. Continue then
  /// opens login; otherwise it starts a new sign-up.
  late final bool _hasRegistered;

  @override
  void initState() {
    super.initState();
    _hasRegistered = context.read<SharedPrefsHelper>().hasRegistered();
    context.read<AuthBloc>().add(OnboardingResumeRequested());
  }

  void _unfocus() {
    FocusScope.of(context).unfocus();
  }

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  void _handleContinue() {
    final email = _emailController.text.trim();
    final emailError = validateEmail(email);
    if (emailError != null) {
      showGlobalSnackBar(emailError, isError: true);
      return;
    }

    _unfocus();
    if (_hasRegistered) {
      _openEmailForm(login: true);
    } else {
      context.pushNamed(AppRoutes.createPassword, extra: {'email': email});
    }
  }

  void _openEmailForm({required bool login}) {
    context.pushNamed(
      AppRoutes.login,
      extra: {'email': _emailController.text.trim(), 'startInLogin': login},
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _unfocus,
      child: BlocListener<AuthBloc, AuthState>(
        listener: (context, state) {
          if (!isVisibleScreen(context)) return;
          if (state is AuthError) {
            showAuthError(context, state);
          } else if (state is AuthAuthenticated) {
            context.goNamed(AppRoutes.home);
          } else if (state is AuthOnboardingRequired) {
            openOnboardingStep(context, state.progress);
          }
        },
        child: BlocBuilder<AuthBloc, AuthState>(
          builder: (context, state) {
            final isGoogleLoading = state is AuthLoading;
            final isDark = Theme.of(context).brightness == Brightness.dark;
            return Scaffold(
              backgroundColor: isDark ? AppColors.darkScaffoldBg : Colors.white,
              appBar: AppBar(
                backgroundColor: isDark ? AppColors.darkScaffoldBg : Colors.white,
                elevation: 0,
                scrolledUnderElevation: 0,
              ),
              body: SafeArea(
                child: Stack(
                  children: [
                    SingleChildScrollView(
                      padding: EdgeInsets.symmetric(horizontal: 24.w, vertical: 20.h),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    SizedBox(height: 30.h),
                    Text(
                      'Enter your email',
                      style: TextStyle(
                        fontSize: 24.sp,
                        fontWeight: FontWeight.w700,
                        color: isDark ? AppColors.darkTextPrimary : Colors.black,
                      ),
                    ),
                    SizedBox(height: 24.h),

                    // Email Input Field
                    Container(
                      height: 56.h,
                      decoration: BoxDecoration(
                        color: isDark ? AppColors.darkSurface : AppColors.grey100,
                        borderRadius: BorderRadius.circular(28.r),
                      ),
                      child: Row(
                        children: [
                          SizedBox(width: 20.w),
                          Expanded(
                            child: TextField(
                              controller: _emailController,
                              keyboardType: TextInputType.emailAddress,
                              autofillHints: const [AutofillHints.email],
                              autocorrect: false,
                              textInputAction: TextInputAction.done,
                              onSubmitted: (_) => _handleContinue(),
                              decoration: InputDecoration(
                                filled: false,
                                border: InputBorder.none,
                                hintText: 'some@email.com',
                                hintStyle: TextStyle(
                                  color: isDark ? AppColors.darkTextSub : AppColors.grey400,
                                ),
                                contentPadding: EdgeInsets.only(bottom: 2.h),
                              ),
                              style: TextStyle(
                                fontSize: 16.sp,
                                fontWeight: FontWeight.w500,
                                color: isDark ? AppColors.darkTextPrimary : Colors.black,
                              ),
                            ),
                          ),
                          SizedBox(width: 20.w),
                        ],
                      ),
                    ),
                    SizedBox(height: 16.h),

                    RapidButton(
                      text: 'Continue',
                      onPressed: _handleContinue,
                    ),
                    SizedBox(height: 20.h),

                    // Switch between login and sign-up
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _openEmailForm(login: !_hasRegistered),
                      child: Text.rich(
                        TextSpan(
                          style: TextStyle(
                            fontSize: 14.sp,
                            color: isDark ? AppColors.darkTextSub : AppColors.grey800,
                          ),
                          children: [
                            TextSpan(
                              text: _hasRegistered
                                  ? "Don't have an account? "
                                  : 'Already have an account? ',
                            ),
                            TextSpan(
                              text: _hasRegistered ? 'Sign up' : 'Log in',
                              style: const TextStyle(
                                color: AppColors.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    SizedBox(height: 8.h),
                    TextButton(
                      onPressed: () => context.pushNamed(
                        AppRoutes.resetPassword,
                        extra: _emailController.text.trim(),
                      ),
                      child: Text(
                        'Forgot password?',
                        style: TextStyle(
                          fontSize: 14.sp,
                          color: AppColors.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),

                    SizedBox(height: 16.h),
                    Row(
                      children: [
                        Expanded(
                          child: Divider(color: AppColors.grey200, thickness: 1),
                        ),
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: 16.w),
                          child: Text(
                            'OR',
                            style: TextStyle(
                              fontSize: 14.sp,
                              color: AppColors.grey800,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Divider(color: AppColors.grey200, thickness: 1),
                        ),
                      ],
                    ),
                    SizedBox(height: 32.h),

                    // Sign in with Apple
                    // _buildAuthButton(
                    //   label: 'Sign in with Apple',
                    //   onTap: () {
                    //     //test
                    //     context.pushNamed(AppRoutes.home);
                    //   },
                    //   svgIcon: Assets.apple,
                    // ),
                    // SizedBox(height: 16.h),

                    // Sign in with Google
                    _buildAuthButton(
                      label: 'Sign in with Google',
                      isLoading: isGoogleLoading,
                      onTap: () {
                        context.read<AuthBloc>().add(GoogleSignInRequested());
                      },
                      svgIcon: Assets.google,
                    ),
                    // SizedBox(height: 16.h),

                    // // Sign in with Facebook
                    // _buildAuthButton(
                    //   label: 'Sign in with Facebook',
                    //   onTap: () {},
                    //   svgIcon: Assets.facebook,
                    // ),

                    SizedBox(height: 48.h),

                    // Terms & Conditions
                    RichText(
                      textAlign: TextAlign.center,
                      text: TextSpan(
                        style: TextStyle(
                          fontSize: 12.sp,
                          color: AppColors.grey500,
                          height: 1.5,
                        ),
                        children: const [
                          TextSpan(text: 'By signing up, you agree to our '),
                          TextSpan(
                            text: 'Terms & Conditions',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              decoration: TextDecoration.underline,
                            ),
                          ),
                          TextSpan(text: ',\nacknowledge our '),
                          TextSpan(
                            text: 'Privacy Policy',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              decoration: TextDecoration.underline,
                            ),
                          ),
                          TextSpan(
                            text:
                                ", and confirm that you're\nover 18. We may send promotions related to our services -\nyou can unsubscribe anytime in Communication Settings\nunder your profile.",
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: 32.h),
                  ],
                ).animate().fadeIn(duration: 400.ms).slideY(begin: 0.05, end: 0),
              ),
              RapidAuthLoadingOverlay(
                isVisible: isGoogleLoading,
                message: 'Just a moment...',
              ),
            ],
          ),
        ),
      );
      },
      ),
      ),
    );
  }

  Widget _buildAuthButton({
    required String label,
    required VoidCallback onTap,
    String? svgIcon,
    Color? backgroundColor,
    Color? textColor,
    bool isOutline = true,
    bool isLoading = false,
  }) {
    return RapidButton(
      text: label,
      isLoading: isLoading,
      onPressed: onTap,
      isOutline: isOutline,
      backgroundColor: backgroundColor,
      textColor: textColor,
      isFullWidthLeading: true,
      icon: svgIcon != null ? SvgPicture.asset(svgIcon) : null,
    );
  }
}
