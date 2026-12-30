import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:rapid_app/core/config/api_config.dart';
import 'package:rapid_app/core/services/api_service.dart';
import 'package:rapid_app/core/services/schedule_service.dart';
import 'package:rapid_app/core/theme/app_theme.dart';
import 'package:rapid_app/core/utils/snackbar_utils.dart';
import 'package:rapid_app/features/account/presentation/schedule_labels.dart';
import 'package:rapid_app/features/account/presentation/screens/schedules_screen.dart';
import 'package:syncfusion_flutter_datepicker/datepicker.dart';

import '../auth/auth_test_helpers.dart';

/// Keeps schedules in memory and answers like the backend.
class _FakeApi implements ApiService {
  final List<Map<String, dynamic>> saved = [];
  final List<Map<String, dynamic>> created = [];
  final List<Map<String, dynamic>> updated = [];
  Object? saveError;
  Completer<void>? saveGate;
  int loads = 0;

  void add(String id, String name, String note, List<ScheduleEntry> entries) =>
      saved.add({
        'id': id,
        'name': name,
        'note': note,
        'createdAt': '2026-12-12T10:00:00Z',
        'entries': [for (final e in entries) e.toJson()],
      });

  Response<dynamic> _ok(Object? data) => Response(
    requestOptions: RequestOptions(path: '/'),
    statusCode: 200,
    data: {'isSuccess': true, 'data': data},
  );

