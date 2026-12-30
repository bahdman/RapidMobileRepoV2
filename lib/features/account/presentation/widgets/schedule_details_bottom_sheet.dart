import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:rapid_app/core/services/schedule_service.dart';
import 'package:rapid_app/core/theme/app_colors.dart';
import 'package:rapid_app/core/widgets/rapid_button.dart';
import 'package:rapid_app/features/account/presentation/schedule_labels.dart';

/// What the user chose to do with the schedule.
enum ScheduleAction { edit, delete }

class ScheduleDetailsBottomSheet extends StatelessWidget {
  final ScheduleModel schedule;

  const ScheduleDetailsBottomSheet({super.key, required this.schedule});

  /// Rows of a label and its value.
  List<(String, String)> get _rows {
    final days = scheduleDays(schedule);
    final created = DateTime.tryParse(schedule.createdAt)?.toLocal();
    return [
      if (schedule.entries.isNotEmpty)
        if (!schedule.fitsForm)
          ('WHEN', scheduleLines(schedule).join('\n'))
        else ...[
          if (schedule.isOnce)
            ('DATE', schedule.isPast ? '$days (past)' : days)
          else if (schedule.isScan)
            ('REPEATS', days == 'Every day' ? days : 'Every $days')
          else
            // Saved before dates were kept. The backend repeats it weekly.
            (
              'DATE',
              'Date not saved. You are reminded every $days until you edit it '
                  'and choose a date.',
            ),
          ('TIME', scheduleTimes(schedule)),
        ],
      if (schedule.noteText.isNotEmpty) ('NOTE', schedule.noteText),
      if (created != null) ('CREATED', formatDate(created)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final titleColor = isDark
        ? AppColors.darkTextPrimary
        : AppColors.textVeryDarkGrey;
    final subColor = isDark ? AppColors.darkTextSub : AppColors.black300;
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.85,
      ),
      padding: EdgeInsets.fromLTRB(24.w, 8.h, 24.w, 24.h),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(32.r)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Drag Handle
            Center(
              child: Container(
                width: 40.w,
                height: 4.h,
                margin: EdgeInsets.only(bottom: 12.h),
                decoration: BoxDecoration(
                  color: (isDark ? Colors.white : Colors.black).withValues(
                    alpha: 0.1,
                  ),
                  borderRadius: BorderRadius.circular(10.r),
                ),
              ),
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        schedule.name,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 22.sp,
                          fontWeight: FontWeight.w700,
                          color: titleColor,
                        ),
                      ),
                      SizedBox(height: 4.h),
                      Text(
                        schedule.isScan ? 'Scan session' : 'Repair session',
                        style: TextStyle(fontSize: 14.sp, color: subColor),
                      ),
                    ],
                  ),
                ),
                SizedBox(width: 12.w),
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Container(
                    padding: EdgeInsets.all(10.w),
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppColors.darkSurface2
                          : AppColors.btnGrey.withValues(alpha: 0.5),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.close_rounded,
                      size: 24.w,
                      color: titleColor,
                      semanticLabel: 'Close',
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: 24.h),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    for (final (label, value) in _rows)
                      Padding(
                        padding: EdgeInsets.only(bottom: 16.h),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 96.w,
                              child: Text(
                                label,
                                style: TextStyle(
                                  fontSize: 13.sp,
                                  height: 1.4,
                                  fontWeight: FontWeight.w600,
                                  color: subColor,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                value,
                                style: TextStyle(
                                  fontSize: 15.sp,
                                  height: 1.4,
                                  fontWeight: FontWeight.w500,
                                  color: titleColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
            SizedBox(height: 16.h),
            if (schedule.fitsForm)
              RapidButton(
                text: 'Edit',
                onPressed: () => Navigator.pop(context, ScheduleAction.edit),
              )
            else
              Text(
                "This schedule has several times, so it can't be edited here.",
                style: TextStyle(fontSize: 13.sp, color: subColor),
              ),
            SizedBox(height: 8.h),
            TextButton(
              onPressed: () => Navigator.pop(context, ScheduleAction.delete),
              style: TextButton.styleFrom(
                minimumSize: Size(double.infinity, 48.h),
              ),
              child: Text(
                'Delete',
                style: TextStyle(
                  fontSize: 16.sp,
                  fontWeight: FontWeight.w600,
                  color: AppColors.red,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<ScheduleAction?> showScheduleDetailsBottomSheet(
  BuildContext context,
  ScheduleModel schedule,
) {
  return showModalBottomSheet<ScheduleAction>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => ScheduleDetailsBottomSheet(schedule: schedule),
  );
}
