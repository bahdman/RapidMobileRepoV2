import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rapid_app/core/config/api_config.dart';
import 'package:rapid_app/core/services/auth_event_bus.dart';
import 'package:rapid_app/core/services/token_refresh_interceptor.dart';
import 'package:rapid_app/core/utils/shared_prefs_helper.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAdapter implements HttpClientAdapter {
  final ResponseBody Function(RequestOptions options) respond;
  final List<RequestOptions> requests = [];

  _FakeAdapter(this.respond);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    // Lets concurrent requests overlap, as they do on a real network.
    await Future<void>.delayed(const Duration(milliseconds: 5));
    return respond(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(int status, Object body) => ResponseBody.fromString(
  jsonEncode(body),
  status,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);

ResponseBody _refreshed(RequestOptions _) => _json(200, {
  'isSuccess': true,
  'statusCode': 200,
  'data': {'accessToken': 'new', 'refreshToken': 'new-refresh'},
});

/// Accepts only the new token.
ResponseBody _api(RequestOptions options) =>
    options.headers['Authorization'] == 'Bearer new'
    ? _json(200, {'ok': true})
    : _json(401, {'message': 'Unauthorized'});

void main() {
  late SharedPrefsHelper prefs;
  late int expiredEvents;
  AuthEvent? lastEvent;

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'access_token': 'old',
      'refresh_token': 'old-refresh',
      'user_data': 'user-1',
    });
    prefs = SharedPrefsHelper(await SharedPreferences.getInstance());
    expiredEvents = 0;
    final sub = AuthEventBus.instance.stream.listen((event) {
      expiredEvents++;
      lastEvent = event;
    });
    addTearDown(sub.cancel);
  });

  (Dio, _FakeAdapter, _FakeAdapter) build({
    ResponseBody Function(RequestOptions) api = _api,
    ResponseBody Function(RequestOptions) refresh = _refreshed,
  }) {
    final apiAdapter = _FakeAdapter(api);
    final refreshAdapter = _FakeAdapter(refresh);
    final dio = Dio(BaseOptions(baseUrl: ApiConfig.baseUrl))
      ..httpClientAdapter = apiAdapter;
    final refreshDio = Dio(BaseOptions(baseUrl: ApiConfig.baseUrl))
      ..httpClientAdapter = refreshAdapter;
    dio.interceptors.add(
      TokenRefreshInterceptor(
        dio,
        prefs,
        refreshDio: refreshDio,
        devicePayload: () async => {
          'device': {'platform': 0},
        },
      ),
    );
    return (dio, apiAdapter, refreshAdapter);
  }

  Future<DioException> failureOf(Future<Object?> request) async {
    try {
      await request;
    } on DioException catch (e) {
      await pumpEventQueue();
      return e;
    }
    fail('Expected the request to fail');
  }

  void expectSessionKept() {
    expect(expiredEvents, 0);
    expect(prefs.getRefreshToken(), isNotNull);
    expect(prefs.getUser(), 'user-1');
  }

  for (final path in ApiConfig.signInEndpoints) {
    test('401 from $path does not end the session', () async {
      final (dio, _, refresh) = build();
      final error = await failureOf(dio.post(path));
      expect(error.response?.statusCode, 401);
      expect(refresh.requests, isEmpty);
      expectSessionKept();
    });
  }

  test('401 from another endpoint refreshes and repeats the request', () async {
    final (dio, _, refresh) = build();
    final response = await dio.get(ApiConfig.userProfile);
    expect(response.data, {'ok': true});
    expect(refresh.requests, hasLength(1));
    expect(prefs.getToken(), 'new');
    expect(prefs.getRefreshToken(), 'new-refresh');
  });

  test('requests that fail together share one refresh', () async {
    final (dio, _, refresh) = build();
    final responses = await Future.wait([
      dio.get(ApiConfig.userProfile),
      dio.get(ApiConfig.getAllSchedules),
      dio.get(ApiConfig.getNotifications),
    ]);
    expect(responses.map((r) => r.statusCode), everyElement(200));
    expect(refresh.requests, hasLength(1));
  });

  test('a rejected refresh ends the session once', () async {
    final (dio, _, _) = build(refresh: (_) => _json(401, {'message': 'No'}));
    await failureOf(dio.get(ApiConfig.userProfile));
    expect(expiredEvents, 1);
    expect(prefs.getToken(), isNull);
  });

  const reasons = {
    'SESSION_ENDED': (401, AuthEvent.sessionEnded),
    'SESSION_EXPIRED': (401, AuthEvent.sessionExpired),
    'TERMS_REQUIRED': (403, AuthEvent.termsRequired),
    'ACCOUNT_DEACTIVATED': (403, AuthEvent.accountDeactivated),
  };
  for (final MapEntry(key: code, value: (status, event)) in reasons.entries) {
    test('$code ends the session with the right reason', () async {
      await prefs.saveDeviceId('device-1');
      final (dio, _, _) = build(
        refresh: (_) => _json(status, {'errorCode': code}),
      );
      await failureOf(dio.get(ApiConfig.userProfile));
      expect(expiredEvents, 1);
      expect(lastEvent, event);
      expect(prefs.getToken(), isNull);
      expect(prefs.getDeviceId(), 'device-1');
    });
  }

  test('logging out of an ended session needs no refresh', () async {
    final (dio, _, refresh) = build(
      api: (_) => _json(401, {'errorCode': 'SESSION_ENDED'}),
    );
    await failureOf(dio.post(ApiConfig.appAuthLogout));
    expect(refresh.requests, isEmpty);
    expect(expiredEvents, 0);
  });

  test('logout finds the session ended by refreshing, without a message', () async {
    final (dio, _, _) = build(
      refresh: (_) => _json(401, {'errorCode': 'SESSION_ENDED'}),
    );
    await failureOf(dio.post(ApiConfig.appAuthLogout));
    expect(prefs.getRefreshToken(), isNull);
    expect(expiredEvents, 0);
  });

  test('a repeated logout names the new refresh token', () async {
    final (dio, api, _) = build();
    await dio.post(
      ApiConfig.appAuthLogout,
      data: {'userId': 'user-1', 'refreshToken': 'old-refresh'},
    );
    expect(api.requests.last.data, {
      'userId': 'user-1',
      'refreshToken': 'new-refresh',
    });
  });

  test('a refresh sends the device details', () async {
    final (dio, _, refresh) = build();
    await dio.get(ApiConfig.userProfile);
    expect(refresh.requests.single.data, {
      'userId': 'user-1',
      'refreshToken': 'old-refresh',
      'device': {'platform': 0},
    });
  });

  test('isSuccess false ends the session', () async {
    final (dio, _, _) = build(
      refresh: (_) => _json(200, {'isSuccess': false, 'statusCode': 401}),
    );
    await failureOf(dio.get(ApiConfig.userProfile));
    expect(expiredEvents, 1);
  });

  test('a refresh timeout keeps the session and reports the timeout', () async {
    final (dio, _, _) = build(
      refresh: (o) => throw DioException.connectionTimeout(
        timeout: const Duration(seconds: 30),
        requestOptions: o,
      ),
    );
    final error = await failureOf(dio.get(ApiConfig.userProfile));
    expect(error.type, DioExceptionType.connectionTimeout);
    expectSessionKept();
  });

  test('a server error during refresh keeps the session', () async {
    final (dio, _, _) = build(refresh: (_) => _json(503, {}));
    await failureOf(dio.get(ApiConfig.userProfile));
    expectSessionKept();
  });

  test('a repeated request that fails keeps the session', () async {
    final (dio, _, _) = build(
      api: (o) => o.headers['Authorization'] == 'Bearer new'
          ? _json(500, {'message': 'Broken'})
          : _json(401, {}),
    );
    final error = await failureOf(dio.get(ApiConfig.userProfile));
    expect(error.response?.statusCode, 500);
    expectSessionKept();
  });

  test('a repeated request that gets another 401 does not loop', () async {
    final (dio, api, refresh) = build(api: (_) => _json(401, {}));
    await failureOf(dio.get(ApiConfig.userProfile));
    expect(api.requests, hasLength(2));
    expect(refresh.requests, hasLength(1));
    expectSessionKept();
  });
}
