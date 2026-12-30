import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:rapid_app/core/config/api_config.dart';
import 'package:rapid_app/core/models/api_error.dart';
import 'package:rapid_app/core/services/auth_event_bus.dart';
import 'package:rapid_app/core/utils/shared_prefs_helper.dart';

/// A Dio interceptor that automatically refreshes the access token when a
/// 401 Unauthorized response is received, then retries the original request.
///
/// Uses a simple boolean lock ([_isRefreshing]) to prevent concurrent refresh
/// requests when multiple API calls fail simultaneously. Additional requests
/// that arrive while a refresh is in flight are queued and resolved together.
///
/// The session is ended only when the backend rejects the refresh, or when there
/// is nothing to refresh with. A timeout, lost connection or server error keeps
/// the session and returns the error to the caller.
class TokenRefreshInterceptor extends Interceptor {
  static const _retriedKey = 'token_refresh_retried';

  final Dio _dio;
  final SharedPrefsHelper _prefs;

  /// Has no interceptors, so a refresh can never recurse back into this class.
  final Dio _refreshDio;

  /// Returns the `device` object to send with a refresh.
  final Future<Map<String, dynamic>> Function()? _devicePayload;

  /// Runs before the UI hears that the session is over, so that no data from
  /// this user is left for the next one.
  final Future<void> Function()? _onSessionEnded;

  bool _isRefreshing = false;
  final List<_PendingRequest> _pendingQueue = [];

  TokenRefreshInterceptor(
    this._dio,
    this._prefs, {
    Dio? refreshDio,
    Future<Map<String, dynamic>> Function()? devicePayload,
    Future<void> Function()? onSessionEnded,
  }) : _devicePayload = devicePayload,
       _onSessionEnded = onSessionEnded,
       _refreshDio =
          refreshDio ??
          Dio(
            BaseOptions(
              baseUrl: ApiConfig.baseUrl,
              connectTimeout: const Duration(seconds: 30),
              receiveTimeout: const Duration(seconds: 30),
            ),
          );

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    final path = err.requestOptions.uri.path;

    // Only a 401 on a signed-in request means the access token expired. A
    // request already retried with a new token must not trigger another refresh.
    if (err.response?.statusCode != 401 ||
        path == ApiConfig.generateAccessToken ||
        ApiConfig.signInEndpoints.contains(path) ||
        err.requestOptions.extra[_retriedKey] == true) {
      return handler.next(err);
    }

    // Logging out of a session that is already over needs no refresh.
    final isLogout = path == ApiConfig.appAuthLogout;
    if (isLogout && ApiError.from(err).code == ApiErrorCode.sessionEnded) {
      return handler.next(err);
    }

    if (_isRefreshing) {
      // A refresh is already in flight. Queue this request to retry once done.
      debugPrint('[TokenRefresh] Refresh in flight — queuing request.');
      _pendingQueue.add(_PendingRequest(err, handler));
      return;
    }

    final userId = _prefs.getUser();
    final refreshToken = _prefs.getRefreshToken();

    if (userId == null ||
        userId.isEmpty ||
        refreshToken == null ||
        refreshToken.isEmpty) {
      // No credentials to refresh with — clear auth and signal the UI.
      debugPrint('[TokenRefresh] No credentials available. Forcing logout.');
      await _endSession(null, announce: !isLogout);
      return handler.next(err);
    }

    _isRefreshing = true;
    debugPrint('[TokenRefresh] Access token expired — refreshing...');

    String? newAccessToken;
    Object? failure;
    try {
      newAccessToken = await _refresh(userId, refreshToken);
    } catch (e) {
      failure = e;
      if (e is _RefreshRejected) {
        debugPrint('[TokenRefresh] Refresh rejected — forcing logout: $e');
        await _endSession(e.code, announce: !isLogout);
      } else {
        debugPrint('[TokenRefresh] Refresh failed — keeping session: $e');
      }
    }

    final requests = [_PendingRequest(err, handler), ..._pendingQueue];
    _pendingQueue.clear();
    _isRefreshing = false;

