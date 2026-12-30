import 'issue.dart';
import 'json.dart';

enum RequestStatus {
  requested,
  accepted,
  onTheWay,
  arrived,
  inProgress,
  awaitingConfirmation,
  disputed,
  completed,
  endedWithoutRepair,
  declined,
  expired,
  cancelled;

  static RequestStatus of(int value) =>
      values[value.clamp(0, values.length - 1)];

  bool get isFinished => index >= completed.index;
}

/// Which side of a job someone is on.
enum Actor {
  customer,
  provider;

  Actor get other => this == customer ? provider : customer;
}

Actor? actorOf(int? value) => switch (value) {
  0 => Actor.customer,
  1 => Actor.provider,
  _ => null,
};

/// The names in `allowedActions`, which are also the endpoint names.
enum RequestAction {
  accept,
  decline,
  cancel,
  proposeTime,
  respondToTime,
  startTrip,
  confirmArrival,
  newArrivalCode,
  sendQuote,
  respondToQuote,
  requestStay,
  respondToStay,
  startWork,
  submitRepairReport,
  waiveCallOutFee,
  endWithoutRepair,
  confirmCompletion,
  openDispute;

  String get endpoint => name[0].toUpperCase() + name.substring(1);

  static RequestAction? parse(String value) => values
      .where((a) => a.name.toLowerCase() == value.toLowerCase())
      .firstOrNull;
}

const endReasons = {
  1: 'No longer needed',
  2: 'Chose someone else',
  3: 'Took too long',
  4: 'Too far away',
  5: 'Not available',
  6: 'Wrong service',
  7: 'Price not agreed',
  8: 'Parts unavailable',
  9: "Couldn't reach them",
  10: 'Felt unsafe',
  0: 'Something else',
  // Only received, never offered
  11: 'Account unavailable',
};

const canDriveLabels = ['Can be driven', "Can't be driven", 'Not sure if it drives'];
const partConditions = ['New', 'Used', 'Refurbished'];
const repairActions = [
  'Replaced',
  'Repaired',
  'Cleaned',
  'Adjusted',
  'Reprogrammed',
  'Inspected',
];
const repairResults = ['Fixed', 'Partly fixed', 'Not fixed'];
const disputeReasons = [
  'Not fixed',
  'Overcharged',
  'Damage',
  'Work not done',
  'Something else',
];

/// `quotes[].status` and `lastStay.status`.
enum OfferStatus {
  waiting,
  accepted,
  rejected,
  replaced;

  static OfferStatus of(int value) => values[value.clamp(0, 3)];
}

class RequestListItem {
  final String id;
  final String issueId;
  final RequestStatus status;
  final bool isNow;
  final int serviceMode;
  final String categoryName;
  final String? vehicle;
  final String? name;
  final String? facePhotoFileId;
  final DateTime? sentAt;
  final DateTime? expiresAt;
  final DateTime? agreedAt;
  final DateTime? endedAt;

  RequestListItem.fromJson(Json json)
    : id = json.text('id'),
      issueId = json.text('issueId'),
      status = RequestStatus.of(json.count('status')),
      isNow = json.flag('isNow'),
      serviceMode = json.count('serviceMode'),
      categoryName = json.text('categoryName'),
      vehicle = json.str('vehicle'),
      name = json.str('name'),
      facePhotoFileId = json.str('facePhotoFileId'),
      sentAt = json.moment('sentAt'),
      expiresAt = json.moment('expiresAt'),
      agreedAt = json.moment('agreedAt'),
      endedAt = json.moment('endedAt');
}

class Place {
  final double latitude;
  final double longitude;
  final String? address;

  Place.fromJson(Json json)
    : latitude = json.amount('latitude'),
      longitude = json.amount('longitude'),
      address = json.str('address');
}

class WorkingHours {
  /// `0` is Sunday.
  final int day;

  /// `08:00:00`
  final String opensAt;
  final String closesAt;

  const WorkingHours(this.day, this.opensAt, this.closesAt);

  WorkingHours.fromJson(Json json)
    : day = json.count('day'),
      opensAt = json.text('opensAt'),
      closesAt = json.text('closesAt');

