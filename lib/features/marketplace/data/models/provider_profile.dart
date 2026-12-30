import 'json.dart';
import 'service_request.dart';

enum ProviderStatus {
  draft,
  submitted,
  approved,
  changesRequested,
  rejected,
  suspended;

  static ProviderStatus of(int value) => values[value.clamp(0, 5)];
}

/// `0` waiting, `1` approved, `2` rejected.
enum ReviewStatus {
  waiting,
  approved,
  rejected;

  static ReviewStatus of(int value) => values[value.clamp(0, 2)];
}

const identityDocumentTypes = [
  'NIN',
  'Passport',
  "Driver's licence",
  "Voter's card",
  'Other government ID',
];
const providerPhotoTypes = ['Workshop', 'Tools', 'Service vehicle'];
const workModes = ['At my workshop', 'I travel to customers', 'Both'];

class IdentityDocument {
  final int type;
  final String countryCode;
  final String? frontFileId;
  final String? backFileId;
  final DateTime? expiresOn;

  IdentityDocument.fromJson(Json json)
    : type = json.count('type'),
      countryCode = json.text('countryCode'),
      frontFileId = json.str('frontFileId'),
      backFileId = json.str('backFileId'),
      expiresOn = json.day('expiresOn');
}

class Proof {
  final int type;
  final String fileId;
  final String? issuedBy;
  final DateTime? issuedOn;
  final DateTime? expiresOn;

  const Proof({
    required this.type,
    required this.fileId,
    this.issuedBy,
    this.issuedOn,
    this.expiresOn,
  });

  Proof.fromJson(Json json)
    : type = json.count('type'),
      fileId = json.text('fileId'),
      issuedBy = json.str('issuedBy'),
      issuedOn = json.day('issuedOn'),
      expiresOn = json.day('expiresOn');

  Json toJson() => {
    'type': type,
    'fileId': fileId,
    'issuedBy': issuedBy,
    'issuedOn': issuedOn == null ? null : dayToJson(issuedOn!),
    'expiresOn': expiresOn == null ? null : dayToJson(expiresOn!),
  };
}

class ProviderService {
  /// Names this item. The category itself is [categoryId].
  final String id;
  final String categoryId;
  final String name;
  final ReviewStatus status;
  final String? reason;
  final List<Proof> proofs;

  ProviderService.fromJson(Json json)
    : id = json.text('id'),
      categoryId = json.text('categoryId'),
      name = json.text('name'),
      status = ReviewStatus.of(json.count('status')),
      reason = json.str('reason'),
      proofs = json.list('proofs', Proof.fromJson);
}

class ProviderChange {
  final ReviewStatus status;
  final String? reason;
  final DateTime? requestedAt;

  /// The names of the fields that were changed.
  final List<String> fields;

  ProviderChange.fromJson(Json json)
    : status = ReviewStatus.of(json.count('status')),
      reason = json.str('reason'),
      requestedAt = json.moment('requestedAt'),
      fields = [
        for (final entry
            in (json['changes'] is Json ? json['changes'] as Json : const {})
                .entries)
          if (entry.value != null) entry.key as String,
      ];
}

class ProviderProfile {
  final String id;
  final ProviderStatus status;
  final String? statusReason;
  final List<String> missing;
  final String? legalFirstName;
  final String? legalLastName;
  final String? businessName;
  final String? phoneNumber;
  final String? facePhotoFileId;
  final String? bio;
  final int? yearsOfExperience;
  final String? countryCode;
  final String? state;
  final String? city;
  final String? addressLine;
  final double? latitude;
  final double? longitude;
  final int? workMode;
  final int? serviceRadiusKm;
  final double? callOutFee;
  final String? currency;
  final String? termsVersion;
  final bool isAvailable;
  final DateTime? availableUntil;
  final double? ratingAverage;
  final int ratingCount;
  final int completedJobs;
  final IdentityDocument? identityDocument;
  final List<ProviderService> services;
  final List<ProviderPhoto> photos;
  final List<WorkingHours> workingHours;
  final ProviderChange? lastChange;

