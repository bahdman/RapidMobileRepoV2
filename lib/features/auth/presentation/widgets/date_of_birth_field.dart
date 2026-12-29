import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:rapid_app/core/config/app_assets.dart';
import 'package:rapid_app/core/theme/app_colors.dart';
import 'package:rapid_app/core/widgets/rapid_button.dart';
import 'package:rapid_app/core/widgets/rapid_date_picker.dart';

/// Shows the date of birth as month, day and year, and opens a picker when
/// tapped. The backend checks the age.
class DateOfBirthField extends StatelessWidget {
  final DateTime? value;
  final ValueChanged<DateTime> onChanged;

  const DateOfBirthField({
    super.key,
    required this.value,
    required this.onChanged,
  });

  void _showDatePicker(BuildContext context) {
    FocusScope.of(context).unfocus();
    final now = DateTime.now();
    final pickerKey = GlobalKey<RapidDatePickerState>();

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xffF7F7F7),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(12.r)),
      ),
      builder: (context) {
        return Container(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).padding.bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Handle bar
              Container(
                margin: EdgeInsets.only(top: 12.h),
                width: 40.w,
                height: 4.h,
                decoration: BoxDecoration(
                  color: AppColors.grey200,
                  borderRadius: BorderRadius.circular(2.r),
                ),
              ),
              SizedBox(height: 8.h),
              RapidDatePicker(
                key: pickerKey,
                initialMonth: value?.month ?? now.month,
                initialDay: value?.day ?? now.day,
                initialYear: value?.year ?? (now.year - 18),
                maxYear: now.year,
              ),
              Padding(
                padding: EdgeInsets.only(left: 24.w, right: 24.w, bottom: 24.h),
                child: RapidButton(
                  text: 'Confirm',
                  onPressed: () {
                    onChanged(pickerKey.currentState!.selectedDate);
                    Navigator.of(context).pop();
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final date = value;
    return Semantics(
      button: true,
      label: 'Date of birth',
      child: GestureDetector(
        onTap: () => _showDatePicker(context),
        child: Row(
          children: [
            _DateChip(date?.month.toString().padLeft(2, '0') ?? 'MM'),
            SizedBox(width: 12.w),
            _DateChip(date?.day.toString().padLeft(2, '0') ?? 'DD'),
            SizedBox(width: 12.w),
            _DateChip(date?.year.toString() ?? 'YYYY'),
          ],
        ),
      ),
    );
  }
}

class _DateChip extends StatelessWidget {
  final String label;

  const _DateChip(this.label);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 18.w, vertical: 10.h),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : AppColors.primaryTxtFieldBg,
        borderRadius: BorderRadius.circular(10.r),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SvgPicture.asset(
            Assets.arrowDown,
            colorFilter: isDark
                ? const ColorFilter.mode(AppColors.darkTextSub, BlendMode.srcIn)
                : null,
          ),
          SizedBox(width: 6.w),
          Text(
            label,
            style: TextStyle(
              fontSize: 19.sp,
              fontWeight: FontWeight.w400,
              color: isDark ? AppColors.darkTextSub : const Color(0xff5F5858),
            ),
          ),
        ],
      ),
    );
  }
}
