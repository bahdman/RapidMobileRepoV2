import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rapid_app/core/config/api_config.dart';
import 'package:rapid_app/core/services/api_service.dart';
import 'package:rapid_app/core/services/device_info_service.dart';
import 'package:rapid_app/core/utils/shared_prefs_helper.dart';
import 'package:rapid_app/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:rapid_app/features/auth/data/models/auth_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeDeviceInfo implements DeviceInfoService {
  @override
  Future<Map<String, dynamic>> payload() async => {'device': 'details'};

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _RecordingApi implements ApiService {
  final Map<String, Map<String, dynamic>> bodies = {};

  @override
  Future<Response> post(String path, {dynamic data, Options? options}) async {
    bodies[path] = data as Map<String, dynamic>;
    return Response(
      requestOptions: RequestOptions(path: path),
      data: <String, dynamic>{'isSuccess': true},
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('device payload', () {
    late SharedPrefsHelper prefs;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = SharedPrefsHelper(await SharedPreferences.getInstance());
    });

    /// A fresh service stands for a new launch of the app.
    Future<Map<String, dynamic>> device({
      String? vendorId,
      bool phoneFails = false,
      bool appFails = false,
    }) async {
      final service = DeviceInfoService(
        prefs,
        readPhone: () async => phoneFails
            ? throw Exception('no plugin')
            : (name: 'Pixel 9', osVersion: '15', vendorId: vendorId),
        readAppVersion: () async =>
            appFails ? throw Exception('no plugin') : '1.2.0',
      );
      return (await service.payload())['device'] as Map<String, dynamic>;
    }

    test('has every field', () async {
      expect(await device(), {
        'deviceId': prefs.getDeviceId(),
        'platform': 0,
        'deviceName': 'Pixel 9',
        'osVersion': '15',
        'appVersion': '1.2.0',
      });
      expect(prefs.getDeviceId(), isNotEmpty);
    });

    test('has the ID even when nothing can be read', () async {
      final result = await device(phoneFails: true, appFails: true);
      expect(result, {'deviceId': prefs.getDeviceId(), 'platform': 0});
      expect(result['deviceId'], isNotEmpty);
      expect((await device())['deviceId'], result['deviceId']);
    });

    test('unread details are tried again in the same run', () async {
      var fails = true;
      final service = DeviceInfoService(
        prefs,
        readPhone: () async => fails
            ? throw Exception('busy')
            : (name: 'Pixel 9', osVersion: '15', vendorId: null),
        readAppVersion: () async => '1.2.0',
      );
      final first = (await service.payload())['device'] as Map;
      fails = false;
      final second = (await service.payload())['device'] as Map;
      expect(first.containsKey('deviceName'), isFalse);
      expect(second['deviceName'], 'Pixel 9');
      expect(second['deviceId'], first['deviceId']);
    });

    test('requests at the same time share one ID', () async {
      final service = DeviceInfoService(
        prefs,
        readPhone: () async => throw Exception('no plugin'),
        readAppVersion: () async => '1.2.0',
      );
      final results = await Future.wait([service.payload(), service.payload()]);
      expect(results[0]['device']['deviceId'], results[1]['device']['deviceId']);
    });

    test('the ID survives logout and restarts', () async {
      final id = (await device())['deviceId'];
      await prefs.clearAuth();
      expect((await device())['deviceId'], id);
    });

    test('the ID survives iOS not giving a vendor ID', () async {
      final id = (await device())['deviceId'];
      expect((await device(vendorId: 'phone-a'))['deviceId'], id);
      expect((await device())['deviceId'], id);
      expect((await device(vendorId: 'phone-a'))['deviceId'], id);
    });

    test('a backup restored to another iPhone gets its own ID', () async {
      final id = (await device(vendorId: 'phone-a'))['deviceId'];
      final restored = (await device(vendorId: 'phone-b'))['deviceId'];
      expect(restored, isNot(id));
      expect((await device(vendorId: 'phone-b'))['deviceId'], restored);
    });
  });

  test('device names read well', () {
    expect(androidDeviceName('samsung', 'SM-A546E'), 'Samsung SM-A546E');
    expect(androidDeviceName('OnePlus', 'OnePlus 12'), 'OnePlus 12');
    expect(androidDeviceName('', 'X1'), 'X1');
  });

  test('long device values are cut to the limit', () {
    expect(shorten('a' * 60, 50), 'a' * 50);
    expect(shorten('15', 50), '15');
  });

  test('device IDs are random version 4 UUIDs', () {
    final pattern = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    );
    expect(randomUuid(), matches(pattern));
    expect(randomUuid(), isNot(randomUuid()));
  });

  test('exactly the requests that return tokens carry the device', () async {
    final api = _RecordingApi();
    final source = AuthRemoteDataSourceImpl(api, _FakeDeviceInfo());
    await source.googleLogin('t');
    await source.acceptGoogleTerms('token', '1995-04-12', true);
    await source.appAuthLogin(AppAuthLoginRequest(email: 'e', password: 'p'));
    await source.verifyOtp(VerifyOtpRequest(challengeId: 'c', otp: '1'));
    await source.generateAccessToken(
      GenerateAccessTokenRequest(userId: 'u', refreshToken: 'r'),
    );
    await source.completeOnboarding(
      CompleteOnboardingRequest(
        onboardingToken: 't',
        firstName: 'A',
        lastName: 'O',
        dob: '1995-04-12',
        acceptTerms: true,
      ),
    );
    await source.requestOtp(RequestOtpRequest(contact: 'e'));
    await source.getOnboardingStatus('t');

    final withDevice = api.bodies.entries
        .where((e) => e.value.containsKey('device'))
        .map((e) => e.key);
    expect(withDevice.toSet(), {
      ApiConfig.googleLogin,
      ApiConfig.googleAcceptTerms,
      ApiConfig.appAuthLogin,
      ApiConfig.verifyOtp,
      ApiConfig.generateAccessToken,
      ApiConfig.completeOnboarding,
    });
    expect(api.bodies[ApiConfig.requestOtp], {'contact': 'e'});
    expect(api.bodies[ApiConfig.googleAcceptTerms], {
      'onboardingToken': 'token',
      'dob': '1995-04-12',
      'acceptTerms': true,
      'device': 'details',
    });
  });

  test('verify responses without nextStep still work', () {
    OnboardingStep step(Map<String, dynamic> json) =>
        VerifyOtpResponse.fromJson(json).progress.nextStep;
    expect(step({'onboardingToken': 't'}), OnboardingStep.completeProfile);
    expect(step({'authCredentials': <String, dynamic>{}}), OnboardingStep.done);
    expect(step({'nextStep': 'ACCEPT_TERMS'}), OnboardingStep.acceptTerms);
  });
}