  ProviderProfile.fromJson(Json json)
    : id = json.text('id'),
      status = ProviderStatus.of(json.count('status')),
      statusReason = json.str('statusReason'),
      missing = json.strings('missing'),
      legalFirstName = json.str('legalFirstName'),
      legalLastName = json.str('legalLastName'),
      businessName = json.str('businessName'),
      phoneNumber = json.str('phoneNumber'),
      facePhotoFileId = json.str('facePhotoFileId'),
      bio = json.str('bio'),
      yearsOfExperience = json.integer('yearsOfExperience'),
      countryCode = json.str('countryCode'),
      state = json.str('state'),
      city = json.str('city'),
      addressLine = json.str('addressLine'),
      latitude = json.decimal('latitude'),
      longitude = json.decimal('longitude'),
      workMode = json.integer('workMode'),
      serviceRadiusKm = json.integer('serviceRadiusKm'),
      callOutFee = json.decimal('callOutFee'),
      currency = json.str('currency'),
      termsVersion = json.str('termsVersion'),
      isAvailable = json.flag('isAvailable'),
      availableUntil = json.moment('availableUntil'),
      ratingAverage = json.decimal('ratingAverage'),
      ratingCount = json.count('ratingCount'),
      completedJobs = json.count('completedJobs'),
      identityDocument = json.object(
        'identityDocument',
        IdentityDocument.fromJson,
      ),
      services = json.list('categories', ProviderService.fromJson),
      photos = json.list('photos', ProviderPhoto.fromJson),
      workingHours = json.list('workingHours', WorkingHours.fromJson),
      lastChange = json.object('lastChange', ProviderChange.fromJson);

  /// The profile can be filled in and sent.
  bool get canSubmit =>
      status == ProviderStatus.draft ||
      status == ProviderStatus.changesRequested;

  /// Nothing can be edited while an admin looks at it, or after a refusal.
  bool get canEdit => canSubmit || isApproved;

  bool get isApproved => status == ProviderStatus.approved;

  bool get hasPendingChange => lastChange?.status == ReviewStatus.waiting;

  String get displayName =>
      businessName ??
      [legalFirstName, legalLastName].nonNulls.join(' ').trim();
}

class SavedProvider {
  final List<String> queued;
  final ProviderProfile profile;

  SavedProvider.fromJson(Json json)
    : queued = json.strings('queued'),
      profile = ProviderProfile.fromJson(
        json['provider'] is Json ? json['provider'] as Json : const {},
      );
}

enum PayoutAccountStatus {
  waitingForCode,
  inReview,
  active,
  rejected,
  replaced;

  static PayoutAccountStatus of(int value) => values[value.clamp(0, 4)];
}

class PayoutAccount {
  final String bankName;
  final String accountName;
  final String lastFour;
  final PayoutAccountStatus status;
  final String? reason;

  PayoutAccount.fromJson(Json json)
    : bankName = json.text('bankName'),
      accountName = json.text('accountName'),
      lastFour = json.text('lastFour'),
      status = PayoutAccountStatus.of(json.count('status')),
      reason = json.str('reason');
}

class PayoutAccounts {
  final PayoutAccount? current;
  final PayoutAccount? change;

  PayoutAccounts.fromJson(Json json)
    : current = json.object('account', PayoutAccount.fromJson),
      change = json.object('change', PayoutAccount.fromJson);
}

class EarningsTotal {
  final String currency;
  final double owed;
  final double held;
  final double paid;

  EarningsTotal.fromJson(Json json)
    : currency = json.str('currency') ?? 'NGN',
      owed = json.amount('owed'),
      held = json.amount('held'),
      paid = json.amount('paid');
}

class Payout {
  final String id;
  final String? requestId;
  final double amount;
  final String currency;

  /// `0` to be paid, `1` under review, `2` paid, `3` cancelled.
  final int status;
  final DateTime? earnedAt;
  final DateTime? paidAt;
  final String? transferReference;

  Payout.fromJson(Json json)
    : id = json.text('id'),
      requestId = json.str('requestId'),
      amount = json.amount('amount'),
      currency = json.str('currency') ?? 'NGN',
      status = json.count('status'),
      earnedAt = json.moment('earnedAt'),
      paidAt = json.moment('paidAt'),
      transferReference = json.str('transferReference');
}

class Earnings {
  final List<EarningsTotal> totals;
  final List<Payout> payouts;

  Earnings.fromJson(Json json)
    : totals = json.list('totals', EarningsTotal.fromJson),
      payouts = json.list('payouts', Payout.fromJson);
}
