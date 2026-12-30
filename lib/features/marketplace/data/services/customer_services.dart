import '../models/catalogue.dart';
import '../models/issue.dart';
import '../models/json.dart';
import 'api_client.dart';

class VehicleService {
  final ApiClient _api;
  const VehicleService(this._api);

  Future<List<NamedItem>> makes(String search, int skip) async => parseList(
    await _api.get(
      'Vehicle/GetMakes',
      query: {
        'search': search.isEmpty ? null : search,
        'skip': skip,
        'take': 50,
      },
    ),
    NamedItem.fromJson,
  );

  Future<List<NamedItem>> models(String makeId, int skip) async => parseList(
    await _api.get(
      'Vehicle/GetModels/$makeId',
      query: {'skip': skip, 'take': 50},
    ),
    NamedItem.fromJson,
  );

  Future<List<Vehicle>> all() async =>
      parseList(await _api.get('Vehicle/GetVehicles'), Vehicle.fromJson);

  Future<Vehicle> one(String id) async =>
      Vehicle.fromJson(asObject(await _api.get('Vehicle/GetVehicle/$id')));

  /// Adds a vehicle, or replaces every field of [id].
  Future<Vehicle> save(Json body, {String? id}) async => Vehicle.fromJson(
    asObject(
      id == null
          ? await _api.post('Vehicle/AddVehicle', body)
          : await _api.put('Vehicle/UpdateVehicle/$id', body),
    ),
  );

  Future<void> delete(String id) => _api.delete('Vehicle/DeleteVehicle/$id');
}

class CatalogueService {
  final ApiClient _api;
  const CatalogueService(this._api);

  static const _day = Duration(hours: 6);

  Future<List<ServiceCategory>> categories() async => parseList(
    await _api.get('ServiceCatalogue/GetCategories', cacheFor: _day),
    ServiceCategory.fromJson,
  )..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

  Future<List<CommonProblem>> commonProblems() async => parseList(
    await _api.get(
      'ServiceCatalogue/GetCommonProblems',
      query: {'skip': 0, 'take': 50},
      cacheFor: _day,
    ),
    CommonProblem.fromJson,
  )..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

  Future<List<NamedItem>> components(String search, int skip) async =>
      parseList(
        await _api.get(
          'ServiceCatalogue/GetComponents',
          query: {
            'search': search.isEmpty ? null : search,
            'skip': skip,
            'take': 50,
          },
        ),
        NamedItem.fromJson,
      );

  /// Null when there is no suggestion, which is normal.
  Future<CategorySuggestion?> suggest({
    String? description,
    String? code,
  }) async {
    final data = await _api.post('ServiceCatalogue/SuggestCategory', {
      'description': ?description,
      'code': ?code,
    });
    return data is Json ? CategorySuggestion.fromJson(data) : null;
  }
}

class IssueService {
  final ApiClient _api;
  const IssueService(this._api);

  Future<List<Issue>> open() async => parseList(
    await _api.get(
      'Issue/GetIssues',
      query: {'status': 0, 'skip': 0, 'take': 20},
    ),
    Issue.fromJson,
  );

  Future<Issue> one(String id) async =>
      Issue.fromJson(asObject(await _api.get('Issue/GetIssue/$id')));

  /// Creates an issue, or replaces every field of [id].
  Future<Issue> save(Json body, {String? id}) async => Issue.fromJson(
    asObject(
      id == null
          ? await _api.post('Issue/CreateIssue', body)
          : await _api.put('Issue/UpdateIssue/$id', body),
    ),
  );

  Future<void> close(String id) => _api.post('Issue/CloseIssue/$id');

  Future<Matches> matches(String id) async =>
      Matches.fromJson(asObject(await _api.get('Issue/GetMatches/$id')));

  Future<PriceEstimate> estimate(String id) async =>
      PriceEstimate.fromJson(asObject(await _api.get('Issue/GetEstimate/$id')));
}
