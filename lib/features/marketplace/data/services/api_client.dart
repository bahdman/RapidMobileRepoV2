import 'package:dio/dio.dart';
import 'package:rapid_app/core/models/api_error.dart';
import 'package:rapid_app/core/services/api_service.dart';
import 'package:rapid_app/core/services/cache_service.dart';

import '../models/json.dart';

/// Calls the marketplace endpoints and takes `data` out of the envelope.
class ApiClient {
  final ApiService _api;

  const ApiClient(this._api);

  /// [cacheFor] keeps the answer in memory. Only for lists that rarely change.
  Future<Object?> get(
    String path, {
    Map<String, Object?> query = const {},
    Duration? cacheFor,
  }) async => _data(
    await _api.get(
      '/api/$path',
      queryParameters: {
        for (final entry in query.entries)
          if (entry.value != null) entry.key: entry.value,
      },
      options: cacheFor == null ? null : CacheOptions.build(duration: cacheFor),
    ),
  );

  /// [private] keeps the body out of the debug log.
  Future<Object?> post(
    String path, [
    Object? body,
    bool private = false,
  ]) async => _data(
    await _api.post('/api/$path', data: body, options: _options(private)),
  );

  Future<Object?> put(
    String path, [
    Object? body,
    bool private = false,
  ]) async => _data(
    await _api.put('/api/$path', data: body, options: _options(private)),
  );

  Future<Object?> delete(String path) async =>
      _data(await _api.delete('/api/$path'));

  Options? _options(bool private) =>
      private ? Options(extra: {ApiService.noLogKey: true}) : null;

  Object? _data(Response<dynamic> response) {
    ensureSuccess(response);
    final body = response.data;
    return body is Json ? body['data'] : null;
  }
}

/// [value] as an object, or an error when the backend sent something else.
Json asObject(Object? value) {
  if (value is Json) return value;
  throw const FormatException('Unexpected response');
}
