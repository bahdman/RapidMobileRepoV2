import 'package:dio/dio.dart';

import '../models/json.dart';
import '../models/provider_profile.dart';
import '../models/service_request.dart';
import 'api_client.dart';

class ProviderAccountService {
  final ApiClient _api;
  const ProviderAccountService(this._api);

  /// Null when the user is not a provider yet.
  Future<ProviderProfile?> mine() async {
    try {
      return _parse(await _api.get('Provider/GetMyProvider'));
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) return null;
      rethrow;
    }
  }

  Future<ProviderProfile> create() async =>
      _parse(await _api.post('Provider/CreateProvider'));

  /// Send only the fields that changed.
  Future<SavedProvider> update(Json changes) async => SavedProvider.fromJson(
    asObject(await _api.put('Provider/UpdateProvider', changes)),
  );

  Future<SavedProvider> setIdentity(Json document) async =>
      SavedProvider.fromJson(
        asObject(
          await _api.put('Provider/SetIdentityDocument', document, true),
        ),
      );

  /// Replaces the whole list.
  Future<ProviderProfile> setPhotos(List<ProviderPhoto> photos) async => _parse(
    await _api.put('Provider/SetPhotos', {
      'photos': [for (final photo in photos) photo.toJson()],
    }),
  );

  /// Replaces the whole week.
  Future<ProviderProfile> setWorkingHours(List<WorkingHours> hours) async =>
      _parse(
        await _api.put('Provider/SetWorkingHours', {
          'hours': [for (final day in hours) day.toJson()],
        }),
      );

  Future<ProviderProfile> addService(
    String categoryId,
    List<Proof> proofs,
  ) async => _parse(
    await _api.post('Provider/AddCategory', {
      'categoryId': categoryId,
      'proofs': [for (final proof in proofs) proof.toJson()],
    }),
  );

  Future<ProviderProfile> updateProof(String id, List<Proof> proofs) async =>
      _parse(
        await _api.put('Provider/UpdateCategoryProof/$id', {
          'proofs': [for (final proof in proofs) proof.toJson()],
        }),
      );

  Future<ProviderProfile> removeService(String id) async =>
      _parse(await _api.delete('Provider/RemoveCategory/$id'));

  Future<ProviderProfile> submit() async =>
      _parse(await _api.post('Provider/Submit'));

  Future<void> setAvailability(
    bool available, {
    double? latitude,
    double? longitude,
  }) => _api.put('Provider/SetAvailability', {
    'isAvailable': available,
    'latitude': ?latitude,
    'longitude': ?longitude,
  });

  Future<void> updatePosition(double latitude, double longitude) => _api.put(
    'Provider/UpdatePosition',
    {'latitude': latitude, 'longitude': longitude},
    true,
  );

  Future<PayoutAccounts> bankAccounts() async =>
      PayoutAccounts.fromJson(asObject(await _api.get('PayoutAccount/GetAccount')));

  Future<void> setBankAccount(Json account) =>
      _api.put('PayoutAccount/SetAccount', account, true);

  /// Sends a code by email and returns its challenge ID.
  Future<String> requestBankChange(Json account) async {
    final id = asObject(
      await _api.post('PayoutAccount/RequestChange', account, true),
    ).str('challengeId');
    if (id == null) throw const FormatException('Missing challenge ID');
    return id;
  }

  Future<void> confirmBankChange(String challengeId, String otp) => _api.post(
    'PayoutAccount/ConfirmChange',
    {'challengeId': challengeId, 'otp': otp},
    true,
  );

  Future<Earnings> earnings({int? status, int skip = 0}) async =>
      Earnings.fromJson(
        asObject(
          await _api.get(
            'Payout/GetMyPayouts',
            query: {'status': status, 'skip': skip, 'take': 20},
          ),
        ),
      );

  ProviderProfile _parse(Object? data) =>
      ProviderProfile.fromJson(asObject(data));
}
