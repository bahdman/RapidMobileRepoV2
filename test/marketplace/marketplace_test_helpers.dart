import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:rapid_app/core/services/api_service.dart';
import 'package:rapid_app/core/services/obd_service.dart';
import 'package:rapid_app/core/theme/app_theme.dart';
import 'package:rapid_app/core/utils/shared_prefs_helper.dart';
import 'package:rapid_app/core/utils/snackbar_utils.dart';
import 'package:rapid_app/features/marketplace/state/marketplace.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef Json = Map<String, dynamic>;

/// A call the app made.
typedef Call = ({String method, String path, Object? body, Json query});

/// Answers by path, without `/api/`. A handler returns `data`, or throws.
class FakeApi implements ApiService {
  final Map<String, Object? Function(Call call)> handlers;
  final List<Call> calls = [];

  FakeApi(this.handlers);

  Future<Response<dynamic>> _answer(
    String method,
    String path,
    Object? body,
    Json? query,
  ) async {
    final call = (
      method: method,
      path: path.replaceFirst('/api/', ''),
      body: body,
      query: query ?? const <String, dynamic>{},
    );
    calls.add(call);
    final handler =
        handlers[call.path] ??
        handlers.entries
            .where((e) => e.key.endsWith('*'))
            .where((e) => call.path.startsWith(e.key.replaceAll('*', '')))
            .firstOrNull
            ?.value;
    await Future<void>.value();
    if (handler == null) throw apiError(404, path: call.path);
    return Response(
      requestOptions: RequestOptions(path: path),
      statusCode: 200,
      data: <String, dynamic>{'isSuccess': true, 'data': handler(call)},
    );
  }

  Call? last(String path) => calls.where((c) => c.path == path).lastOrNull;

  @override
  Future<Response> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) => _answer('GET', path, null, queryParameters);

  @override
  Future<Response> post(String path, {dynamic data, Options? options}) =>
      _answer('POST', path, data, null);

  @override
  Future<Response> put(String path, {dynamic data, Options? options}) =>
      _answer('PUT', path, data, null);

  @override
  Future<Response> delete(String path, {dynamic data, Options? options}) =>
      _answer('DELETE', path, data, null);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

DioException apiError(
  int status, {
  String? code,
  Object? data,
  String path = '/',
}) {
  final options = RequestOptions(path: path);
  return DioException.badResponse(
    statusCode: status,
    requestOptions: options,
    response: Response(
      requestOptions: options,
      statusCode: status,
      data: <String, dynamic>{
        'isSuccess': false,
        'errorCode': code,
        'message': 'backend text',
        'data': data,
      },
    ),
  );
}

Future<Marketplace> newMarketplace(FakeApi api) async {
  SharedPreferences.setMockInitialValues({});
  return Marketplace(
    api,
    SharedPrefsHelper(await SharedPreferences.getInstance()),
  );
}

/// Shows [child] as a page of the app. Other routes show their own path.
Future<void> pumpScreen(
  WidgetTester tester,
  Marketplace market,
  FakeApi api,
  Widget child, {
  bool isDark = false,
  Size size = const Size(430, 932),
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: '/start',
    routes: [
      GoRoute(path: '/start', builder: (_, _) => child),
      for (final name in const [
        'home',
        'provider',
        'describe-problem',
        'follow-up/:id',
        'problem/:id',
        'job/:id',
        'provider-section/:section',
        'become-provider',
        'settings',
        'notification',
      ])
        GoRoute(
          path: '/$name',
          name: name.split('/').first,
          builder: (_, state) => Scaffold(body: Text('at ${state.uri.path}')),
        ),
      GoRoute(
        path: '/job/:id/chat',
        name: 'job-chat',
        builder: (_, state) => Scaffold(body: Text('at ${state.uri.path}')),
      ),
    ],
  );
  await tester.pumpWidget(
    MultiRepositoryProvider(
      providers: [
        RepositoryProvider<Marketplace>.value(value: market),
        RepositoryProvider<SharedPrefsHelper>.value(value: market.prefs),
        RepositoryProvider<ObdService>.value(value: ObdService(api)),
      ],
      child: ScreenUtilInit(
        designSize: const Size(430, 932),
        minTextAdapt: true,
        builder: (_, _) => MaterialApp.router(
          scaffoldMessengerKey: scaffoldMessengerKey,
          theme: isDark ? AppTheme.darkTheme : AppTheme.lightTheme,
          routerConfig: router,
        ),
      ),
    ),
  );
  await settle(tester);
}