  Json toJson() => {'day': day, 'opensAt': opensAt, 'closesAt': closesAt};
}

class ProviderPhoto {
  final String fileId;

  /// `0` workshop, `1` tools, `2` service vehicle.
  final int type;

  const ProviderPhoto(this.fileId, this.type);

  ProviderPhoto.fromJson(Json json)
    : fileId = json.text('fileId'),
      type = json.count('type');

  Json toJson() => {'fileId': fileId, 'type': type};
}

/// What a customer sees between accepting and the end of the job.
class ProviderDetails {
  final String? bio;
  final int? yearsOfExperience;
  final int completedJobs;
  final List<WorkingHours> workingHours;
  final List<ProviderPhoto> photos;
  final String? phoneNumber;
  final Place? workshop;

  ProviderDetails.fromJson(Json json)
    : bio = json.str('bio'),
      yearsOfExperience = json.integer('yearsOfExperience'),
      completedJobs = json.count('completedJobs'),
      workingHours = json.list('workingHours', WorkingHours.fromJson),
      photos = json.list('photos', ProviderPhoto.fromJson),
      phoneNumber = json.str('phoneNumber'),
      workshop = json.object('workshop', Place.fromJson);
}

class BookedProvider {
  final String id;
  final String firstName;
  final String? facePhotoFileId;
  final double? ratingAverage;
  final int ratingCount;
  final int? proofLabel;
  final String? businessName;
  final ProviderDetails? details;

  BookedProvider.fromJson(Json json)
    : id = json.text('id'),
      firstName = json.text('firstName'),
      facePhotoFileId = json.str('facePhotoFileId'),
      ratingAverage = json.decimal('ratingAverage'),
      ratingCount = json.count('ratingCount'),
      proofLabel = json.integer('proofLabel'),
      businessName = json.str('businessName'),
      details = json.object('details', ProviderDetails.fromJson);
}

class SharedDecode {
  final String code;
  final String? faultDescription;
  final List<String> possibleCauses;

  SharedDecode.fromJson(Json json)
    : code = json.text('code'),
      faultDescription = json.str('faultDescription'),
      possibleCauses = json.strings('possibleCauses');
}

/// The provider's view of the issue.
class Problem {
  final String? commonProblemName;
  final String? description;
  final List<String> photoFileIds;
  final int canDrive;
  final List<String> faultCodes;
  final SharedDecode? decode;
  final double latitude;
  final double longitude;
  final String? state;
  final String? city;

  /// Only after accepting, and only when the provider travels.
  final Place? place;
  final String? plateNumber;

  Problem.fromJson(Json json)
    : commonProblemName = json.str('commonProblemName'),
      description = json.str('description'),
      photoFileIds = json.strings('photoFileIds'),
      canDrive = json.integer('canDrive') ?? 2,
      faultCodes = json.strings('faultCodes'),
      decode = json.object('decode', SharedDecode.fromJson),
      latitude = json.amount('latitude'),
      longitude = json.amount('longitude'),
      state = json.str('state'),
      city = json.str('city'),
      place = json.object('place', Place.fromJson),
      plateNumber = json.str('plateNumber');
}

class QuoteItem {
  final bool isPart;
  final String? componentId;
  final String? componentName;
  final String description;
  final double quantity;
  final double unitPrice;
  final double amount;
  final int? partCondition;

  QuoteItem.fromJson(Json json)
    : isPart = json.count('type') == 1,
      componentId = json.str('componentId'),
      componentName = json.str('componentName'),
      description = json.text('description'),
      quantity = json.amount('quantity'),
      unitPrice = json.amount('unitPrice'),
      amount = json.amount('amount'),
      partCondition = json.integer('partCondition');
}

class Quote {
  final int version;
  final OfferStatus status;
  final double labourAmount;
  final double partsAmount;
  final double totalAmount;
  final String currency;
  final String? note;
  final DateTime? sentAt;
  final String? rejectReason;
  final List<QuoteItem> items;

  /// Customers only. `0` below the usual price, `1` within, `2` above.
  final int? comparison;