  @override
  Future<Response<dynamic>> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    loads++;
    return _ok([...saved]);
  }

  @override
  Future<Response<dynamic>> post(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    final body = data as Map<String, dynamic>;
    created.add(body);
    await saveGate?.future;
    if (saveError != null) throw saveError!;
    saved.add({...body, 'id': 'new-${created.length}'});
    return _ok(saved.last);
  }

  @override
  Future<Response<dynamic>> put(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    final body = data as Map<String, dynamic>;
    updated.add(body);
    if (saveError != null) throw saveError!;
    final i = saved.indexWhere(
      (s) => path == ApiConfig.updateSchedule(s['id'] as String),
    );
    saved[i] = {...saved[i], ...body};
    return _ok(saved[i]);
  }

  @override
  Future<void> invalidateCache(String pathPattern) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(loadAppFonts);

  final now = DateTime.now();
  final future = DateTime(now.year + 1, 1, 15, 9);

  ScheduleModel model(List<ScheduleEntry> entries, {String note = '[Scan]'}) =>
      ScheduleModel(
        id: 's',
        name: 'n',
        note: note,
        createdAt: '',
        updatedAt: '',
        entries: entries,
      );

  group('times', () {
    test('the day moves with the time, ahead of and behind UTC', () {
      const lagos = Duration(hours: 1);
      const newYork = Duration(hours: -5);
      const india = Duration(hours: 5, minutes: 30);
      // Local to UTC subtracts the offset
      expect(shiftWeekly(1, 30, -lagos), (day: 0, minutes: 23 * 60 + 30));
      expect(shiftWeekly(0, 30, -lagos), (day: 6, minutes: 23 * 60 + 30));
      expect(shiftWeekly(1, 60, -lagos), (day: 1, minutes: 0));
      expect(shiftWeekly(6, 20 * 60, -newYork), (day: 0, minutes: 60));
      expect(shiftWeekly(1, 8 * 60, -india), (day: 1, minutes: 150));

      for (final offset in [lagos, newYork, india]) {
        for (var day = 0; day < 7; day++) {
          for (final minutes in [0, 30, 720, 1439]) {
            final utc = shiftWeekly(day, minutes, -offset);
            expect(shiftWeekly(utc.day, utc.minutes, offset), (
              day: day,
              minutes: minutes,
            ));
          }
        }
      }
    });

    test('entries come back as the user chose them', () {
      for (final (hour, minute) in [(0, 0), (0, 30), (12, 0), (23, 59)]) {
        final weekly = ScheduleEntry.fromJson(
          ScheduleEntry.weekly(day: 1, hour: hour, minute: minute).toJson(),
        );
        expect(weekly.localDate, isNull);
        expect(weekly.localWeekly, (day: 1, minutes: hour * 60 + minute));

        final at = DateTime(2027, 1, 1, hour, minute);
        final once = ScheduleEntry.fromJson(ScheduleEntry.once(at).toJson());
        expect(once.localDate, at);
        expect(once.localWeekly, (day: 5, minutes: hour * 60 + minute));
      }
    });

    test('dates and days are sent in UTC, and only when there is one', () {
      final at = DateTime.utc(2027, 1, 15, 8).toLocal();
      expect(ScheduleEntry.once(at).toJson(), {
        'date': '2027-01-15',
        'day': 5,
        'time': '08:00:00',
      });
      final weekly = ScheduleEntry.weekly(day: 1, hour: 8, minute: 0);
      expect(weekly.toJson().containsKey('date'), isFalse);
    });

    test('labels', () {
      expect(formatTime(0), '12:00 AM');
      expect(formatTime(12 * 60 + 5), '12:05 PM');
      ScheduleEntry on(int day, [int hour = 8]) =>
          ScheduleEntry.weekly(day: day, hour: hour, minute: 0);
      expect(
        scheduleDays(model([on(0), on(2), on(1)])),
        'Monday, Tuesday and Sunday',
      );
      expect(
        scheduleDays(model([for (var d = 0; d < 7; d++) on(d)])),
        'Every day',
      );
      final mixed = model([
        on(1),
        ScheduleEntry.once(DateTime(2027, 1, 15, 9)),
      ]);
      expect(scheduleDays(mixed), 'Monday and 15 Jan 2027');
      expect(scheduleTimes(mixed), '08:00 AM and 09:00 AM');
      expect(scheduleLines(mixed), [
        'Every Monday, 08:00 AM',
        '15 Jan 2027, 09:00 AM',
      ]);
      expect(mixed.fitsForm, isFalse);
      expect(mixed.isPast, isFalse);
      expect(model([on(1), on(2, 9)]).fitsForm, isFalse);
      expect(model([on(1), on(2)]).fitsForm, isTrue);
    });
  });

  Future<void> pump(
    WidgetTester tester,
    _FakeApi api, {
    ThemeMode mode = ThemeMode.light,
  }) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      initialLocation: '/s',
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: Text('account')),
          routes: [
            GoRoute(path: 's', builder: (_, _) => const SchedulesScreen()),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      RepositoryProvider(
        create: (_) => ScheduleService(api),
        child: ScreenUtilInit(
          designSize: const Size(430, 932),
          builder: (_, _) => MaterialApp.router(
            debugShowCheckedModeBanner: false,
            scaffoldMessengerKey: scaffoldMessengerKey,
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: mode,
            routerConfig: router,
          ),
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await settle(tester);
    await tester.tap(finder.hitTestable());
    await settle(tester);
  }

  String fieldText(WidgetTester tester, int index) => tester
      .widget<TextField>(find.byType(TextField).at(index))
      .controller!
      .text;

  Future<void> openEdit(WidgetTester tester, String name) async {
    await tap(tester, find.text(name));
    await tap(tester, find.text('Edit'));
  }

  _FakeApi withWeekly() => _FakeApi()
    ..add('a', 'Morning check', '[Scan]', [
      for (final day in [1, 2])
        ScheduleEntry.weekly(day: day, hour: 0, minute: 30),
    ]);

  testWidgets('a weekly scan is edited, not duplicated', (tester) async {
    final api = withWeekly();
    await pump(tester, api);
    expect(find.text('Monday and Tuesday'), findsOneWidget);
    await tap(tester, find.text('Morning check'));
    expect(find.text('Every Monday and Tuesday'), findsOneWidget);
    expect(find.text('12 Dec 2026'), findsOneWidget);
    await tap(tester, find.text('Edit'));

    expect(find.text('Edit scan schedule'), findsOneWidget);
    expect(fieldText(tester, 1), '12:30 AM');
    // The type cannot change
    await tester.tap(find.text('Repair Sessions'), warnIfMissed: false);
    await settle(tester);
    expect(find.text('Edit scan schedule'), findsOneWidget);

    // The time control opens at the saved time
    await tap(tester, find.byType(TextField).at(1));
    expect(find.text('30'), findsOneWidget);
    await tap(tester, find.byIcon(Icons.keyboard_arrow_up).first);
    expect(fieldText(tester, 1), '01:30 AM');
    await tester.tapAt(const Offset(5, 5));
    await settle(tester);

    await tester.enterText(find.byType(TextField).first, 'Early check');
    await tap(tester, find.text('Wed'));
    await tap(tester, find.text('Save changes'));
    expect(api.created, isEmpty);
    expect(api.updated.single['note'], '[Scan]');
    expect(api.saved, hasLength(1));
    expect(find.text('Early check'), findsOneWidget);
    expect(find.text('Monday, Tuesday and Wednesday'), findsOneWidget);
    expect(find.text('01:30 AM'), findsOneWidget);
  });

  testWidgets('cancel and back clear the form', (tester) async {
    await pump(tester, withWeekly());
    for (final leave in ['cancel', 'back']) {
      await openEdit(tester, 'Morning check');
      if (leave == 'cancel') {
        await tap(tester, find.text('Cancel'));
      } else {
        // Closes the open control first, then the form
        await tap(tester, find.byType(TextField).at(1));
        expect(find.byIcon(Icons.keyboard_arrow_up), findsWidgets);
        await tester.binding.handlePopRoute();
        await settle(tester);
        expect(find.byIcon(Icons.keyboard_arrow_up), findsNothing);
        expect(find.text('Save changes'), findsOneWidget);
        await tester.binding.handlePopRoute();
        await settle(tester);
      }
      await tap(tester, find.text('Create New'));
      expect(find.text('New Scan Schedule'), findsOneWidget);
      expect(fieldText(tester, 0), isEmpty);
      expect(fieldText(tester, 1), isEmpty);
      await tap(tester, find.text('Cancel'));
    }
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('account'), findsOneWidget);
  });

  testWidgets('saving twice creates one; a failure keeps the form', (
    tester,
  ) async {
    final api = _FakeApi()
      ..saveGate = Completer<void>()
      ..saveError = apiError(400, 'SCHEDULE_IN_PAST');
    await pump(tester, api);
    await tap(tester, find.text('Create New'));
    await tester.enterText(find.byType(TextField).first, 'Check');
    await tap(tester, find.byType(TextField).at(1));
    await tap(tester, find.byIcon(Icons.keyboard_arrow_up).first);
    await tester.tapAt(const Offset(5, 5));
    await settle(tester);

    final save = find.text('Save Schedule');
    await tester.ensureVisible(save);
    await settle(tester);
    final position = tester.getCenter(save);
    await tester.tapAt(position);
    await tester.tapAt(position);
    await settle(tester);
    await tester.tapAt(position);
    await settle(tester);
    expect(api.created, hasLength(1));

    api.saveGate!.complete();
    await settle(tester);
    expect(find.text('Choose a future date and time'), findsOneWidget);
    expect(fieldText(tester, 0), 'Check');
    expect(fieldText(tester, 1), '01:00 AM');
  });

  testWidgets('a weekly scan becomes one-time and back', (tester) async {
    final api = withWeekly();
    await pump(tester, api);
    await openEdit(tester, 'Morning check');
    await tap(tester, find.text('One time'));
    expect(find.text('DAYS'), findsNothing);
    await tap(tester, find.text('Save changes'));
    expect(find.text('Please select a date'), findsOneWidget);
    expect(api.updated, isEmpty);

    // Today can be chosen. 12:30 AM today has passed, which is refused.
    await tap(tester, find.byType(TextField).at(1));
    final panel = tester.getRect(find.byType(SfDateRangePicker));
    expect(panel.bottom, lessThan(932));
    // The calendar reports every day at the position of the first cell. The
    // first row is the current week, so today's column is its weekday.
    final row = tester.getCenter(find.text('${now.day}').last).dy;
    await tester.tapAt(
      Offset(panel.left + panel.width * (now.weekday % 7 + 0.5) / 7, row),
    );
    await settle(tester);
    String two(int value) => '$value'.padLeft(2, '0');
    expect(
      fieldText(tester, 1),
      '${two(now.month)}/${two(now.day)}/${two(now.year % 100)}',
    );
    await tap(tester, find.text('Save changes'));
    expect(find.text('Choose a future date and time'), findsOneWidget);
    expect(api.updated, isEmpty);

    await tap(tester, find.text('Cancel'));
    api.saved.single['entries'] = [ScheduleEntry.once(future).toJson()];
    await pump(tester, api);
    await tester.pumpWidget(const SizedBox());
    await pump(tester, api);
    expect(find.text('15 Jan ${future.year}'), findsOneWidget);
    await openEdit(tester, 'Morning check');
    expect(fieldText(tester, 1), '01/15/${'${future.year}'.substring(2)}');
    await tap(tester, find.text('Save changes'));
    expect(
      (api.updated.last['entries'] as List).single,
      ScheduleEntry.once(future).toJson(),
    );

    await openEdit(tester, 'Morning check');
    await tap(tester, find.text('Weekly'));
    await tap(tester, find.text('Save changes'));
    final entries = api.updated.last['entries'] as List;
    expect(entries, hasLength(2));
    expect(entries.every((e) => !(e as Map).containsKey('date')), isTrue);
  });

  testWidgets('past and undated repairs ask for a date', (tester) async {
    final note = 'Front only. ${'Bring the old pads. ' * 20}'.trim();
    final api = _FakeApi()
      ..add('p', 'Brake pads', '[Repair] $note', [
        ScheduleEntry.once(DateTime(2026, 1, 15, 9)),
      ])
      ..add('w', 'Oil', '[Repair]', [
        ScheduleEntry.weekly(day: 5, hour: 9, minute: 0),
      ]);
    await pump(tester, api);
    await tap(tester, find.text('Repair Sessions'));
    expect(find.text('Past'), findsOneWidget);
    expect(find.text('Friday · Date not saved'), findsOneWidget);

    await tap(tester, find.text('Brake pads'));
    expect(find.text('15 Jan 2026 (past)'), findsOneWidget);
    expect(find.text(note), findsNWidgets(2));
    await tap(tester, find.text('Edit'));
    expect(find.text('Edit repair reminder'), findsOneWidget);
    expect(fieldText(tester, 1), isEmpty);
    expect(fieldText(tester, 2), '09:00 AM');
    expect(fieldText(tester, 3), note);
    await tap(tester, find.text('Cancel'));

    await tap(tester, find.text('Oil'));
    expect(find.textContaining('reminded every Friday'), findsOneWidget);
    await tap(tester, find.text('Edit'));
    await tap(tester, find.text('Save changes'));
    expect(find.text('Save changes'), findsOneWidget);
    expect(api.updated, isEmpty);
  });

  testWidgets('a schedule deleted elsewhere closes the form', (tester) async {
    final api = withWeekly()..saveError = apiError(404, '');
    await pump(tester, api);
    await openEdit(tester, 'Morning check');
    api.saved.clear();
    await tap(tester, find.text('Save changes'));
    expect(find.text('This schedule no longer exists.'), findsOneWidget);
    expect(find.text('Create New'), findsOneWidget);
    expect(find.text('Morning check'), findsNothing);
  });

  testWidgets('a schedule with several times cannot be edited', (tester) async {
    final api = _FakeApi()
      ..add('m', 'Mixed', '[Scan]', [
        ScheduleEntry.weekly(day: 1, hour: 8, minute: 0),
        ScheduleEntry.once(future),
      ]);
    await pump(tester, api);
    await tap(tester, find.text('Mixed'));
    expect(find.textContaining('Every Monday, 08:00 AM'), findsOneWidget);
    expect(find.text('Edit'), findsNothing);
    expect(find.text('Delete'), findsOneWidget);
  });
}