/// `pumpAndSettle` never ends while a skeleton or spinner is on the screen.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Takes the screen away, so that its timers stop before the test ends.
Future<void> close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 6));
}

/// Scrolls [finder] into view, then taps it.
Future<void> scrollAndTap(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pump();
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await settle(tester);
}

String inMinutes(int minutes) =>
    DateTime.now().toUtc().add(Duration(minutes: minutes)).toIso8601String();

const vehicleJson = {
  'make': 'Toyota',
  'model': 'Corolla',
  'year': 2015,
  'fuelType': 0,
  'transmission': 0,
  'colour': 'Silver',
  'mileageKm': 84000,
};

Json quoteJson({int version = 1, int status = 0, int? comparison = 2}) => {
  'version': version,
  'status': status,
  'labourAmount': 15000,
  'partsAmount': 24000,
  'totalAmount': 39000,
  'currency': 'NGN',
  'note': 'Same day',
  'comparison': comparison,
  'items': [
    {
      'type': 0,
      'description': 'Replace spark plugs',
      'quantity': 1,
      'unitPrice': 15000,
      'amount': 15000,
    },
    {
      'type': 1,
      'componentId': 'part-1',
      'description': 'Spark plug',
      'quantity': 4,
      'unitPrice': 6000,
      'amount': 24000,
      'partCondition': 0,
    },
  ],
};

const reportJson = {
  'version': 1,
  'faultComponentId': 'part-1',
  'fault': 'Spark plug',
  'items': [
    {
      'componentId': 'part-1',
      'name': 'Spark plug',
      'action': 0,
      'partCondition': 0,
    },
  ],
  'labourAmount': 15000,
  'partsAmount': 24000,
  'totalAmount': 39000,
  'result': 0,
  'mileageKm': 84500,
  'warrantyDays': 30,
  'notes': 'Runs well now',
  'photoFileIds': <String>[],
};

/// A job as its customer gets it.
Json customerJob({
  int status = 1,
  List<String> actions = const ['Cancel'],
  Json more = const {},
}) => {
  'id': 'job-1',
  'issueId': 'issue-1',
  'status': status,
  'allowedActions': actions,
  'isChatOpen': status >= 1 && status <= 6,
  'isNow': true,
  'serviceMode': 0,
  'sentAt': inMinutes(-10),
  'expiresAt': inMinutes(4),
  'categoryName': 'Mechanic and repair workshop',
  'currency': 'NGN',
  'vehicle': vehicleJson,
  'callOut': {
    'fee': 5000,
    'subsidyAmount': 2000,
    'customerAmount': 3000,
    'currency': 'NGN',
    'isOwed': status >= 3,
    'isWaived': false,
  },
  'history': [
    {'status': 0, 'at': inMinutes(-10)},
    {'status': status, 'at': inMinutes(-2)},
  ],
  'quotes': <Json>[],
  'provider': {
    'id': 'provider-1',
    'firstName': 'Chidi',
    'ratingAverage': 4.6,
    'ratingCount': 12,
    'proofLabel': 0,
    'businessName': 'Chidi Motors',
    'details': status >= 1 && status <= 6
        ? {
            'bio': 'Toyota and Honda specialist',
            'yearsOfExperience': 10,
            'completedJobs': 41,
            'workingHours': [
              {'day': 1, 'opensAt': '08:00:00', 'closesAt': '18:00:00'},
            ],
            'photos': <Json>[],
            'phoneNumber': '+2348012345678',
          }
        : null,
  },
  'canReview': false,
  'arrivalCodeLocked': false,
  ...more,
};