  Quote.fromJson(Json json)
    : version = json.count('version'),
      status = OfferStatus.of(json.count('status')),
      labourAmount = json.amount('labourAmount'),
      partsAmount = json.amount('partsAmount'),
      totalAmount = json.amount('totalAmount'),
      currency = json.str('currency') ?? 'NGN',
      note = json.str('note'),
      sentAt = json.moment('sentAt'),
      rejectReason = json.str('rejectReason'),
      items = json.list('items', QuoteItem.fromJson),
      comparison = json.integer('comparison');
}

/// The provider's question to keep the car for longer.
class VehicleStay {
  final int version;
  final OfferStatus status;
  final DateTime? readyAt;
  final String? reason;
  final String? rejectReason;

  VehicleStay.fromJson(Json json)
    : version = json.count('version'),
      status = OfferStatus.of(json.count('status')),
      readyAt = json.moment('readyAt'),
      reason = json.str('reason'),
      rejectReason = json.str('rejectReason');
}

class RepairReportItem {
  final String? componentId;
  final String name;
  final int action;
  final int? partCondition;

  RepairReportItem.fromJson(Json json)
    : componentId = json.str('componentId'),
      name = json.text('name'),
      action = json.count('action'),
      partCondition = json.integer('partCondition');
}

class RepairReport {
  final String? faultComponentId;
  final String? fault;
  final List<RepairReportItem> items;
  final int? decodeVerdict;
  final double labourAmount;
  final double partsAmount;
  final double totalAmount;
  final int result;
  final int? mileageKm;
  final String? partDetails;
  final int? warrantyDays;
  final String? notes;
  final List<String> photoFileIds;
  final DateTime? sentAt;

  RepairReport.fromJson(Json json)
    : faultComponentId = json.str('faultComponentId'),
      fault = json.str('fault'),
      items = json.list('items', RepairReportItem.fromJson),
      decodeVerdict = json.integer('decodeVerdict'),
      labourAmount = json.amount('labourAmount'),
      partsAmount = json.amount('partsAmount'),
      totalAmount = json.amount('totalAmount'),
      result = json.count('result'),
      mileageKm = json.integer('mileageKm'),
      partDetails = json.str('partDetails'),
      warrantyDays = json.integer('warrantyDays'),
      notes = json.str('notes'),
      photoFileIds = json.strings('photoFileIds'),
      sentAt = json.moment('sentAt');
}

class Dispute {
  final int reasonCode;
  final String? details;
  final List<String> photoFileIds;
  final bool isResolved;
  final String? resolutionNote;
  final DateTime? openedAt;

  Dispute.fromJson(Json json)
    : reasonCode = json.count('reasonCode'),
      details = json.str('details'),
      photoFileIds = json.strings('photoFileIds'),
      isResolved = json.count('status') == 1,
      resolutionNote = json.str('resolutionNote'),
      openedAt = json.moment('openedAt');
}

class JobReview {
  final String id;
  final int rating;
  final String? comment;
  final String? reply;
  final bool isHidden;
  final String? hiddenReason;
  final bool canEdit;
  final bool canReply;

  JobReview.fromJson(Json json)
    : id = json.text('id'),
      rating = json.count('rating'),
      comment = json.str('comment'),
      reply = json.str('reply'),
      isHidden = json.flag('isHidden'),
      hiddenReason = json.str('hiddenReason'),
      canEdit = json.flag('canEdit'),
      canReply = json.flag('canReply');
}

class RequestStep {
  final RequestStatus status;
  final DateTime? at;

  RequestStep.fromJson(Json json)
    : status = RequestStatus.of(json.count('status')),
      at = json.moment('at');
}

/// A job as one of the two people sees it. The backend sends a customer and a
/// provider different fields, so [viewer] is read from which ones are there.
class ServiceRequest {
  final String id;
  final String issueId;
  final Actor viewer;
  final RequestStatus status;
  final Set<RequestAction> actions;
  final bool isChatOpen;
  final bool isNow;
  final int serviceMode;
  final DateTime? sentAt;
  final DateTime? expiresAt;
  final DateTime? preferredAt;
  final DateTime? agreedAt;
  final DateTime? proposedAt;

