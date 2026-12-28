import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import 'package:rapid_app/core/models/api_error.dart';
import 'package:rapid_app/core/services/session_service.dart';
import 'package:rapid_app/core/theme/app_colors.dart';
import 'package:rapid_app/core/utils/snackbar_utils.dart';
import 'package:rapid_app/core/widgets/rapid_app_bar.dart';
import 'package:rapid_app/core/widgets/rapid_button.dart';
import 'package:rapid_app/features/account/presentation/widgets/end_session_bottom_sheet.dart';

/// Shows where the account is signed in and lets the user end other sessions.
class SessionsScreen extends StatefulWidget {
  const SessionsScreen({super.key});

  @override
  State<SessionsScreen> createState() => _SessionsScreenState();
}

class _SessionsScreenState extends State<SessionsScreen> {
  late final SessionService _service = context.read<SessionService>();

  /// Null until the first load succeeds.
  List<DeviceSession>? _sessions;
  String? _loadError;

  /// Sessions being signed out now.
  final Set<String> _ending = {};
  bool _endingAll = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final sessions = await _service.getSessions();
      sessions.sort(
        (a, b) => (b.lastActiveAt ?? DateTime(0)).compareTo(
          a.lastActiveAt ?? DateTime(0),
        ),
      );
      if (!mounted) return;
      setState(() {
        _sessions = sessions;
        _loadError = null;
      });
    } catch (e) {
      if (!mounted) return;
      final message = ApiError.from(e).message;
      if (_sessions == null) {
        setState(() => _loadError = message);
      } else {
        showGlobalSnackBar(message, isError: true);
      }
    }
  }

  void _retry() {
    setState(() => _loadError = null);
    _load();
  }

  Future<void> _end(DeviceSession session) async {
    final name = session.deviceName ?? 'this unknown device';
    if (!await showEndSessionBottomSheet(context, deviceName: name)) return;
    if (!mounted) return;
    setState(() => _ending.add(session.sessionId));
    try {
      await _service.endSession(session.sessionId);
      showGlobalSnackBar('Device signed out');
      await _load();
    } catch (e) {
      showGlobalSnackBar(ApiError.from(e).message, isError: true);
    } finally {
      if (mounted) setState(() => _ending.remove(session.sessionId));
    }
  }

  Future<void> _endOthers() async {
    if (!await showEndSessionBottomSheet(context)) return;
    if (!mounted) return;
    setState(() => _endingAll = true);
    try {
      await _service.endOtherSessions();
      showGlobalSnackBar('All other devices signed out');
      await _load();
    } catch (e) {
      showGlobalSnackBar(ApiError.from(e).message, isError: true);
    } finally {
      if (mounted) setState(() => _endingAll = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: const RapidAppBar(title: 'Devices & sessions'),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    final sessions = _sessions;
    if (sessions == null) {
      return Center(
        child: _loadError == null
            ? const CircularProgressIndicator()
            : Padding(
                padding: EdgeInsets.symmetric(horizontal: 24.w),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_loadError!, textAlign: TextAlign.center),
                    SizedBox(height: 16.h),
                    RapidButton(text: 'Try again', onPressed: _retry),
                  ],
                ),
              ),
      );
    }

    final others = sessions.where((s) => !s.isCurrent).toList();
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.all(24.w),
        children: [
          _buildHeader('THIS DEVICE'),
          for (final session in sessions.where((s) => s.isCurrent))
            _buildSession(session),
          SizedBox(height: 20.h),
          _buildHeader('OTHER DEVICES'),
          if (others.isEmpty)
            Text(
              "You're not signed in anywhere else.",
              style: TextStyle(fontSize: 14.sp, color: _subColor),
            )
          else ...[
            for (final session in others) _buildSession(session),
            SizedBox(height: 20.h),
            RapidButton(
              text: 'Sign out all other devices',
              isOutline: true,
              textColor: AppColors.red,
              isLoading: _endingAll,
              onPressed: _ending.isEmpty ? _endOthers : null,
            ),
          ],
        ],
      ),
    );
  }

  Color get _subColor => Theme.of(context).colorScheme.onSurfaceVariant;

  Widget _buildHeader(String title) {
    return Padding(
      padding: EdgeInsets.only(bottom: 12.h),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 12.sp,
          fontWeight: FontWeight.w600,
          color: AppColors.grey600,
          letterSpacing: 1.2,
        ),
      ),
    );
  }

  Widget _buildSession(DeviceSession session) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isEnding = _endingAll || _ending.contains(session.sessionId);
    final details = [
      _systemLine(session),
      _signInLine(session),
      session.isCurrent ? 'Active now' : _lastActiveLine(session),
    ];
    return Container(
      margin: EdgeInsets.only(bottom: 12.h),
      padding: EdgeInsets.all(16.w),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : Colors.white,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(
          color: isDark ? AppColors.darkBorder : AppColors.grey200,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  session.deviceName ?? 'Unknown device',
                  style: TextStyle(
                    fontSize: 16.sp,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                for (final line in details)
                  if (line.isNotEmpty)
                    Padding(
                      padding: EdgeInsets.only(top: 4.h),
                      child: Text(
                        line,
                        style: TextStyle(fontSize: 13.sp, color: _subColor),
                      ),
                    ),
              ],
            ),
          ),
          if (!session.isCurrent)
            TextButton(
              onPressed: isEnding ? null : () => _end(session),
              child: isEnding
                  ? SizedBox(
                      width: 18.w,
                      height: 18.w,
                      child: const CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text(
                      'Sign out',
                      style: TextStyle(color: AppColors.red),
                    ),
            ),
        ],
      ),
    );
  }

  /// "Android 15 · Rapid 1.2.0"
  String _systemLine(DeviceSession session) {
    final system = switch (session.platform) {
      0 => 'Android',
      1 => 'iOS',
      _ => null,
    };
    return [
      if (system != null) '$system ${session.osVersion ?? ''}'.trim(),
      if (session.appVersion != null) 'Rapid ${session.appVersion}',
    ].join(' · ');
  }

  /// "Signed in with Google · 12 Dec 2026"
  String _signInLine(DeviceSession session) {
    final method = switch (session.signInMethod) {
      'Google' => 'Signed in with Google',
      'Email' => 'Signed in with email',
      'Otp' => 'Signed in with a code',
      _ => 'Signed in',
    };
    final date = session.signedInAt;
    return date == null
        ? method
        : '$method · ${DateFormat('d MMM yyyy').format(date)}';
  }

  String _lastActiveLine(DeviceSession session) {
    final date = session.lastActiveAt;
    if (date == null) return '';
    final ago = DateTime.now().difference(date);
    String count(int n, String unit) =>
        'Last active $n $unit${n == 1 ? '' : 's'} ago';
    if (ago.inMinutes < 1) return 'Last active just now';
    if (ago.inHours < 1) return count(ago.inMinutes, 'minute');
    if (ago.inDays < 1) return count(ago.inHours, 'hour');
    return count(ago.inDays, 'day');
  }
}
