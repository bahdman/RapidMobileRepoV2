import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:rapid_app/core/config/app_assets.dart';
import 'package:rapid_app/route_names.dart';
import 'package:rapid_app/core/theme/app_colors.dart';
import 'package:rapid_app/core/theme/app_text_styles.dart';
import 'package:rapid_app/core/widgets/rapid_app_bar.dart';
import 'package:rapid_app/core/utils/shared_prefs_helper.dart';
import 'package:rapid_app/core/services/push_notification_service.dart';
import 'package:rapid_app/core/utils/snackbar_utils.dart';
import 'package:rapid_app/core/theme/theme_cubit.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:rapid_app/features/marketplace/data/models/service_request.dart';
import 'package:rapid_app/features/marketplace/data/models/social.dart';
import 'package:rapid_app/features/marketplace/presentation/common/training_consent.dart';
import 'package:rapid_app/features/marketplace/presentation/widgets/forms.dart';
import 'package:rapid_app/features/marketplace/presentation/widgets/ui.dart' show Muted, errorText;
import 'package:rapid_app/features/marketplace/state/marketplace.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final SharedPrefsHelper _prefsHelper;
  late final PushNotificationService _pushService;

  bool _pushNotifications = true;
  bool _emailAlerts = false;

  /// Null until loaded.
  NotificationPreferences? _choices;
  Map<Actor, bool> _training = {};
  bool _isProvider = false;
  bool _darkMode = false;
  bool _useDeviceTheme = false;
  bool _isProcessingPush = false;

  bool get _hasPassword => !_prefsHelper.isSignedInWithGoogle();

  @override
  void initState() {
    super.initState();
    _prefsHelper = context.read<SharedPrefsHelper>();
    _pushService = context.read<PushNotificationService>();
    _pushNotifications = _prefsHelper.areNotificationsEnabled();
    final currentThemeMode = context.read<ThemeCubit>().state;
    _useDeviceTheme = currentThemeMode == ThemeMode.system;
    _darkMode = currentThemeMode == ThemeMode.dark;
    _syncNotificationSettings();
    _loadChoices();
  }

  Future<void> _loadChoices() async {
    final market = context.read<Marketplace>();
    try {
      final choices = await market.preferences.notifications();
      if (mounted) setState(() => _choices = choices);
    } catch (e) {
      debugPrint('Error loading notification choices: ${e.runtimeType}');
    }
    try {
      final training = {
        for (final actor in Actor.values)
          actor: (await market.preferences.consent(actor))?.granted ?? false,
      };
      if (!market.provider.state.isLoaded) await market.provider.load();
      if (!mounted) return;
      setState(() {
        _training = training;
        _isProvider = market.provider.state.profile != null;
      });
    } catch (e) {
      debugPrint('Error loading training consent: ${e.runtimeType}');
    }
  }

  Future<void> _changeChoice(String field, bool value) async {
    try {
      final choices = await context
          .read<Marketplace>()
          .preferences
          .updateNotifications({field: value});
      if (mounted) setState(() => _choices = choices);
    } catch (e) {
      showGlobalSnackBar(errorText(e), isError: true);
    }
  }

  Future<void> _changeTraining(Actor actor, bool value) async {
    final preferences = context.read<Marketplace>().preferences;
    final sure = await confirm(
      context,
      title: value ? consentTitle : 'Stop using my information?',
      text: value ? consentText : consentWithdrawalText,
      yes: value ? 'I agree' : 'Stop',
    );
    if (!sure) return;
    try {
      await preferences.setConsent(actor, value);
      if (mounted) setState(() => _training = {..._training, actor: value});
    } catch (e) {
      showGlobalSnackBar(errorText(e), isError: true);
    }
  }

  Widget _choiceRow(
    String title,
    String subtitle,
    String field,
    bool? value, {
    bool showDivider = true,
  }) => _buildSwitchRow(
    title: title,
    subtitle: subtitle,
    value: value ?? false,
    enabled: value != null,
    onChanged: (val) => _changeChoice(field, val),
    showDivider: showDivider,
  );

  Widget _trainingRow(
    Actor actor,
    String subtitle, {
    bool showDivider = true,
  }) => _buildSwitchRow(
    title: consentTitle,
    subtitle: subtitle,
    value: _training[actor] ?? false,
    enabled: _training.containsKey(actor),
    onChanged: (val) => _changeTraining(actor, val),
    showDivider: showDivider,
  );

  Future<void> _syncNotificationSettings() async {
    try {
      final settings = await FirebaseMessaging.instance.getNotificationSettings();
      final isGranted = settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional;
      final localEnabled = _prefsHelper.areNotificationsEnabled();

      if (mounted) {
        setState(() {
          _pushNotifications = localEnabled && isGranted;
        });
      }

      // If the local preference was enabled but system permissions are denied, disable it locally
      if (localEnabled && !isGranted) {
        await _prefsHelper.setNotificationsEnabled(false);
      }
    } catch (e) {
      debugPrint('Error syncing notification settings: $e');
    }
  }

  Future<void> _handlePushNotificationToggle(bool value) async {
    if (_isProcessingPush) return;
    setState(() {
      _isProcessingPush = true;
    });

    try {
      if (value) {
        await _pushService.registerDevice();
        final isEnabled = _prefsHelper.areNotificationsEnabled();
        setState(() {
          _pushNotifications = isEnabled;
        });
        if (isEnabled) {
          showGlobalSnackBar('Push notifications enabled!');
        } else {
          showGlobalSnackBar('Notification permission is required to enable this feature.', isError: true);
        }
      } else {
        await _pushService.deactivateDevice();
        await _prefsHelper.setNotificationsEnabled(false);
        setState(() {
          _pushNotifications = false;
        });
        showGlobalSnackBar('Push notifications disabled.');
      }
    } catch (e) {
      showGlobalSnackBar('Failed to update push notification settings.', isError: true);
    } finally {
      setState(() {
        _isProcessingPush = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_useDeviceTheme) {
      _darkMode = Theme.of(context).brightness == Brightness.dark;
    }
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: const RapidAppBar(title: 'Settings'),
      body: SingleChildScrollView(
        padding: EdgeInsets.symmetric(horizontal: 24.w, vertical: 24.h),
        child: Column(
          children: [
            // Notifications Section
            _buildSectionHeader(
              icon: Assets.settingsNotification,
              title: 'NOTIFICATIONS',
            ),
            _buildSettingsGroup([
              _buildSwitchRow(
                title: 'Push Notifications',
                subtitle: 'Scan alerts & reminders',
                value: _pushNotifications,
                onChanged: _isProcessingPush ? (val) {} : _handlePushNotificationToggle,
              ),
              _buildSwitchRow(
                title: 'Email Alerts',
                subtitle: 'Weekly vehicle reports',
                value: _emailAlerts,
                onChanged: (val) => setState(() => _emailAlerts = val),
              ),
              _choiceRow(
                'Vehicle check reminders',
                'Your scheduled scans',
                'remindersPush',
                _choices?.reminders,
              ),
              _choiceRow(
                'Chat messages',
                'From the other person on a job',
                'chatPush',
                _choices?.chat,
              ),
              _choiceRow(
                'Questions about past repairs',
                'How a repair or a code turned out',
                'followUpPush',
                _choices?.followUps,
                showDivider: false,
              ),
            ]),
            Padding(
              padding: EdgeInsets.fromLTRB(16.w, 10.h, 16.w, 0),
              child: const Muted(
                'Notifications about your jobs are always on, because someone '
                'may be waiting for you.',
              ),
            ),

            SizedBox(height: 32.h),

            // Privacy Section
            _buildSectionHeader(icon: Assets.settingsPrivacy, title: 'PRIVACY'),
            _buildSettingsGroup([
              _trainingRow(
                Actor.customer,
                'Use my vehicle and repair information to train RAPID',
              ),
              if (_isProvider)
                _trainingRow(
                  Actor.provider,
                  'Use the repairs I report to train RAPID',
                ),
              _buildLinkRow(
                title: 'Blocked people',
                onTap: () => context.pushNamed(AppRoutes.blockedPeople),
              ),
              _buildLinkRow(
                title: 'My reports',
                onTap: () => context.pushNamed(AppRoutes.myReports),
                showDivider: false,
              ),
            ]),
            Padding(
              padding: EdgeInsets.fromLTRB(16.w, 10.h, 16.w, 0),
              child: const Muted('When you switch training off: '
                  '$consentWithdrawalText'),
            ),

            SizedBox(height: 32.h),

            // Security Section. Google users have no password to change.
            _buildSectionHeader(icon: Assets.settingsPrivacy, title: 'SECURITY'),
            _buildSettingsGroup([
              if (_hasPassword)
                _buildLinkRow(
                  title: 'Change password',
                  onTap: () => context.pushNamed(AppRoutes.changePassword),
                ),
              _buildLinkRow(
                title: 'Devices & sessions',
                onTap: () => context.pushNamed(AppRoutes.sessions),
                showDivider: false,
              ),
            ]),

            SizedBox(height: 32.h),

            // Appearance Section
            _buildSectionHeader(
              icon: Assets.settingsAppearance,
              title: 'APPEARANCE',
            ),
            _buildSettingsGroup([
              _buildSwitchRow(
                title: 'Use Device Theme',
                subtitle: 'Use system theme settings',
                value: _useDeviceTheme,
                onChanged: (val) {
                  setState(() {
                    _useDeviceTheme = val;
                    if (val) {
                      context.read<ThemeCubit>().setThemeMode(ThemeMode.system);
                    } else {
                      final manualMode = _darkMode ? ThemeMode.dark : ThemeMode.light;
                      context.read<ThemeCubit>().setThemeMode(manualMode);
                    }
                  });
                },
                showDivider: true,
              ),
              _buildSwitchRow(
                title: 'Dark Mode',
                subtitle: _useDeviceTheme ? 'Managed by device theme' : 'Switch to dark theme',
                value: _darkMode,
                onChanged: _useDeviceTheme
                    ? null
                    : (val) {
                        setState(() => _darkMode = val);
                        context.read<ThemeCubit>().setThemeMode(val ? ThemeMode.dark : ThemeMode.light);
                      },
                showDivider: false,
                enabled: !_useDeviceTheme,
              ),
            ]),

            SizedBox(height: 32.h),

            // Footer Links
            _buildSettingsGroup([
              _buildLinkRow(title: 'Terms of Service', onTap: () {}),
              _buildLinkRow(title: 'Privacy Policy', onTap: () {}),
              _buildLinkRow(
                title: 'App Version 1.0.0',
                onTap: () {},
                showDivider: false,
              ),
            ]),

            SizedBox(height: 48.h),

            Text('Rapid V1.2', style: AppTextStyles.rapidVersion),
            SizedBox(height: 24.h),
          ],
        ).animate().fadeIn(duration: 400.ms).slideY(begin: 0.05, end: 0),
      ),
    );
  }

  Widget _buildSectionHeader({required String icon, required String title}) {
    return Padding(
      padding: EdgeInsets.only(bottom: 12.h),
      child: Row(
        children: [
          SvgPicture.asset(icon),
          SizedBox(width: 12.w),
          Text(
            title,
            style: TextStyle(
              fontSize: 12.sp,
              fontWeight: FontWeight.w600,
              color: AppColors.grey600,
              letterSpacing: 1.2,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSettingsGroup(List<Widget> children) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : Colors.white,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(color: isDark ? AppColors.darkBorder : AppColors.grey200.withValues(alpha: 0.5)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.0 : 0.02),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(children: children),
    );
  }

  Widget _buildSwitchRow({
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool>? onChanged,
    bool showDivider = true,
    bool enabled = true,
  }) {
    final titleColor = enabled
        ? Theme.of(context).colorScheme.onSurface
        : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.38);
    final subColor = enabled
        ? Theme.of(context).colorScheme.onSurfaceVariant
        : Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.38);
    final dividerColor = Theme.of(context).colorScheme.outline.withValues(alpha: 0.5);
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 16.h),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 16.sp,
                        fontWeight: FontWeight.w500,
                        color: titleColor,
                      ),
                    ),
                    SizedBox(height: 2.h),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 13.sp,
                        color: subColor,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
              Transform.scale(
                scale: 0.9,
                child: CupertinoSwitch(
                  value: value,
                  onChanged: enabled ? onChanged : null,
                  activeTrackColor: AppColors.primary,
                ),
              ),
            ],
          ),
        ),
        if (showDivider)
          Divider(color: dividerColor, height: 1),
      ],
    );
  }

  Widget _buildLinkRow({
    required String title,
    required VoidCallback onTap,
    bool showDivider = true,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16.r),
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 20.h),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 15.sp,
                      fontWeight: FontWeight.w500,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (showDivider)
            Divider(
              color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.5),
              height: 1,
            ),
        ],
      ),
    );
  }
}
