import 'json.dart';

enum IssueStatus { open, matched, closed, expired }

/// Describes the car on an issue or a job. The plate is not part of it.
class IssueVehicle {
  final String make;
  final String model;
  final int year;
  final int? fuelType;
  final int? transmission;
  final double? engineSizeLitres;
  final String? colour;
  final int? mileageKm;

  IssueVehicle.fromJson(Json json)
    : make = json.text('make'),
      model = json.text('model'),
      year = json.count('year'),
      fuelType = json.integer('fuelType'),
      transmission = json.integer('transmission'),
      engineSizeLitres = json.decimal('engineSizeLitres'),
      colour = json.str('colour'),
      mileageKm = json.integer('mileageKm');

  String get name => '$make $model ${year == 0 ? '' : year}'.trim();
}

/// A request made to a provider for an issue.
class IssueRequest {
  final String id;
  final int status;

  IssueRequest.fromJson(Json json)
    : id = json.text('id'),
      status = json.count('status');

  /// Statuses from 7 on are finished.
  bool get isActive => status < 7;
}

class Issue {
  final String id;
  final IssueStatus status;
  final DateTime? createdAt;
  final DateTime? expiresAt;
  final String? vehicleId;
  final IssueVehicle? vehicle;
  final String categoryId;
  final String categoryName;
  final String? commonProblemId;
  final String? commonProblemName;
  final String? description;
  final List<String> faultCodes;
  final String? decodeResultId;
  final bool shareDecode;

  /// `0` the provider comes, `1` the customer goes to the workshop.
  final int serviceMode;
  final bool isNow;
  final DateTime? preferredAt;
  final int canDrive;
  final double latitude;
  final double longitude;
  final String? addressText;
  final String countryCode;
  final String? state;
  final String? city;
  final List<String> photoFileIds;
  final List<IssueRequest> requests;

  Issue.fromJson(Json json)
    : id = json.text('id'),
      status = IssueStatus.values[json.count('status').clamp(0, 3)],
      createdAt = json.moment('createdAt'),
      expiresAt = json.moment('expiresAt'),
      vehicleId = json.str('vehicleId'),
      vehicle = json.object('vehicle', IssueVehicle.fromJson),
      categoryId = json.text('categoryId'),
      categoryName = json.text('categoryName'),
      commonProblemId = json.str('commonProblemId'),
      commonProblemName = json.str('commonProblemName'),
      description = json.str('description'),
      faultCodes = json.strings('faultCodes'),
      decodeResultId = json.str('decodeResultId'),
      shareDecode = json.flag('shareDecode'),
      serviceMode = json.count('serviceMode'),
      isNow = json.count('timing') == 0,
      preferredAt = json.moment('preferredAt'),
      canDrive = json.integer('canDrive') ?? 2,
      latitude = json.amount('latitude'),
      longitude = json.amount('longitude'),
      addressText = json.str('addressText'),
      countryCode = json.text('countryCode'),
      state = json.str('state'),
      city = json.str('city'),
      photoFileIds = json.strings('photoFileIds'),
      requests = json.list('requests', IssueRequest.fromJson);

  bool get isOpen => status == IssueStatus.open;

  IssueRequest? get activeRequest =>
      requests.where((r) => r.isActive).firstOrNull;

  String get title =>
      commonProblemName ??
      description ??
      (faultCodes.isEmpty ? categoryName : 'Code ${faultCodes.join(', ')}');
}

/// The part RAPID pays is [subsidyAmount]; the customer owes [customerAmount].
class CallOut {
  final double fee;
  final double subsidyAmount;
  final double customerAmount;
  final String currency;
  final bool isOwed;
  final bool isWaived;

  CallOut.fromJson(Json json, {String? currency})
    : fee = json.amount('fee'),
      subsidyAmount = json.amount('subsidyAmount'),
      customerAmount = json.amount('customerAmount'),
      currency = json.str('currency') ?? currency ?? 'NGN',
      isOwed = json.flag('isOwed'),
      isWaived = json.flag('isWaived');
}

const proofLabels = ['Certified', 'Trade tested', 'Association verified'];
const proofTypes = ['Certificate', 'Trade test', 'Association letter'];

class ProviderMatch {
  final String id;
  final String firstName;
  final String? facePhotoFileId;
  final double? ratingAverage;
  final int ratingCount;
  final int? proofLabel;
  final double latitude;
  final double longitude;
  final int travelMinutes;
  final CallOut? callOut;

  const ProviderMatch._({
    required this.id,
    required this.firstName,
    required this.facePhotoFileId,
    required this.ratingAverage,
    required this.ratingCount,
    required this.proofLabel,
    required this.latitude,
    required this.longitude,
    required this.travelMinutes,
    required this.callOut,
  });

  factory ProviderMatch.fromJson(Json json) => ProviderMatch._(
    id: json.text('id'),
    firstName: json.text('firstName'),
    facePhotoFileId: json.str('facePhotoFileId'),
    ratingAverage: json.decimal('ratingAverage'),
    ratingCount: json.count('ratingCount'),
    proofLabel: json.integer('proofLabel'),
    latitude: json.amount('latitude'),
    longitude: json.amount('longitude'),
    travelMinutes: json.count('travelMinutes'),
    callOut: json.object('callOut', CallOut.fromJson),
  );

  ProviderMatch withCallOut(CallOut? value) => ProviderMatch._(
    id: id,
    firstName: firstName,
    facePhotoFileId: facePhotoFileId,
    ratingAverage: ratingAverage,
    ratingCount: ratingCount,
    proofLabel: proofLabel,
    latitude: latitude,
    longitude: longitude,
    travelMinutes: travelMinutes,
    callOut: value,
  );
}

class Matches {
  final int radiusKm;
  final List<ProviderMatch> providers;

  Matches.fromJson(Json json)
    : radiusKm = json.count('radiusKm'),
      providers = json.list('providers', ProviderMatch.fromJson);
}

class PriceEstimate {
  final bool isAvailable;

  /// `1` means that more details would help.
  final int status;
  final double? low;
  final double? high;
  final String currency;

  PriceEstimate.fromJson(Json json)
    : isAvailable = json.flag('isAvailable'),
      status = json.count('status'),
      low = json.decimal('lowAmount'),
      high = json.decimal('highAmount'),
      currency = json.str('currency') ?? 'NGN';

  bool get hasRange => isAvailable && low != null && high != null;
}
