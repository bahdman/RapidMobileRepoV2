import 'package:flutter/foundation.dart';
import 'package:rapid_app/core/config/api_config.dart';
import 'package:rapid_app/core/models/api_error.dart';
import 'package:rapid_app/core/services/api_service.dart';
import 'package:rapid_app/core/services/cache_service.dart';

const int _minutesPerDay = 24 * 60;

/// Moves a weekly time by [offset], wrapping around the week. Days are numbered
/// from Sunday = 0. Moving the day with the time matters near midnight: Monday
/// 00:30 in Lagos is Sunday 23:30 in UTC.
({int day, int minutes}) shiftWeekly(int day, int minutes, Duration offset) {
  final total =
      (day * _minutesPerDay + minutes + offset.inMinutes) %
      (7 * _minutesPerDay);
  return (day: total ~/ _minutesPerDay, minutes: total % _minutesPerDay);
}

/// One time of a schedule. The fields are in UTC, as the backend stores them.
/// Use [ScheduleEntry.weekly] and [ScheduleEntry.once] to create one from the
/// user's local time, and [localWeekly] and [localDate] to show it.
class ScheduleEntry {
  final String id;

  /// Sunday = 0 to Saturday = 6.
  final int day;

  /// `HH:mm:ss`.
  final String time;

  /// `YYYY-MM-DD` when it happens once, null when it repeats every week.
  final String? date;

  ScheduleEntry({
    required this.id,
    required this.day,
    required this.time,
    this.date,
  });

  /// Repeats every week on the local [day] and time.
  factory ScheduleEntry.weekly({
    required int day,
    required int hour,
    required int minute,
  }) {
    final utc = shiftWeekly(
      day,
      hour * 60 + minute,
      -DateTime.now().timeZoneOffset,
    );
    return ScheduleEntry(
      id: '',
      day: utc.day,
      time: '${_two(utc.minutes ~/ 60)}:${_two(utc.minutes % 60)}:00',
    );
  }

  /// Happens once, at the local time [at].
  factory ScheduleEntry.once(DateTime at) {
    final utc = at.toUtc();
    return ScheduleEntry(
      id: '',
      day: utc.weekday % 7,
      time: '${_two(utc.hour)}:${_two(utc.minute)}:00',
      date: utc.toIso8601String().substring(0, 10),
    );
  }