    for (final request in requests) {
      if (newAccessToken != null) {
        await _retry(request, newAccessToken);
      } else {
        request.handler.next(_toRequestError(request.error, failure));
      }
    }
  }

  /// Requests and stores new tokens, and returns the new access token.
  /// Throws [_RefreshRejected] when the backend refuses the refresh.
  Future<String> _refresh(String userId, String refreshToken) async {
    final Response<dynamic> response;
    try {
      response = await _refreshDio.post(
        ApiConfig.generateAccessToken,
        data: {
          'userId': userId,
          'refreshToken': refreshToken,
          ...?await _devicePayload?.call(),
        },
      );
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      if (status != null && _isRejection(status)) {
        throw _RefreshRejected('status $status', ApiError.from(e).code);
      }
      rethrow;
    }

    // Parse the envelope: { isSuccess, statusCode, message, data: { ... } }
    final envelope = response.data;
    if (envelope is! Map<String, dynamic>) {
      throw Exception('Unexpected token refresh response format');
    }

    if (envelope['isSuccess'] != true) {
      final message = envelope['message'] as String? ?? 'Token refresh failed';
      final status = envelope['statusCode'] as int?;
      if (status != null && status >= 500) throw Exception(message);
      throw _RefreshRejected(message, envelope['errorCode'] as String?);
    }

    final tokenData = envelope['data'] as Map<String, dynamic>?;
    final accessToken = tokenData?['accessToken'] as String? ?? '';
    if (tokenData == null || accessToken.isEmpty) {
      throw Exception('Missing access token in refresh response');
    }

    final newRefreshToken = tokenData['refreshToken'] as String? ?? '';
    final accessExpiry = tokenData['accessTokenExpiresAtUtc'] as String? ?? '';
    final refreshExpiry =
        tokenData['refreshTokenExpiresAtUtc'] as String? ?? '';

    await _prefs.saveToken(accessToken);
    if (newRefreshToken.isNotEmpty) {
      await _prefs.saveRefreshToken(newRefreshToken);
    }
    if (accessExpiry.isNotEmpty) {
      await _prefs.saveAccessTokenExpiry(accessExpiry);
    }
    if (refreshExpiry.isNotEmpty) {
      await _prefs.saveRefreshTokenExpiry(refreshExpiry);
    }

    debugPrint('[TokenRefresh] Tokens refreshed. Access expires: $accessExpiry');
    return accessToken;
  }

  /// Timeouts and rate limits say nothing about whether the session is valid.
  bool _isRejection(int status) =>
      status >= 400 && status < 500 && status != 408 && status != 429;

  /// [code] is the reason the backend gave, if any. [announce] is false when
  /// the user is logging out anyway and needs no explanation.
  Future<void> _endSession(String? code, {required bool announce}) async {
    await _prefs.clearAuth();
    await _onSessionEnded?.call();
    if (!announce) return;
    AuthEventBus.instance.publish(switch (code) {
      ApiErrorCode.sessionEnded => AuthEvent.sessionEnded,
      ApiErrorCode.termsRequired => AuthEvent.termsRequired,
      ApiErrorCode.accountDeactivated => AuthEvent.accountDeactivated,
      _ => AuthEvent.sessionExpired,
    });
  }

  /// Repeats a request with the new token and passes on whatever it returns.
  Future<void> _retry(_PendingRequest request, String newToken) async {
    final options = request.error.requestOptions;
    final data = options.data;
    try {
      final response = await _dio.fetch<dynamic>(
        options.copyWith(
          headers: {...options.headers, 'Authorization': 'Bearer $newToken'},
          extra: {...options.extra, _retriedKey: true},
          // Logout names the refresh token, which has just been replaced.
          data: options.uri.path == ApiConfig.appAuthLogout && data is Map
              ? {...data, 'refreshToken': _prefs.getRefreshToken()}
              : data is FormData
              // A form can only be sent once, so an upload needs a copy
              ? data.clone()
              : data,
        ),
      );
      request.handler.resolve(response);
    } on DioException catch (e) {
      request.handler.next(e);
    } catch (e) {
      request.handler.next(DioException(requestOptions: options, error: e));
    }
  }

  /// When the refresh failed for a network reason, report that reason instead
  /// of the original 401.
  DioException _toRequestError(DioException original, Object? failure) {
    if (failure is! DioException) return original;
    return DioException(
      requestOptions: original.requestOptions,
      type: failure.type,
      error: failure.error,
      message: failure.message,
    );
  }
}

/// The backend refused to renew the session.
class _RefreshRejected implements Exception {
  final String reason;
  final String? code;
  _RefreshRejected(this.reason, [this.code]);

  @override
  String toString() => reason;
}

class _PendingRequest {
  final DioException error;
  final ErrorInterceptorHandler handler;
  _PendingRequest(this.error, this.handler);
}
