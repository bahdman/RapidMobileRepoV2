import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rapid_app/core/config/api_config.dart';
import 'package:rapid_app/core/services/api_service.dart';
import 'package:rapid_app/core/services/device_info_service.dart';
import 'package:rapid_app/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:rapid_app/features/auth/data/models/auth_models.dart';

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
    await source.acceptGoogleTerms('token', true);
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
