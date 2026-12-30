import 'package:rapid_app/core/services/schedule_service.dart';

/// How schedules are written out for the user, in local time.

const List<String> _dayNames = [
  'Sunday',
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
];

const List<String> _monthNames = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// "15 Jan 2027"
String formatDate(DateTime date) =>
    '${date.day} ${_monthNames[date.month - 1]} ${date.year}';

/// "08:05 AM", from minutes after midnight.
String formatTime(int minutes) {
  final hour = minutes ~/ 60;
  final hour12 = hour % 12 == 0 ? 12 : hour % 12;
  return '${hour12.toString().padLeft(2, '0')}:'
      '${(minutes % 60).toString().padLeft(2, '0')} ${hour < 12 ? 'AM' : 'PM'}';
}

/// "Monday, Tuesday and 15 Jan 2027"
String scheduleDays(ScheduleModel schedule) {
  final weekly = schedule.entries
      .where((e) => e.localDate == null)
      .map((e) => e.localWeekly.day)
      .toSet();
  final dates =
      schedule.entries.map((e) => e.localDate).whereType<DateTime>().toList()
        ..sort();
  return _join([
    if (weekly.length == 7)
      'Every day'
    else
      // Monday first
      for (final day in const [1, 2, 3, 4, 5, 6, 0])
        if (weekly.contains(day)) _dayNames[day],
    ...dates.map(formatDate).toSet(),
  ]);
}

/// "08:00 AM", or each time when they differ.
String scheduleTimes(ScheduleModel schedule) {
  final times =
      schedule.entries.map((e) => e.localWeekly.minutes).toSet().toList()
        ..sort();
  return _join(times.map(formatTime).toList());
}

/// One line for each entry, for schedules whose times differ.
List<String> scheduleLines(ScheduleModel schedule) => [
  for (final entry in schedule.entries)
    '${entry.localDate == null ? 'Every ${_dayNames[entry.localWeekly.day]}' : formatDate(entry.localDate!)}'
        ', ${formatTime(entry.localWeekly.minutes)}',
];

String _join(List<String> parts) => parts.length < 2
    ? parts.join()
    : '${parts.sublist(0, parts.length - 1).join(', ')} and ${parts.last}';
