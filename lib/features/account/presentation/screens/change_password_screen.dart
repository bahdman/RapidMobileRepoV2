import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:rapid_app/core/models/api_error.dart';
import 'package:rapid_app/core/services/user_service.dart';
import 'package:rapid_app/core/theme/app_colors.dart';
import 'package:rapid_app/core/utils/snackbar_utils.dart';
import 'package:rapid_app/core/utils/validators.dart';
import 'package:rapid_app/core/widgets/rapid_app_bar.dart';
import 'package:rapid_app/core/widgets/rapid_button.dart';
import 'package:rapid_app/core/widgets/rapid_text_field.dart';

/// Changes the password of a signed-in user, who stays signed in here. Not for
/// Google users, who have no password.
class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _currentController = TextEditingController();
  final _newController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _isSaving = false;

  @override
  void dispose() {
    _currentController.dispose();
    _newController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  String? _validate() {
    if (_currentController.text.isEmpty) return 'Enter your current password';
    final error = validateNewPassword(
      _newController.text,
      _confirmController.text,
    );
    if (error != null) return error;
    if (_newController.text == _currentController.text) {
      return 'Choose a password you are not using now';
    }
    return null;
  }

  Future<void> _save() async {
    final error = _validate();
    if (error != null) {
      showGlobalSnackBar(error, isError: true);
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() => _isSaving = true);
    try {
      await context.read<UserService>().changePassword(
        currentPassword: _currentController.text,
        newPassword: _newController.text,
        confirmPassword: _confirmController.text,
      );
      showGlobalSnackBar('Password changed');
      if (mounted) context.pop();
    } catch (e) {
      final apiError = ApiError.from(e);
      showGlobalSnackBar(
        apiError.code == ApiErrorCode.invalidCredentials
            ? 'Your current password is wrong.'
            : apiError.message,
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: const RapidAppBar(title: 'Change password'),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(24.w),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _field(_currentController, 'Current password'),
            SizedBox(height: 8.h),
            _hint(
              'Forgot it? Sign out, then tap "Forgot password?" when you log in.',
            ),
            SizedBox(height: 24.h),
            _field(_newController, 'New password'),
            SizedBox(height: 8.h),
            _hint(newPasswordHint),
            SizedBox(height: 16.h),
            _field(_confirmController, 'Re-type your new password'),
            SizedBox(height: 32.h),
            RapidButton(
              text: 'Save password',
              isLoading: _isSaving,
              onPressed: _save,
            ),
          ],
        ),
      ),
    );
  }

  Widget _field(TextEditingController controller, String hint) {
    return RapidTextField(
      controller: controller,
      hintText: hint,
      obscureText: true,
      backgroundColor: AppColors.primaryTxtFieldBg,
    );
  }

  Widget _hint(String text) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 13.sp,
        height: 1.4,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
  }
}
