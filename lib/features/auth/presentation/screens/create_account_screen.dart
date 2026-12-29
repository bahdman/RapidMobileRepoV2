import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:rapid_app/core/theme/app_colors.dart';
import 'package:rapid_app/core/widgets/rapid_auth_animation.dart';
import 'package:rapid_app/core/widgets/rapid_button.dart';
import 'package:rapid_app/core/widgets/rapid_text_field.dart';
import 'package:rapid_app/features/auth/data/models/auth_models.dart';
import 'package:rapid_app/features/auth/presentation/auth_navigation.dart';
import 'package:rapid_app/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:rapid_app/features/auth/presentation/bloc/auth_event.dart';
import 'package:rapid_app/features/auth/presentation/bloc/auth_state.dart';
import 'package:rapid_app/features/auth/presentation/widgets/date_of_birth_field.dart';
import 'package:rapid_app/route_names.dart';

class CreateAccountScreen extends StatefulWidget {
  /// Holds the onboarding token, and the name if one is already known.
  final OnboardingProgress progress;

  const CreateAccountScreen({super.key, required this.progress});

  @override
  State<CreateAccountScreen> createState() => _CreateAccountScreenState();
}

class _CreateAccountScreenState extends State<CreateAccountScreen> {
  late final _firstNameController = TextEditingController(
    text: widget.progress.firstName,
  );
  late final _lastNameController = TextEditingController(
    text: widget.progress.lastName,
  );
  bool _agreedToTerms = false;

  DateTime? _dateOfBirth;

  void _unfocus() {
    FocusScope.of(context).unfocus();
  }

  bool get _isFormComplete =>
      _firstNameController.text.trim().isNotEmpty &&
      _lastNameController.text.trim().isNotEmpty &&
      _dateOfBirth != null &&
      _agreedToTerms;

  @override
  void initState() {
    super.initState();
    _firstNameController.addListener(() => setState(() {}));
    _lastNameController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _firstNameController.dispose();
    _lastNameController.dispose();
    super.dispose();
  }

  void _handleContinue() {
    _unfocus();
    final firstName = _firstNameController.text.trim();
    final lastName = _lastNameController.text.trim();

    context.read<AuthBloc>().add(
      CompleteOnboardingRequested(
        CompleteOnboardingRequest(
          onboardingToken: widget.progress.onboardingToken ?? '',
          firstName: firstName,
          lastName: lastName,
          dob: formatDob(_dateOfBirth!),
          acceptTerms: _agreedToTerms,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: _unfocus,
      child: Scaffold(
        backgroundColor: isDark ? AppColors.darkScaffoldBg : Colors.white,
        appBar: AppBar(
        toolbarHeight: 75.h,
          backgroundColor: isDark ? AppColors.darkScaffoldBg : Colors.white,
          elevation: 0,
          scrolledUnderElevation: 0,
          leadingWidth: 80.w,
          leading: GestureDetector(
            onTap: () => context.pop(),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(width: 8.w),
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
          child: BlocConsumer<AuthBloc, AuthState>(
            listener: (context, state) {
              if (!isVisibleScreen(context)) return;
              if (state is AuthAuthenticated) {
                context.goNamed(AppRoutes.home);
              } else if (state is AuthError) {
                showAuthError(context, state);
              }
            },
            builder: (context, state) {
              return Stack(
                children: [
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 24.w),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(height: 20.h),
                        Text(
                          'Create an account',
                          style: TextStyle(
                            fontSize: 21.sp,
                            fontWeight: FontWeight.w700,
                            color: isDark ? AppColors.darkTextPrimary : Colors.black,
                          ),
                        ),
                        // SizedBox(height: 8.h),
                        // Text(
                        //   'Step 1 of 3: Personal info',
                        //   style: TextStyle(
                        //     fontSize: 14.sp,
                        //     color: AppColors.grey500,
                        //     fontWeight: FontWeight.w400,
                        //   ),
                        // ),
                        SizedBox(height: 28.h),

                        // First Name Field
                        RapidTextField(
                          controller: _firstNameController,
                          hintText: 'First name',
                          backgroundColor: AppColors.primaryTxtFieldBg,
                        ),
                        SizedBox(height: 16.h),

                        // Last Name Field
                        RapidTextField(
                          controller: _lastNameController,
                          hintText: 'Last name',
                          backgroundColor: AppColors.primaryTxtFieldBg,
                        ),
                        SizedBox(height: 24.h),

                        // Date of Birth Pickers
                        DateOfBirthField(
                          value: _dateOfBirth,
                          onChanged: (date) =>
                              setState(() => _dateOfBirth = date),
                        ),
                        SizedBox(height: 40.h),

                        // Terms Checkbox
                        GestureDetector(
                          onTap: () {
                            setState(() {
                              _agreedToTerms = !_agreedToTerms;
                            });
                          },
                          child: Row(
                            children: [
                              SizedBox(
                                width: 24.w,
                                height: 24.w,
                                child: Checkbox(
                                  value: _agreedToTerms,
                                  onChanged: (value) {
                                    setState(() {
                                      _agreedToTerms = value ?? false;
                                    });
                                  },
                                  activeColor: AppColors.primary,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(4.r),
                                  ),
                                  side: BorderSide(
                                    color: isDark ? AppColors.darkBorder : AppColors.grey400,
                                    width: 1.5,
                                  ),
                                ),
                              ),
                              SizedBox(width: 12.w),
                              Expanded(
                                child: RichText(
                                  text: TextSpan(
                                    style: TextStyle(
                                      fontSize: 14.sp,
                                      color: isDark ? AppColors.darkTextSub : AppColors.grey600,
                                    ),
                                    children: [
                                      const TextSpan(text: 'I agree to follow the '),
                                      TextSpan(
                                        text: 'terms of use',
                                        style: TextStyle(color: AppColors.primary),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        const Spacer(),

                        // Continue Button
                        RapidButton(
                          text: 'Continue',
                          onPressed: _isFormComplete ? _handleContinue : null,
                        ),
                        SizedBox(height: 24.h),
                      ],
                    ).animate().fadeIn(duration: 400.ms).slideY(begin: 0.05, end: 0),
                  ),
                  RapidAuthLoadingOverlay(
                    isVisible: state is AuthLoading,
                    message: 'Creating your account...',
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
