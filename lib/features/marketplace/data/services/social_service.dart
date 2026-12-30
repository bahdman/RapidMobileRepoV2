import '../models/json.dart';
import '../models/service_request.dart';
import '../models/social.dart';
import 'api_client.dart';

/// Reviews, reports and blocking.
class SocialService {
  final ApiClient _api;
  const SocialService(this._api);

  /// Adds a review to a job, or changes review [id].
  Future<void> saveReview({
    required String requestId,
    String? id,
    required int rating,
    String? comment,
  }) {
    final body = {'rating': rating, 'comment': ?comment};
    return id == null
        ? _api.post('Review/AddReview/$requestId', body)
        : _api.put('Review/UpdateReview/$id', body);
  }

  Future<void> reply(String reviewId, String reply) =>
      _api.post('Review/Reply/$reviewId', {'reply': reply});

  Future<ProviderReviews> reviews(String providerId, {int skip = 0}) async =>
      ProviderReviews.fromJson(
        asObject(
          await _api.get(
            'Review/GetProviderReviews/$providerId',
            query: {'skip': skip, 'take': 20},
          ),
        ),
      );

  Future<void> report({
    required ReportTarget target,
    required String targetId,
    required int reasonCode,
    int? messageNumber,
    String? details,
  }) => _api.post('Report/AddReport', {
    'targetType': target.index,
    'targetId': targetId,
    'messageNumber': ?messageNumber,
    'reasonCode': reasonCode,
    'details': ?details,
  });

  Future<List<MyReport>> myReports(int skip) async => parseList(
    await _api.get('Report/GetMyReports', query: {'skip': skip, 'take': 20}),
    MyReport.fromJson,
  );

  Future<void> block(String requestId) =>
      _api.post('Block/BlockUser', {'requestId': requestId});

  Future<List<BlockedUser>> blocked(int skip) async => parseList(
    await _api.get('Block/GetBlocked', query: {'skip': skip, 'take': 20}),
    BlockedUser.fromJson,
  );

  Future<void> unblock(String id) => _api.delete('Block/UnblockUser/$id');
}

/// Follow-up questions, training consent and notification choices.
class PreferenceService {
  final ApiClient _api;
  const PreferenceService(this._api);

  /// Raise this when the text shown in the consent sheet changes.
  static const consentWordingVersion = '1';

  Future<List<FollowUp>> followUps() async =>
      parseList(await _api.get('FollowUp/GetPending'), FollowUp.fromJson);

  /// An empty [answer] means "I don't want to answer".
  Future<void> answerFollowUp(String id, Json answer) =>
      _api.post('FollowUp/Answer/$id', answer);

  Future<TrainingConsent?> consent(Actor scope) async => parseList(
    await _api.get('TrainingConsent/GetConsent'),
    TrainingConsent.fromJson,
  ).where((c) => c.scope == scope).firstOrNull;

  Future<void> setConsent(Actor scope, bool granted) =>
      _api.post('TrainingConsent/SetConsent', {
        'scope': scope.index,
        'granted': granted,
        'wordingVersion': consentWordingVersion,
      });

  Future<NotificationPreferences> notifications() async =>
      NotificationPreferences.fromJson(
        asObject(await _api.get('NotificationPreference/GetPreferences')),
      );

  Future<NotificationPreferences> updateNotifications(Json changes) async =>
      NotificationPreferences.fromJson(
        asObject(
          await _api.put('NotificationPreference/UpdatePreferences', changes),
        ),
      );
}
