import '../models/json.dart';
import '../models/service_request.dart';
import '../models/social.dart';
import 'api_client.dart';

class RequestService {
  final ApiClient _api;
  const RequestService(this._api);

  Future<ServiceRequest> send({
    required String issueId,
    required String providerId,
    required double callOutAmount,
  }) async => _parse(
    await _api.post('ServiceRequest/SendRequest', {
      'issueId': issueId,
      'providerId': providerId,
      'callOutAmount': callOutAmount,
    }),
  );

  Future<List<RequestListItem>> list(
    Actor as, {
    bool past = false,
    int skip = 0,
    int take = 20,
  }) async => parseList(
    await _api.get(
      'ServiceRequest/GetRequests',
      query: {'as': as.index, 'past': past, 'skip': skip, 'take': take},
    ),
    RequestListItem.fromJson,
  );

  Future<ServiceRequest> one(String id) async =>
      _parse(await _api.get('ServiceRequest/GetRequest/$id'));

  /// Calls the endpoint for [action]. Repeating a call that worked is safe.
  Future<ServiceRequest> act(
    String id,
    RequestAction action, [
    Json? body,
  ]) async => _parse(
    await _api.post('ServiceRequest/${action.endpoint}/$id', body),
  );

  ServiceRequest _parse(Object? data) =>
      ServiceRequest.fromJson(asObject(data));
}

class ChatService {
  final ApiClient _api;
  const ChatService(this._api);

  static const pageSize = 50;

  Future<ChatPage> messages(String requestId, {int? before, int? after}) async =>
      ChatPage.fromJson(
        asObject(
          await _api.get(
            'Chat/GetMessages/$requestId',
            query: {'before': before, 'after': after, 'take': pageSize},
          ),
        ),
      );

  Future<ChatMessage> send(
    String requestId, {
    required String clientMessageId,
    String? text,
    String? fileId,
  }) async => ChatMessage.fromJson(
    asObject(
      await _api.post('Chat/SendMessage/$requestId', {
        'text': ?text,
        'fileId': ?fileId,
        'clientMessageId': clientMessageId,
      }, true),
    ),
  );

  Future<void> markRead(String requestId, int number) =>
      _api.post('Chat/MarkRead/$requestId', {'number': number});

  Future<List<UnreadChat>> unread() async =>
      parseList(await _api.get('Chat/GetUnreadCounts'), UnreadChat.fromJson);
}

class TrackingService {
  final ApiClient _api;
  const TrackingService(this._api);

  /// Null until the provider has shared a position.
  Future<ProviderPosition?> position(String requestId) async {
    final data = await _api.get('Tracking/GetPosition/$requestId');
    return data is Json ? ProviderPosition.fromJson(data) : null;
  }

  /// False when the backend did not use the position, which is not an error.
  Future<bool> send(
    String requestId, {
    required double latitude,
    required double longitude,
    required double accuracyMetres,
    required DateTime recordedAt,
    double? heading,
  }) async =>
      await _api.post('Tracking/UpdatePosition/$requestId', {
        'latitude': latitude,
        'longitude': longitude,
        'accuracyMetres': accuracyMetres,
        'heading': ?heading,
        'recordedAt': momentToJson(recordedAt),
      }, true) ==
      true;
}
