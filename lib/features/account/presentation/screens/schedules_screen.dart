import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:syncfusion_flutter_datepicker/datepicker.dart';
import 'package:rapid_app/core/config/app_assets.dart';
import 'package:rapid_app/core/models/api_error.dart';
import 'package:rapid_app/core/theme/app_colors.dart';
import 'package:rapid_app/core/theme/app_text_styles.dart';
import 'package:rapid_app/core/utils/snackbar_utils.dart';
import 'package:rapid_app/core/widgets/rapid_app_bar.dart';
import 'package:rapid_app/core/widgets/rapid_button.dart';
import 'package:rapid_app/core/widgets/rapid_text_field.dart';
import 'package:rapid_app/features/account/presentation/schedule_labels.dart';
import 'package:rapid_app/features/account/presentation/widgets/delete_schedule_bottom_sheet.dart';
import 'package:rapid_app/features/account/presentation/widgets/schedule_details_bottom_sheet.dart';
import 'package:rapid_app/core/services/schedule_service.dart';

/// Shown in this order. Numbered from Sunday = 0, as the backend does.
const Map<String, int> _dayMap = {
  'Mon': 1,
  'Tue': 2,
  'Wed': 3,
  'Thu': 4,
  'Fri': 5,
  'Sat': 6,
  'Sun': 0,
};

/// Preselected for a new scan.
const Set<int> _defaultDays = {1, 2};

class SchedulesScreen extends StatefulWidget {
  const SchedulesScreen({super.key});

  @override
  State<SchedulesScreen> createState() => _SchedulesScreenState();
}