  factory ScheduleEntry.fromJson(Map<String, dynamic> json) {
    return ScheduleEntry(
      id: json['id'] as String? ?? '',
      day: json['day'] as int? ?? 0,
      time: json['time'] as String? ?? '',
      date: json['date'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {'date': ?date, 'day': day, 'time': time};

  static String _two(int value) => value.toString().padLeft(2, '0');

  /// Minutes after midnight in UTC. The backend may also send a full date and
  /// time, of which only the time counts.
  int get _utcMinutes {
    if (time.contains('T')) {
      final parsed = DateTime.tryParse(time);
      if (parsed != null) return parsed.hour * 60 + parsed.minute;
    }
    final parts = time.split(':');
    final hour = int.tryParse(parts.first) ?? 0;
    final minute = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
    return hour * 60 + minute;
  }

  /// When a one-time entry happens, in local time. Null for weekly entries.
  DateTime? get localDate {
    final parsed = date == null ? null : DateTime.tryParse(date!);
    if (parsed == null) return null;
    return DateTime.utc(
      parsed.year,
      parsed.month,
      parsed.day,
      0,
      _utcMinutes,
    ).toLocal();
  }

  /// The weekday and minutes after midnight in local time.
  ({int day, int minutes}) get localWeekly {
    final once = localDate;
    if (once != null) {
      return (day: once.weekday % 7, minutes: once.hour * 60 + once.minute);
    }
    return shiftWeekly(day, _utcMinutes, DateTime.now().timeZoneOffset);
  }
}

class ScheduleModel {
  static const _scanTag = '[Scan]';
  static const _repairTag = '[Repair]';

  final String id;
  final String name;
  final String note;
  final String createdAt;
  final String updatedAt;
  final List<ScheduleEntry> entries;

  ScheduleModel({
    required this.id,
    required this.name,
    required this.note,
    required this.createdAt,
    required this.updatedAt,
    required this.entries,
  });

  factory ScheduleModel.fromJson(Map<String, dynamic> json) {
    final entriesList = json['entries'] as List? ?? [];
    return ScheduleModel(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      note: json['note'] as String? ?? '',
      createdAt: json['createdAt'] as String? ?? '',
      updatedAt: json['updatedAt'] as String? ?? '',
      entries: entriesList
          .map((e) => ScheduleEntry.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  /// The backend has one kind of schedule, so the note starts with a tag. The
  /// user never sees it. Anything that is not a scan is treated as a repair.
  static String tagNote({required bool isScan, String text = ''}) =>
      '${isScan ? _scanTag : _repairTag} $text'.trim();

  bool get isScan => note.startsWith(_scanTag);

  /// The note without its tag.
  String get noteText =>
      note.replaceFirst(isScan ? _scanTag : _repairTag, '').trim();

  /// True when it only has dates, so it never repeats.
  bool get isOnce =>
      entries.isNotEmpty && entries.every((e) => e.localDate != null);

  /// True when it will not happen again.
  bool get isPast {
    final now = DateTime.now();
    return isOnce && entries.every((e) => !e.localDate!.isAfter(now));
  }

  /// The form holds one date, or weekdays that share one time. Schedules made
  /// elsewhere can be more complex, and saving them from it would lose times.
  bool get fitsForm {
    if (entries.length <= 1) return true;
    return isScan &&
        entries.every((e) => e.localDate == null) &&
        entries.map((e) => e.localWeekly.minutes).toSet().length == 1;
  }
}

class ScheduleService {
  final ApiService _apiService;

  ScheduleService(this._apiService);

  /// Creates a new schedule.
  Future<ScheduleModel?> createSchedule({
    required String name,
    required String note,
    required List<ScheduleEntry> entries,
  }) async {
    try {
      final response = await _apiService.post(
        ApiConfig.createSchedule,
        data: {
          'name': name,
          'note': note,
          'entries': entries.map((e) => e.toJson()).toList(),
        },
      );
      ensureSuccess(response);

      // Invalidate all schedules cache
      await _apiService.invalidateCache(ApiConfig.getAllSchedules);

      final data = response.data;
      if (data == null) return null;

      if (data is Map<String, dynamic>) {
        if (data.containsKey('data') && data['data'] is Map<String, dynamic>) {
          return ScheduleModel.fromJson(data['data'] as Map<String, dynamic>);
        }
        return ScheduleModel.fromJson(data);
      }
      return null;
    } catch (e) {
      debugPrint('Error creating schedule: $e');
      rethrow;
    }
  }

  /// Gets all schedules.
  Future<List<ScheduleModel>> getAllSchedules({bool refresh = false}) async {
    try {
      final response = await _apiService.get(
        ApiConfig.getAllSchedules,
        options: CacheOptions.build(
          cache: true,
          policy: CachePolicy.memory,
          duration: const Duration(minutes: 15),
          refresh: refresh,
        ),
      );
      final data = response.data;
      if (data == null) return [];

      List<dynamic> listData = [];
      if (data is Map<String, dynamic> && data['data'] is List) {
        listData = data['data'] as List;
      } else if (data is List) {
        listData = data;
      }

      return listData
          .map((e) => ScheduleModel.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('Error getting all schedules: $e');
      rethrow;
    }
  }

  /// Gets a single schedule by id.
  Future<ScheduleModel?> getSchedule(String id, {bool refresh = false}) async {
    try {
      final response = await _apiService.get(
        ApiConfig.getSchedule(id),
        options: CacheOptions.build(
          cache: true,
          policy: CachePolicy.memory,
          duration: const Duration(minutes: 15),
          refresh: refresh,
        ),
      );
      final data = response.data;
      if (data == null) return null;

      if (data is Map<String, dynamic>) {
        if (data.containsKey('data') && data['data'] is Map<String, dynamic>) {
          return ScheduleModel.fromJson(data['data'] as Map<String, dynamic>);
        }
        return ScheduleModel.fromJson(data);
      }
      return null;
    } catch (e) {
      debugPrint('Error getting schedule: $e');
      rethrow;
    }
  }

  /// Updates a schedule by id.
  Future<ScheduleModel?> updateSchedule(
    String id, {
    required String name,
    required String note,
    required List<ScheduleEntry> entries,
  }) async {
    try {
      final response = await _apiService.put(
        ApiConfig.updateSchedule(id),
        data: {
          'name': name,
          'note': note,
          'entries': entries.map((e) => e.toJson()).toList(),
        },
      );
      ensureSuccess(response);

      // Invalidate relevant cache keys
      await _apiService.invalidateCache(ApiConfig.getAllSchedules);
      await _apiService.invalidateCache(ApiConfig.getSchedule(id));

      final data = response.data;
      if (data == null) return null;

      if (data is Map<String, dynamic>) {
        if (data.containsKey('data') && data['data'] is Map<String, dynamic>) {
          return ScheduleModel.fromJson(data['data'] as Map<String, dynamic>);
        }
        return ScheduleModel.fromJson(data);
      }
      return null;
    } catch (e) {
      debugPrint('Error updating schedule: $e');
      rethrow;
    }
  }

  /// Deletes schedules by a list of ids.
  Future<bool> deleteSchedules(List<String> ids) async {
    try {
      final response = await _apiService.delete(
        ApiConfig.deleteSchedules,
        data: {'ids': ids},
      );

      // Invalidate relevant cache keys
      await _apiService.invalidateCache(ApiConfig.getAllSchedules);
      await _apiService.invalidateCache('/api/Schedule/GetSchedule/');

      final data = response.data;
      if (data == null) return false;

      if (data is Map<String, dynamic>) {
        return data['isSuccess'] as bool? ?? false;
      }
      return false;
    } catch (e) {
      debugPrint('Error deleting schedules: $e');
      return false;
    }
  }
}