/// The same job as its provider gets it.
Json providerJob({
  int status = 0,
  List<String> actions = const ['Accept', 'Decline'],
  Json more = const {},
}) =>
    {
      ...customerJob(status: status, actions: actions),
      'customerFirstName': 'Ada',
      'customerPhoneNumber': status >= 1 && status <= 6
          ? '+2348087654321'
          : null,
      'travelMinutes': 18,
      'isCloseToAnotherJob': false,
      'problem': {
        'commonProblemName': 'Engine misfire',
        'description': 'The car shakes when I start it in the morning',
        'photoFileIds': <String>[],
        'canDrive': 1,
        'faultCodes': ['P0301'],
        'decode': {
          'code': 'P0301',
          'faultDescription': 'Cylinder 1 misfire detected',
          'possibleCauses': ['Worn spark plug', 'Bad ignition coil'],
        },
        'latitude': 6.6,
        'longitude': 3.35,
        'state': 'Lagos',
        'city': 'Ikeja',
        'place': status >= 1 && status <= 6
            ? {
                'latitude': 6.6018,
                'longitude': 3.3515,
                'address': '1 Allen Avenue',
              }
            : null,
      },
      ...more,
    }..removeWhere(
      (key, _) => const {
        'provider',
        'canReview',
        'arrivalCodeLocked',
        'arrivalCode',
      }.contains(key),
    );

Json listItem({String id = 'job-1', int status = 1}) => {
  'id': id,
  'issueId': 'issue-1',
  'status': status,
  'isNow': true,
  'serviceMode': 0,
  'categoryName': 'Mechanic and repair workshop',
  'vehicle': 'Toyota Corolla 2015',
  'name': 'Chidi',
  'sentAt': inMinutes(-10),
  'expiresAt': inMinutes(4),
};

const issueJson = {
  'id': 'issue-1',
  'status': 0,
  'vehicle': vehicleJson,
  'categoryId': 'cat-1',
  'categoryName': 'Mechanic and repair workshop',
  'commonProblemName': 'Engine misfire',
  'description': 'Shakes in the morning',
  'faultCodes': ['P0301'],
  'serviceMode': 0,
  'timing': 0,
  'canDrive': 1,
  'latitude': 6.6,
  'longitude': 3.35,
  'countryCode': 'NG',
  'photoFileIds': <String>[],
  'requests': <Json>[],
};

Json providerJson({
  int status = 2,
  List<String> missing = const [],
  Json more = const {},
}) => {
  'id': 'provider-1',
  'status': status,
  'missing': missing,
  'legalFirstName': 'Chidi',
  'legalLastName': 'Obi',
  'businessName': 'Chidi Motors',
  'phoneNumber': '+2348012345678',
  'countryCode': 'NG',
  'state': 'Lagos',
  'city': 'Ikeja',
  'addressLine': '1 Allen Avenue',
  'latitude': 6.6018,
  'longitude': 3.3515,
  'workMode': 2,
  'serviceRadiusKm': 20,
  'callOutFee': 5000,
  'currency': 'NGN',
  'termsVersion': '1',
  'isAvailable': false,
  'ratingAverage': 4.6,
  'ratingCount': 12,
  'completedJobs': 41,
  'categories': [
    {
      'id': 'service-1',
      'categoryId': 'cat-1',
      'name': 'Mechanic and repair workshop',
      'status': 1,
      'proofs': [
        {'type': 1, 'fileId': 'file-1', 'issuedBy': 'NABTEB'},
      ],
    },
  ],
  'photos': <Json>[],
  'workingHours': [
    {'day': 1, 'opensAt': '08:00:00', 'closesAt': '18:00:00'},
  ],
  ...more,
};