class _SchedulesScreenState extends State<SchedulesScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  /// True while the form is open, for a new schedule or for [_editing].
  bool _isFormOpen = false;

  /// The schedule being changed, or null when creating one.
  ScheduleModel? _editing;
  bool _isSaving = false;

  /// Whether a scan happens once. Repairs always do.
  bool _isOneTimeScan = false;
  final Set<int> _selectedDays = {..._defaultDays};

  final _sessionNameCtrl = TextEditingController();
  final _dateCtrl = TextEditingController();
  final _timeCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();

  final GlobalKey _dateFieldKey = GlobalKey();
  final GlobalKey _timeFieldKey = GlobalKey();

  /// The open date or time control.
  OverlayEntry? _dropdown;

  List<ScheduleModel> _scanSessions = [];
  List<ScheduleModel> _repairSessions = [];
  bool _isLoadingSchedules = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) {
        setState(() {});
      }
    });
    _fetchSchedules();
  }

  @override
  void dispose() {
    _closeDropdown();
    _sessionNameCtrl.dispose();
    _dateCtrl.dispose();
    _timeCtrl.dispose();
    _noteCtrl.dispose();
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _fetchSchedules({bool refresh = false}) async {
    setState(() {
      _isLoadingSchedules = true;
    });
    try {
      final scheduleService = context.read<ScheduleService>();
      final schedules = await scheduleService.getAllSchedules(refresh: refresh);
      if (mounted) {
        setState(() {
          _scanSessions = schedules.where((s) => s.isScan).toList();
          _repairSessions = schedules.where((s) => !s.isScan).toList();
        });
      }
    } catch (e) {
      debugPrint('Error fetching schedules: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingSchedules = false;
        });
      }
    }
  }

  Future<void> _confirmDelete(ScheduleModel schedule) async {
    final confirmed = await showDeleteScheduleBottomSheet(context);
    if (confirmed != true || !mounted) return;
    final deleted = await context.read<ScheduleService>().deleteSchedules([
      schedule.id,
    ]);
    if (!mounted) return;
    showGlobalSnackBar(
      deleted ? 'Schedule deleted successfully!' : 'Failed to delete schedule.',
      isError: !deleted,
    );
    if (deleted) _fetchSchedules();
  }

  Future<void> _openDetails(ScheduleModel schedule) async {
    final action = await showScheduleDetailsBottomSheet(context, schedule);
    if (!mounted) return;
    switch (action) {
      case ScheduleAction.edit:
        _openForm(schedule);
      case ScheduleAction.delete:
        await _confirmDelete(schedule);
      case null:
        break;
    }
  }

  /// Opens the form, filled in from [schedule] when changing one.
  void _openForm([ScheduleModel? schedule]) {
    setState(() {
      _resetForm();
      _isFormOpen = true;
      if (schedule == null) return;

      _editing = schedule;
      _sessionNameCtrl.text = schedule.name;
      if (!schedule.isScan) _noteCtrl.text = schedule.noteText;
      _isOneTimeScan = schedule.isScan && schedule.isOnce;
      if (schedule.entries.isEmpty) return;

      final first = schedule.entries.first;
      _timeCtrl.text = formatTime(first.localWeekly.minutes);
      if (schedule.isOnce) {
        // The backend refuses a date that has passed, so it is left empty and
        // the user has to choose a new one.
        if (!schedule.isPast) _dateCtrl.text = _dateToText(first.localDate!);
      } else if (schedule.isScan) {
        _selectedDays
          ..clear()
          ..addAll(schedule.entries.map((e) => e.localWeekly.day));
      }
    });
  }

  void _closeForm() {
    if (_isSaving) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _resetForm();
      _isFormOpen = false;
    });
  }

  void _resetForm() {
    _closeDropdown();
    _editing = null;
    _isOneTimeScan = false;
    _sessionNameCtrl.clear();
    _dateCtrl.clear();
    _timeCtrl.clear();
    _noteCtrl.clear();
    _selectedDays
      ..clear()
      ..addAll(_defaultDays);
  }

  /// Back closes an open control first, then the form, then the screen.
  void _handleBack() {
    if (_dropdown != null) {
      _closeDropdown();
    } else if (_isFormOpen) {
      _closeForm();
    } else {
      context.pop();
    }
  }

  /// `mm/dd/yy`, as shown in the date field.
  static String _dateToText(DateTime date) =>
      '${date.month.toString().padLeft(2, '0')}/'
      '${date.day.toString().padLeft(2, '0')}/'
      '${date.year.toString().substring(2)}';

  static DateTime? _parseDate(String text) {
    final parts = text.split('/').map(int.tryParse).toList();
    if (parts.length != 3 || parts.contains(null)) return null;
    return DateTime(2000 + parts[2]!, parts[0]!, parts[1]!);
  }

  static TimeOfDay? _parseTime(String text) {
    final match = RegExp(r'^(\d+):(\d+) (AM|PM)$').firstMatch(text);
    if (match == null) return null;
    return TimeOfDay(
      hour: int.parse(match[1]!) % 12 + (match[3] == 'PM' ? 12 : 0),
      minute: int.parse(match[2]!),
    );
  }

  Future<void> _saveSchedule() async {
    if (_isSaving) return;
    final name = _sessionNameCtrl.text.trim();
    if (name.isEmpty) {
      showGlobalSnackBar('Please enter a session name', isError: true);
      return;
    }

    final isScan = _tabController.index == 0;
    final isWeekly = isScan && !_isOneTimeScan;
    final date = _parseDate(_dateCtrl.text);
    if (isWeekly && _selectedDays.isEmpty) {
      showGlobalSnackBar('Please select at least one day', isError: true);
      return;
    }
    if (!isWeekly && date == null) {
      showGlobalSnackBar('Please select a date', isError: true);
      return;
    }
    final time = _parseTime(_timeCtrl.text);
    if (time == null) {
      showGlobalSnackBar('Please select a time', isError: true);
      return;
    }

    final List<ScheduleEntry> entries;
    if (isWeekly) {
      entries = [
        for (final day in _selectedDays)
          ScheduleEntry.weekly(day: day, hour: time.hour, minute: time.minute),
      ];
    } else {
      final at = DateTime(
        date!.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
      if (!at.isAfter(DateTime.now())) {
        showGlobalSnackBar('Choose a future date and time', isError: true);
        return;
      }
      entries = [ScheduleEntry.once(at)];
    }

    final editing = _editing;
    final note = ScheduleModel.tagNote(
      isScan: isScan,
      // Scans have no note field, so any text saved elsewhere is kept
      text: isScan ? editing?.noteText ?? '' : _noteCtrl.text.trim(),
    );

    setState(() => _isSaving = true);
    try {
      final scheduleService = context.read<ScheduleService>();
      if (editing == null) {
        await scheduleService.createSchedule(
          name: name,
          note: note,
          entries: entries,
        );
      } else {
        await scheduleService.updateSchedule(
          editing.id,
          name: name,
          note: note,
          entries: entries,
        );
      }
      if (!mounted) return;
      showGlobalSnackBar(
        editing == null
            ? 'Schedule created successfully!'
            : 'Schedule updated successfully!',
      );
      _isSaving = false;
      _closeForm();
      _fetchSchedules();
    } catch (e) {
      if (!mounted) return;
      final error = ApiError.from(e);
      setState(() => _isSaving = false);
      if (editing != null && error.statusCode == 404) {
        // Deleted on another device, so there is nothing left to save to
        showGlobalSnackBar('This schedule no longer exists.', isError: true);
        _closeForm();
        _fetchSchedules(refresh: true);
      } else {
        showGlobalSnackBar(error.message, isError: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return PopScope(
      canPop: !_isFormOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBack();
      },
      child: Scaffold(
        backgroundColor: isDark
            ? AppColors.darkScaffoldBg
            : AppColors.scaffoldBg,
        appBar: RapidAppBar(title: 'Schedules', onLeadingPressed: _handleBack),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Fixed top: TabBar ──
            Padding(
              padding: EdgeInsets.fromLTRB(24.w, 24.h, 24.w, 0),
              // A saved schedule cannot change type
              child: IgnorePointer(
                ignoring: _editing != null || _isSaving,
                child: Opacity(
                  opacity: _editing != null ? 0.5 : 1,
                  child: Container(
                    padding: EdgeInsets.all(4.w),
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppColors.darkSurface
                          : const Color(0xFFF3F4F6),
                      borderRadius: BorderRadius.circular(100.r),
                    ),
                    child: TabBar(
                      controller: _tabController,
                      indicator: BoxDecoration(
                        color: isDark ? AppColors.darkSurface2 : Colors.white,
                        borderRadius: BorderRadius.circular(100.r),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(
                              alpha: isDark ? 0.0 : 0.07,
                            ),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      indicatorSize: TabBarIndicatorSize.tab,
                      dividerColor: Colors.transparent,
                      labelColor: isDark
                          ? AppColors.darkTextPrimary
                          : Colors.black,
                      splashBorderRadius: BorderRadius.circular(100.r),
                      unselectedLabelColor: AppColors.grey600,
                      labelStyle: TextStyle(
                        fontSize: 14.sp,
                        fontWeight: FontWeight.w600,
                      ),
                      unselectedLabelStyle: TextStyle(
                        fontSize: 14.sp,
                        fontWeight: FontWeight.w500,
                      ),
                      padding: EdgeInsets.zero,
                      tabs: const [
                        Tab(text: 'Scan Sessions'),
                        Tab(text: 'Repair Sessions'),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            if (_isFormOpen)
              Expanded(child: _buildForm())
            else ...[
              Padding(
                padding: EdgeInsets.fromLTRB(24.w, 32.h, 24.w, 24.h),
                child: _buildCreateNewBanner(),
              ),

              // ── Scrollable tab content ──
              Expanded(
                child: _isLoadingSchedules
                    ? const Center(child: CircularProgressIndicator())
                    : TabBarView(
                        controller: _tabController,
                        physics: const NeverScrollableScrollPhysics(),
                        children: [
                          _buildSessionList(_scanSessions),
                          _buildSessionList(_repairSessions),
                        ],
                      ),
              ),

              // ── Footer ──
              Padding(
                padding: EdgeInsets.only(bottom: 32.h, top: 16.h),
                child: Text(
                  'Rapid V1.2',
                  style: AppTextStyles.rapidVersion,
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCreateNewBanner() {
    final isScan = _tabController.index == 0;
    final description = isScan
        ? "Set up scan sessions. We'll remind you when it's time to scan."
        : "Schedule repair & maintenance reminders so you never miss a service appointment.";

    return GestureDetector(
      onTap: _openForm,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        padding: EdgeInsets.all(24.w),
        decoration: BoxDecoration(
          color: AppColors.primary,
          borderRadius: BorderRadius.circular(16.r),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Create New',
                    style: TextStyle(
                      fontSize: 20.sp,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  SizedBox(height: 8.h),
                  // Fade description text when tab switches
                  Text(
                        description,
                        style: TextStyle(
                          fontSize: 13.sp,
                          color: Colors.white.withValues(alpha: 0.9),
                          height: 1.4,
                        ),
                      )
                      .animate(key: ValueKey(isScan))
                      .fadeIn(duration: 300.ms, curve: Curves.easeIn),
                ],
              ),
            ),
            SizedBox(width: 16.w),
            Container(
              padding: EdgeInsets.all(8.w),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.5),
                  width: 1.5.w,
                ),
              ),
              child: Icon(Icons.add, color: Colors.white, size: 24.w),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildForm() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isScan = _tabController.index == 0;
    final isEditing = _editing != null;

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: EdgeInsets.fromLTRB(24.w, 8.h, 24.w, 32.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Form Card
          Container(
            padding: EdgeInsets.all(24.w),
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkSurface : Colors.white,
              borderRadius: BorderRadius.circular(16.r),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  switch ((isScan, isEditing)) {
                    (true, false) => 'New Scan Schedule',
                    (true, true) => 'Edit scan schedule',
                    (false, false) => 'New Repair Reminder',
                    (false, true) => 'Edit repair reminder',
                  },
                  style: TextStyle(
                    fontSize: 16.sp,
                    fontWeight: FontWeight.w700,
                    color: isDark ? AppColors.darkTextPrimary : Colors.black,
                  ),
                ),
                SizedBox(height: 8.h),
                Text(
                  isScan
                      ? "Set up scan sessions for your vehicle. We'll remind you when it's time to scan."
                      : "Schedule repair & maintenance reminders so you never miss a service appointment.",
                  style: TextStyle(
                    fontSize: 13.sp,
                    color: isDark ? AppColors.darkTextSub : AppColors.black300,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),

          SizedBox(height: 32.h),

          _buildFormLabel('SESSION NAME'),
          SizedBox(height: 8.h),
          _buildTextField(
            controller: _sessionNameCtrl,
            hint: 'e.g. Morning Check',
          ),
          SizedBox(height: 24.h),

          if (isScan) ...[
            _buildFormLabel('REPEAT'),
            SizedBox(height: 12.h),
            Wrap(
              spacing: 8.w,
              children: [
                _buildChoice(
                  label: 'Weekly',
                  isSelected: !_isOneTimeScan,
                  onTap: () => setState(() => _isOneTimeScan = false),
                ),
                _buildChoice(
                  label: 'One time',
                  isSelected: _isOneTimeScan,
                  onTap: () => setState(() => _isOneTimeScan = true),
                ),
              ],
            ),
            SizedBox(height: 24.h),
          ],

          if (isScan && !_isOneTimeScan) ...[
            _buildFormLabel('DAYS'),
            SizedBox(height: 12.h),
            _buildDaysSelector(),
          ] else ...[
            _buildFormLabel('DATE'),
            SizedBox(height: 8.h),
            _buildTextField(
              controller: _dateCtrl,
              hint: 'mm/dd/yy',
              icon: Assets.calendar,
              fieldKey: _dateFieldKey,
              readOnly: true,
              onTap: () {
                FocusScope.of(context).unfocus();
                _showDropdown(
                  context,
                  _dateFieldKey,
                  (close) => _DateDropdownUI(
                    onClose: close,
                    initialDate: _parseDate(_dateCtrl.text),
                    onChanged: (val) => _dateCtrl.text = _dateToText(val),
                  ),
                );
              },
            ),
          ],
          SizedBox(height: 24.h),
          _buildFormLabel('TIME'),
          SizedBox(height: 8.h),
          _buildTextField(
            controller: _timeCtrl,
            hint: '08:00 AM',
            icon: Assets.clock,
            fieldKey: _timeFieldKey,
            readOnly: true,
            onTap: () {
              FocusScope.of(context).unfocus();
              _showDropdown(
                context,
                _timeFieldKey,
                (close) => _TimeDropdownUI(
                  onClose: close,
                  initialTime: _parseTime(_timeCtrl.text),
                  onChanged: (val) => _timeCtrl.text = val,
                ),
              );
            },
          ),
          if (!isScan) ...[
            SizedBox(height: 24.h),
            _buildFormLabel('NOTE (OPTIONAL)'),
            SizedBox(height: 8.h),
            _buildTextField(
              controller: _noteCtrl,
              hint: 'e.g. Due every 3 months',
            ),
          ],

          SizedBox(height: 48.h),

          // Save Schedule
          RapidButton(
            text: isEditing ? 'Save changes' : 'Save Schedule',
            fontWeight: FontWeight.w600,
            isLoading: _isSaving,
            onPressed: _saveSchedule,
          ),

          SizedBox(height: 24.h),

          // Cancel
          Center(
            child: GestureDetector(
              onTap: _closeForm,
              child: Text(
                'Cancel',
                style: TextStyle(
                  fontSize: 16.sp,
                  fontWeight: FontWeight.w600,
                  color: isDark
                      ? AppColors.darkTextSub
                      : AppColors.textVeryDarkGrey,
                ),
              ),
            ),
          ),

          SizedBox(height: 40.h),

          Center(child: Text('Rapid V1.2', style: AppTextStyles.rapidVersion)),
        ],
      ),
    );
  }

  Widget _buildFormLabel(String text) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Text(
      text,
      style: TextStyle(
        fontSize: 13.sp,
        fontWeight: FontWeight.w600,
        color: isDark ? AppColors.darkTextSub : AppColors.grey500,
        letterSpacing: 0.5,
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String hint,
    String? icon,
    GlobalKey? fieldKey,
    bool readOnly = false,
    VoidCallback? onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return RapidTextField(
      key: fieldKey,
      controller: controller,
      hintText: hint,
      readOnly: readOnly,
      onTap: onTap,
      backgroundColor: isDark ? AppColors.darkSurface : const Color(0xFFF3F4F6),
      inactiveBorderColor: isDark
          ? AppColors.darkBorder
          : AppColors.borderColor2,
      prefixIcon: icon != null
          ? SvgPicture.asset(
              icon,
              height: 20.w,
              width: 20.w,
              colorFilter: ColorFilter.mode(
                isDark ? AppColors.darkTextSub : AppColors.black300,
                BlendMode.srcIn,
              ),
            )
          : null,
    );
  }

  Widget _buildDaysSelector() {
    return Wrap(
      spacing: 8.w,
      runSpacing: 12.h,
      children: [
        for (final MapEntry(key: label, value: day) in _dayMap.entries)
          _buildChoice(
            label: label,
            isSelected: _selectedDays.contains(day),
            onTap: () => setState(() {
              if (!_selectedDays.remove(day)) _selectedDays.add(day);
            }),
          ),
      ],
    );
  }

  Widget _buildChoice({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      button: true,
      selected: isSelected,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 12.h),
          decoration: BoxDecoration(
            color: isSelected
                ? AppColors.blue
                : (isDark ? AppColors.darkSurface2 : const Color(0xFFF3F4F6)),
            borderRadius: BorderRadius.circular(100.r),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13.sp,
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
              color: isSelected
                  ? Colors.white
                  : (isDark ? AppColors.darkTextPrimary : Colors.black),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSessionList(List<ScheduleModel> items) {
    return ListView.separated(
      padding: EdgeInsets.fromLTRB(24.w, 0, 24.w, 24.h),
      itemCount: items.length,
      separatorBuilder: (_, _) => SizedBox(height: 16.h),
      itemBuilder: (context, index) {
        final item = items[index];
        // Each card fades in with a staggered delay
        return _buildScheduleCard(item).animate().fadeIn(
          duration: 300.ms,
          delay: (60 * index).ms,
          curve: Curves.easeIn,
        );
      },
    );
  }

  Widget _buildScheduleCard(ScheduleModel item) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final days = scheduleDays(item);
    // Repairs saved before dates were kept have only a weekday
    final isDateMissing = !item.isScan && !item.isOnce;
    return GestureDetector(
      onTap: () => _openDetails(item),
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: EdgeInsets.all(20.w),
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkSurface : Colors.white,
          borderRadius: BorderRadius.circular(16.r),
          border: isDark ? Border.all(color: AppColors.darkBorder) : null,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.0 : 0.02),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Flexible(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SvgPicture.asset(Assets.scheduleGrey),
                  SizedBox(width: 16.w),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.name,
                          style: TextStyle(
                            fontSize: 16.sp,
                            fontWeight: FontWeight.w700,
                            color: isDark
                                ? AppColors.darkTextPrimary
                                : Colors.black,
                          ),
                        ),
                        SizedBox(height: 4.h),
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8.w,
                          runSpacing: 4.h,
                          children: [
                            Text(
                              isDateMissing ? '$days · Date not saved' : days,
                              style: TextStyle(
                                fontSize: 13.sp,
                                color: isDark
                                    ? AppColors.darkTextSub
                                    : AppColors.black300,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SvgPicture.asset(
                                  Assets.clock,
                                  colorFilter: isDark
                                      ? const ColorFilter.mode(
                                          AppColors.darkTextSub,
                                          BlendMode.srcIn,
                                        )
                                      : null,
                                ),
                                SizedBox(width: 4.w),
                                Text(
                                  scheduleTimes(item),
                                  style: TextStyle(
                                    fontSize: 13.sp,
                                    color: isDark
                                        ? AppColors.darkTextSub
                                        : AppColors.black300,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                            if (item.isPast)
                              Text(
                                'Past',
                                style: TextStyle(
                                  fontSize: 13.sp,
                                  color: AppColors.red,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                          ],
                        ),
                        if (item.noteText.isNotEmpty) ...[
                          SizedBox(height: 4.h),
                          Text(
                            item.noteText,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.sp,
                              color: isDark
                                  ? AppColors.darkTextSub
                                  : AppColors.black300,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: () => _confirmDelete(item),
              tooltip: 'Delete',
              icon: SvgPicture.asset(Assets.binRed),
            ),
          ],
        ),
      ),
    );
  }

  void _showDropdown(
    BuildContext context,
    GlobalKey fieldKey,
    Widget Function(VoidCallback closeLocal) builder,
  ) {
    if (fieldKey.currentContext == null) return;

    final RenderBox renderBox =
        fieldKey.currentContext!.findRenderObject() as RenderBox;
    final size = renderBox.size;
    final offset = renderBox.localToGlobal(Offset.zero);

    _closeDropdown();
    final overlayEntry = OverlayEntry(
      builder: (context) {
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _closeDropdown,
                child: Container(color: Colors.transparent),
              ),
            ),
            Positioned.fill(
              child: CustomSingleChildLayout(
                delegate: _DropdownLayout(
                  left: offset.dx,
                  top: offset.dy + size.height + 4.h,
                  width: size.width,
                  bottomInset: MediaQuery.paddingOf(context).bottom + 8.h,
                ),
                child: Material(
                  color: Colors.transparent,
                  child: builder(_closeDropdown),
                ),
              ),
            ),
          ],
        );
      },
    );

    _dropdown = overlayEntry;
    Overlay.of(context).insert(overlayEntry);
  }

  void _closeDropdown() {
    _dropdown?.remove();
    _dropdown = null;
  }
}

/// Places a control under its field, moved up when it would not fit on screen.
class _DropdownLayout extends SingleChildLayoutDelegate {
  final double left;
  final double top;
  final double width;
  final double bottomInset;

  const _DropdownLayout({
    required this.left,
    required this.top,
    required this.width,
    required this.bottomInset,
  });

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(
        minWidth: width,
        maxWidth: width,
        maxHeight: constraints.maxHeight,
      );

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final lowest = size.height - bottomInset - childSize.height;
    return Offset(left, top > lowest ? lowest : top);
  }

  @override
  bool shouldRelayout(_DropdownLayout old) =>
      left != old.left ||
      top != old.top ||
      width != old.width ||
      bottomInset != old.bottomInset;
}

class _TimeDropdownUI extends StatefulWidget {
  final VoidCallback onClose;
  final ValueChanged<String> onChanged;
  final TimeOfDay? initialTime;
  const _TimeDropdownUI({
    required this.onClose,
    required this.onChanged,
    this.initialTime,
  });

  @override
  State<_TimeDropdownUI> createState() => _TimeDropdownUIState();
}

class _TimeDropdownUIState extends State<_TimeDropdownUI> {
  late final TimeOfDay _initial =
      widget.initialTime ?? const TimeOfDay(hour: 0, minute: 0);
  late int hour = _initial.hourOfPeriod == 0 ? 12 : _initial.hourOfPeriod;
  late int minute = _initial.minute;
  late bool isAm = _initial.period == DayPeriod.am;

  void _update() {
    widget.onChanged(
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')} ${isAm ? 'AM' : 'PM'}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        width: 180.w,
        padding: EdgeInsets.symmetric(vertical: 16.h, horizontal: 16.w),
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkSurface : AppColors.scaffoldBg,
          borderRadius: BorderRadius.circular(16.r),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.0 : 0.05),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
          border: Border.all(
            color: isDark ? AppColors.darkBorder : AppColors.borderColor2,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _buildSpinner(
              value: hour.toString().padLeft(2, '0'),
              onUp: () {
                setState(() => hour = hour == 12 ? 1 : hour + 1);
                _update();
              },
              onDown: () {
                setState(() => hour = hour == 1 ? 12 : hour - 1);
                _update();
              },
            ),
            Text(
              ":",
              style: TextStyle(
                fontSize: 16.sp,
                fontWeight: FontWeight.w600,
                color: isDark ? AppColors.darkTextPrimary : Colors.black,
              ),
            ),
            _buildSpinner(
              value: minute.toString().padLeft(2, '0'),
              onUp: () {
                setState(() => minute = minute == 59 ? 0 : minute + 1);
                _update();
              },
              onDown: () {
                setState(() => minute = minute == 0 ? 59 : minute - 1);
                _update();
              },
            ),
            SizedBox(width: 8.w),
            _buildSpinner(
              value: isAm ? 'AM' : 'PM',
              onUp: () {
                setState(() => isAm = !isAm);
                _update();
              },
              onDown: () {
                setState(() => isAm = !isAm);
                _update();
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSpinner({
    required String value,
    required VoidCallback onUp,
    required VoidCallback onDown,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: onUp,
          child: Icon(
            Icons.keyboard_arrow_up,
            color: isDark ? AppColors.darkTextSub : AppColors.textVeryDarkGrey,
            size: 24.w,
          ),
        ),
        SizedBox(height: 8.h),
        Text(
          value,
          style: TextStyle(
            fontSize: 16.sp,
            fontWeight: FontWeight.w500,
            color: isDark ? AppColors.darkTextPrimary : Colors.black,
          ),
        ),
        SizedBox(height: 8.h),
        GestureDetector(
          onTap: onDown,
          child: Icon(
            Icons.keyboard_arrow_down,
            color: isDark ? AppColors.darkTextSub : AppColors.textVeryDarkGrey,
            size: 24.w,
          ),
        ),
      ],
    );
  }
}

class _DateDropdownUI extends StatefulWidget {
  final VoidCallback onClose;
  final ValueChanged<DateTime> onChanged;
  final DateTime? initialDate;
  const _DateDropdownUI({
    required this.onClose,
    required this.onChanged,
    this.initialDate,
  });

  @override
  State<_DateDropdownUI> createState() => _DateDropdownUIState();
}

class _DateDropdownUIState extends State<_DateDropdownUI> {
  /// Null until one is chosen. Showing today as chosen would stop the calendar
  /// from reporting a tap on it.
  late DateTime? _selectedDate = widget.initialDate;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return Container(
      height: 340.h,
      padding: EdgeInsets.all(16.w),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : AppColors.scaffoldBg,
        borderRadius: BorderRadius.circular(16.r),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.0 : 0.05),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: SfDateRangePicker(
        onSelectionChanged: (DateRangePickerSelectionChangedArgs args) {
          if (args.value is DateTime) {
            final date = args.value as DateTime;
            setState(() => _selectedDate = date);
            widget.onChanged(date);
            widget.onClose();
          }
        },
        selectionMode: DateRangePickerSelectionMode.single,
        initialSelectedDate: _selectedDate,
        initialDisplayDate: _selectedDate,
        // Days that have passed cannot be tapped
        minDate: today,
        backgroundColor: Colors.transparent,

        headerStyle: DateRangePickerHeaderStyle(
          textStyle: TextStyle(
            fontSize: 16.sp,
            fontWeight: FontWeight.w600,
            color: isDark
                ? AppColors.darkTextPrimary
                : AppColors.textVeryDarkGrey,
          ),
          backgroundColor: Colors.transparent,
          textAlign: TextAlign.center,
        ),
        headerHeight: 50.h,
        navigationDirection: DateRangePickerNavigationDirection.horizontal,
        showNavigationArrow: true,
        monthViewSettings: DateRangePickerMonthViewSettings(
          numberOfWeeksInView: 5,
          dayFormat: 'EE',
          viewHeaderStyle: DateRangePickerViewHeaderStyle(
            textStyle: TextStyle(
              fontSize: 13.sp,
              fontWeight: FontWeight.w500,
              color: isDark ? AppColors.darkTextSub : AppColors.black300,
            ),
          ),
        ),
        selectionColor: Colors.transparent,
        selectionRadius: 0,
        todayHighlightColor: Colors.transparent,
        monthCellStyle: DateRangePickerMonthCellStyle(
          textStyle: TextStyle(
            fontSize: 14.sp,
            fontWeight: FontWeight.w400,
            color: isDark
                ? AppColors.darkTextPrimary
                : AppColors.textVeryDarkGrey,
          ),
          trailingDatesTextStyle: TextStyle(
            fontSize: 14.sp,
            fontWeight: FontWeight.w400,
            color: isDark
                ? AppColors.darkTextSub.withValues(alpha: 0.4)
                : AppColors.grey200,
          ),
          leadingDatesTextStyle: TextStyle(
            fontSize: 14.sp,
            fontWeight: FontWeight.w400,
            color: isDark
                ? AppColors.darkTextSub.withValues(alpha: 0.4)
                : AppColors.grey200,
          ),
        ),
        cellBuilder:
            (BuildContext context, DateRangePickerCellDetails details) {
              final isSelected = DateUtils.isSameDay(
                _selectedDate,
                details.date,
              );

              // A page can span two months, so days are not dimmed by month
              final isAvailable = !details.date.isBefore(today);

              Color textColor;
              if (isSelected) {
                textColor = Colors.white;
              } else if (isAvailable) {
                textColor = isDark
                    ? AppColors.darkTextPrimary
                    : AppColors.textVeryDarkGrey;
              } else {
                textColor = isDark
                    ? AppColors.darkTextSub.withValues(alpha: 0.4)
                    : AppColors.grey200;
              }

              return Container(
                alignment: Alignment.center,
                child: Container(
                  width: 36.w,
                  height: 36.w,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: isSelected
                        ? AppColors.primary
                        : (isDark ? AppColors.darkSurface2 : Colors.white),
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    details.date.day.toString(),
                    style: TextStyle(
                      fontSize: 14.sp,
                      fontWeight: isSelected
                          ? FontWeight.w600
                          : FontWeight.w400,
                      color: textColor,
                    ),
                  ),
                ),
              );
            },
      ),
    );
  }
}
