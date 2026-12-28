import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:pinput/pinput.dart';

/// Six boxes for a one-time code.
class OtpCodeField extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String>? onChanged;

  const OtpCodeField({super.key, required this.controller, this.onChanged});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: Pinput(
        length: 6,
        controller: controller,
        onChanged: onChanged,
        defaultPinTheme: PinTheme(
          width: 56.w,
          height: 64.h,
          textStyle: TextStyle(fontSize: 24.sp, color: colors.onSurface),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(12.r),
            border: Border.all(color: colors.outline),
          ),
        ),
      ),
    );
  }
}
