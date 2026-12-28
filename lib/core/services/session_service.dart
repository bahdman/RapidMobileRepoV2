import 'package:dio/dio.dart';
import 'package:rapid_app/core/config/api_config.dart';
import 'package:rapid_app/core/services/api_service.dart';

/// One place where the user's account is signed in.
class DeviceSession {
  final String sessionId;

  /// Device fields are null when the app did not send them at sign-in.
  final String? deviceName;
  final int? platform;
  final String? osVersion;
  final String? appVersion;

  /// `Email`, `Google` or `Otp`.
  final String? signInMethod;
  final DateTime? signedInAt;
  final DateTime? lastActiveAt;
  final bool isCurrent;

  const DeviceSession({
    required this.sessionId,
    this.deviceName,
    this.platform,
    this.osVersion,
    this.appVersion,
    this.signInMethod,
    this.signedInAt,
    this.lastActiveAt,
    this.isCurrent = false,
  });

  factory DeviceSession.fromJson(Map<String, dynamic> json) {
    DateTime? date(String key) =>
        DateTime.tryParse(json[key] as String? ?? '')?.toLocal();
    return DeviceSession(
      sessionId: json['sessionId'] as String? ?? '',
      deviceName: json['deviceName'] as String?,
      platform: json['platform'] as int?,
      osVersion: json['osVersion'] as String?,
      appVersion: json['appVersion'] as String?,
      signInMethod: json['signInMethod'] as String?,
      signedInAt: date('signedInAt'),
      lastActiveAt: date('lastActiveAt'),
      isCurrent: json['isCurrent'] as bool? ?? false,
    );
  }
}

class SessionService {
  final ApiService _apiService;

  SessionService(this._apiService);

  /// Active sessions. Never cached, because an old list would be misleading.
  Future<List<DeviceSession>> getSessions() async {
    final response = await _apiService.get(ApiConfig.getSessions);
    final body = response.data;
    final data = body is Map<String, dynamic> ? body['data'] : null;
    if (data is! List) {
      throw const FormatException('Unexpected sessions response');
    }
    return data
        .cast<Map<String, dynamic>>()
        .map(DeviceSession.fromJson)
        .toList();
  }

  /// Ends one session. One that has already ended (404) counts as success.
  Future<void> endSession(String sessionId) async {
    try {
      await _apiService.delete(ApiConfig.endSession(sessionId));
    } on DioException catch (e) {
      if (e.response?.statusCode != 404) rethrow;
    }
  }

  Future<void> endOtherSessions() async {
    await _apiService.delete(ApiConfig.endOtherSessions);
  }
}