  /// As received, because it has to be sent back exactly.
  final String? proposedAtRaw;
  final Actor? proposedBy;
  final DateTime? completesAt;
  final String categoryName;
  final IssueVehicle? vehicle;
  final String currency;
  final CallOut? callOut;
  final RepairReport? report;
  final Dispute? dispute;
  final JobReview? review;
  final DateTime? staysUntil;
  final VehicleStay? lastStay;
  final Actor? endedBy;
  final int? endReasonCode;
  final String? endReason;
  final DateTime? endedAt;
  final double? customerPaidAmount;
  final List<RequestStep> history;
  final List<Quote> quotes;

  // Customer only
  final BookedProvider? provider;
  final String? arrivalCode;
  final bool arrivalCodeLocked;
  final bool canReview;

  // Provider only
  final String? customerFirstName;
  final String? customerPhoneNumber;
  final Problem? problem;
  final int travelMinutes;
  final bool isCloseToAnotherJob;

  ServiceRequest.fromJson(Json json)
    : id = json.text('id'),
      issueId = json.text('issueId'),
      viewer =
          json.containsKey('problem') || json.containsKey('customerFirstName')
          ? Actor.provider
          : Actor.customer,
      status = RequestStatus.of(json.count('status')),
      actions = json
          .strings('allowedActions')
          .map(RequestAction.parse)
          .nonNulls
          .toSet(),
      isChatOpen = json.flag('isChatOpen'),
      isNow = json.flag('isNow'),
      serviceMode = json.count('serviceMode'),
      sentAt = json.moment('sentAt'),
      expiresAt = json.moment('expiresAt'),
      preferredAt = json.moment('preferredAt'),
      agreedAt = json.moment('agreedAt'),
      proposedAt = json.moment('proposedAt'),
      proposedAtRaw = json.str('proposedAt'),
      proposedBy = actorOf(json.integer('proposedBy')),
      completesAt = json.moment('completesAt'),
      categoryName = json.text('categoryName'),
      vehicle = json.object('vehicle', IssueVehicle.fromJson),
      currency = json.str('currency') ?? 'NGN',
      callOut = json.object(
        'callOut',
        (c) => CallOut.fromJson(c, currency: json.str('currency')),
      ),
      report = json.object('report', RepairReport.fromJson),
      dispute = json.object('dispute', Dispute.fromJson),
      review = json.object('review', JobReview.fromJson),
      staysUntil = json.moment('staysUntil'),
      lastStay = json.object('lastStay', VehicleStay.fromJson),
      endedBy = actorOf(json.integer('endedBy')),
      endReasonCode = json.integer('endReasonCode'),
      endReason = json.str('endReason'),
      endedAt = json.moment('endedAt'),
      customerPaidAmount = json.decimal('customerPaidAmount'),
      history = json.list('history', RequestStep.fromJson),
      quotes = json.list('quotes', Quote.fromJson)
        ..sort((a, b) => b.version.compareTo(a.version)),
      provider = json.object('provider', BookedProvider.fromJson),
      arrivalCode = json.str('arrivalCode'),
      arrivalCodeLocked = json.flag('arrivalCodeLocked'),
      canReview = json.flag('canReview'),
      customerFirstName = json.str('customerFirstName'),
      customerPhoneNumber = json.str('customerPhoneNumber'),
      problem = json.object('problem', Problem.fromJson),
      travelMinutes = json.count('travelMinutes'),
      isCloseToAnotherJob = json.flag('isCloseToAnotherJob');

  bool get isProviderView => viewer == Actor.provider;

  /// The provider travels to the customer.
  bool get isVisit => serviceMode == 0;

  bool can(RequestAction action) => actions.contains(action);

  Quote? get latestQuote => quotes.firstOrNull;

  Quote? get acceptedQuote =>
      quotes.where((q) => q.status == OfferStatus.accepted).firstOrNull;

  String get otherName =>
      (isProviderView ? customerFirstName : provider?.firstName) ??
      (isProviderView ? 'the customer' : 'the provider');

  String? get otherPhone =>
      isProviderView ? customerPhoneNumber : provider?.details?.phoneNumber;
}
