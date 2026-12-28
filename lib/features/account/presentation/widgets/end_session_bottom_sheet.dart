import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:rapid_app/core/theme/app_colors.dart';
import 'package:rapid_app/core/widgets/rapid_button.dart';

/// Asks before signing out one device, or all others when [deviceName] is null.
/// Returns true when confirmed.
Future<bool> showEndSessionBottomSheet(
  BuildContext context, {
  String? deviceName,
}) async {
  final confirmed = await showModalBottomSheet<bool>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (context) => _EndSessionBottomSheet(deviceName: deviceName),
  );
  return confirmed ?? false;
}

class _EndSessionBottomSheet extends StatelessWidget {
  final String? deviceName;

  const _EndSessionBottomSheet({this.deviceName});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: EdgeInsets.fromLTRB(24.w, 12.h, 24.w, 40.h),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(32.r)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40.w,
            height: 4.h,
            decoration: BoxDecoration(
              color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10.r),
            ),
          ),
          SizedBox(height: 32.h),
          Text(
            deviceName == null
                ? 'Sign out all other devices?'
                : 'Sign out $deviceName?',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 22.sp,
              fontWeight: FontWeight.w700,
              color: isDark ? AppColors.darkTextPrimary : AppColors.textVeryDarkGrey,
            ),
          ),
          SizedBox(height: 16.h),
          Text(
            deviceName == null
                ? 'You will stay signed in on this device only.'
                : 'Your account will have to be signed in again on that device.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16.sp,
              color: isDark ? AppColors.darkTextSub : AppColors.black300,
            ),
          ),
          SizedBox(height: 40.h),
          RapidButton(
            text: 'Yes, sign out',
            backgroundColor: AppColors.red,
            onPressed: () => Navigator.pop(context, true),
          ),
          SizedBox(height: 12.h),
          RapidButton(
            text: 'Cancel',
            isOutline: true,
            onPressed: () => Navigator.pop(context, false),
          ),
        ],
      ),
    );
  }
}
