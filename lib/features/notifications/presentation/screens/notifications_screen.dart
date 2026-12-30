import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_svg/svg.dart';
import 'package:rapid_app/core/config/app_assets.dart';
import 'package:rapid_app/core/theme/app_colors.dart';
import 'package:rapid_app/core/widgets/rapid_app_bar.dart';
import 'package:go_router/go_router.dart';
import 'package:rapid_app/core/utils/shared_prefs_helper.dart';
import 'package:rapid_app/features/marketplace/marketplace_navigation.dart';
import 'bloc/notification_bloc.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  @override
  void initState() {
    super.initState();
    // Load notifications when screen opens
    context.read<NotificationBloc>().add(LoadNotifications());
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark ? AppColors.darkScaffoldBg : AppColors.scaffoldBg,
      appBar: RapidAppBar(
        title: 'Notifications',
        actions: [
          TextButton(
            onPressed: () {
              context.read<NotificationBloc>().add(MarkAllAsRead());
            },
            child: Text(
              'Mark all as read',
              style: TextStyle(color: const Color(0xFF007AFF), fontSize: 14.sp),
            ),
          ),
        ],
      ),
      body: BlocBuilder<NotificationBloc, NotificationState>(
        builder: (context, state) {
          if (state is NotificationLoading) {
            return const Center(child: CircularProgressIndicator());
          }
          if (state is NotificationLoaded) {
            final notifications = state.notifications;
            if (notifications.isEmpty) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.notifications_off_outlined,
                        size: 52, color: AppColors.grey600),
                    SizedBox(height: 16.h),
                    Text(
                      'No notifications yet',
                      style: TextStyle(
                        fontSize: 16.sp,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textMediumGrey,
                      ),
                    ),
                  ],
                ),
              );
            }
            return ListView.builder(
              padding: EdgeInsets.all(16.w),
              itemCount: notifications.length,
              itemBuilder: (context, index) {
                final item = notifications[index];
                return GestureDetector(
                  onTap: () {
                    context.read<NotificationBloc>().add(MarkSingleAsRead(item.id));
                    final target = notificationTarget(item.category, item.entityId);
                    if (target == null) return;
                    openNotificationTarget(
                      GoRouter.of(context),
                      context.read<SharedPrefsHelper>(),
                      target,
                    );
                  },
                  child: _notificationCard(context, item),
                )
                    .animate()
                    .fadeIn(duration: 400.ms, delay: (index * 50).ms)
                    .slideY(
                      begin: 0.1,
                      end: 0,
                      duration: 400.ms,
                      delay: (index * 50).ms,
                      curve: Curves.easeOut,
                    );
              },
            );
          }
          return const SizedBox();
        },
      ),
    );
  }

  Widget _notificationCard(BuildContext context, NotificationItem item) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      margin: EdgeInsets.only(bottom: 12.h),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : Colors.white,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(
          color: isDark
              ? AppColors.darkBorder
              : AppColors.borderColor.withValues(alpha: 0.5),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.0 : 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          // ── Card body ──────────────────────────────────────────────
          Padding(
            padding: EdgeInsets.all(16.w),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: EdgeInsets.all(10.w),
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.darkSurface2 : AppColors.offWhite,
                    borderRadius: BorderRadius.circular(12.r),
                  ),
                  child: SvgPicture.asset(_getIcon(item.type)),
                ),
                SizedBox(width: 16.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Right padding reserves space for the dot / bin
                      Padding(
                        padding: EdgeInsets.only(right: 20.w),
                        child: Text(
                          item.title,
                          style: TextStyle(
                            fontSize: 16.sp,
                            fontWeight: FontWeight.w600,
                            color: isDark
                                ? AppColors.darkTextPrimary
                                : AppColors.textDarkGrey,
                          ),
                        ),
                      ),
                      SizedBox(height: 4.h),
                      Text(
                        item.description,
                        style: TextStyle(
                          fontSize: 13.sp,
                          fontWeight: FontWeight.w400,
                          color: isDark ? AppColors.darkTextSub : AppColors.black300,
                        ),
                      ),
                      SizedBox(height: 12.h),
                      Text(
                        item.time,
                        style: TextStyle(
                          fontSize: 13.sp,
                          fontWeight: FontWeight.w400,
                          color: AppColors.greyPrimary,
                        ),
                      ),
                      // Leaves breathing room for the positioned bin
                      SizedBox(height: 28.h),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // ── Grey overlay for READ items (excludes bin) ─────────────
          if (item.isRead)
            Positioned.fill(
              child: IgnorePointer(
                child: Container(
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.darkSurface.withValues(alpha: 0.5)
                        : Colors.white.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(16.r),
                  ),
                ),
              ),
            ),

          // ── Unread dot – top-right ──────────────────────────────────
          if (!item.isRead)
            Positioned(
              top: 16.h,
              right: 16.w,
              child: Container(
                width: 8.w,
                height: 8.w,
                decoration: const BoxDecoration(
                  color: Color(0xFF007AFF),
                  shape: BoxShape.circle,
                ),
              ),
            ),

          // ── Bin – always above overlay, always tappable ─────────────
          Positioned(
            bottom: 16.h,
            right: 16.w,
            child: GestureDetector(
              onTap: () => context.read<NotificationBloc>().add(
                DeleteNotification(item.id),
              ),
              child: SvgPicture.asset(Assets.bin),
            ),
          ),
        ],
      ),
    );
  }

  String _getIcon(NotificationType type) {
    switch (type) {
      case NotificationType.critical:
        return Assets.danger;
      case NotificationType.settings:
        return Assets.settingsBlue;
      case NotificationType.info:
        return Assets.infoCircle;
      case NotificationType.success:
        return Assets.checkCircle;
    }
  }
}
