import 'json.dart';
import 'service_request.dart';

class PublicReview {
  final String id;
  final String firstName;

  /// `2026-12`
  final String month;
  final int rating;
  final String? comment;
  final String? reply;
  final bool isHidden;

  PublicReview.fromJson(Json json)
    : id = json.text('id'),
      firstName = json.text('firstName'),
      month = json.text('month'),
      rating = json.count('rating'),
      comment = json.str('comment'),
      reply = json.str('reply'),
      isHidden = json.flag('isHidden');
}

class ProviderReviews {
  /// Null until there are 3 reviews.
  final double? average;
  final int count;

  /// How many gave 1, 2, 3, 4 and 5.
  final List<int> ratingCounts;
  final List<PublicReview> reviews;

  ProviderReviews.fromJson(Json json)
    : average = json.decimal('average'),
      count = json.count('count'),
      ratingCounts = json
          .strings('ratingCounts')
          .map((e) => int.tryParse(e) ?? 0)
          .toList(),
      reviews = json.list('reviews', PublicReview.fromJson);
}

enum ReportTarget { provider, customer, job, review, message }

const reportTargetLabels = [
  'Provider',
  'Customer',
  'Job',
  'Review',
  'Chat message',
];
const reportReasons = [
  'Fake listing',
  'Bad behaviour',
  'Unsafe',
  'Abusive content',
  'Something else',
];
const reportStatuses = ['Open', 'Being looked at', 'Resolved', 'Dismissed'];

class MyReport {
  final String id;
  final int targetType;
  final int reasonCode;
  final String? details;
  final int status;
  final DateTime? sentAt;

  MyReport.fromJson(Json json)
    : id = json.text('id'),
      targetType = json.count('targetType'),
      reasonCode = json.count('reasonCode'),
      details = json.str('details'),
      status = json.count('status'),
      sentAt = json.moment('sentAt');
}

class BlockedUser {
  final String id;
  final String firstName;
  final DateTime? blockedAt;

  BlockedUser.fromJson(Json json)
    : id = json.text('id'),
      firstName = json.text('firstName'),
      blockedAt = json.moment('blockedAt');
}

class FollowUp {
  final String id;
  final bool isAfterJob;

  // After a job
  final String? requestId;
  final String? categoryName;

  // After a lookup
  final String? code;
  final String? primaryCause;
  final DateTime? happenedAt;

  FollowUp._(this.id, this.isAfterJob, Json job, Json decode)
    : requestId = job.str('requestId'),
      categoryName = job.str('categoryName'),
      code = decode.str('code'),
      primaryCause = decode.str('primaryCause'),
      happenedAt = isAfterJob
          ? job.moment('endedAt')
          : decode.moment('lookedUpAt');

  factory FollowUp.fromJson(Json json) => FollowUp._(
    json.text('id'),
    json.count('type') == 0,
    json['job'] is Json ? json['job'] as Json : const {},
    json['decode'] is Json ? json['decode'] as Json : const {},
  );
}

/// The answer to the training question for one role.
class TrainingConsent {
  final Actor scope;
  final bool? granted;
  final bool shouldAsk;

  TrainingConsent.fromJson(Json json)
    : scope = json.count('scope') == 1 ? Actor.provider : Actor.customer,
      granted = json['granted'] as bool?,
      shouldAsk = json.flag('shouldAsk');
}

class NotificationPreferences {
  final bool chat;
  final bool reminders;
  final bool followUps;

  NotificationPreferences.fromJson(Json json)
    : chat = json.flag('chatPush'),
      reminders = json.flag('remindersPush'),
      followUps = json.flag('followUpPush');
}

enum ChatMessageType { text, photo, system }

class ChatMessage {
  final String requestId;
  final int number;

  /// Null for the system.
  final Actor? sender;
  final ChatMessageType type;
  final String? text;
  final String? fileId;
  final String? clientMessageId;
  final DateTime? sentAt;

  ChatMessage.fromJson(Json json)
    : requestId = json.text('requestId'),
      number = json.count('number'),
      sender = actorOf(json.integer('sender')),
      type = ChatMessageType.values[json.count('type').clamp(0, 2)],
      text = json.str('text'),
      fileId = json.str('fileId'),
      clientMessageId = json.str('clientMessageId'),
      sentAt = json.moment('sentAt');
}

class ChatPage {
  final bool isOpen;
  final int readUpTo;
  final int otherReadUpTo;
  final List<ChatMessage> messages;

  ChatPage.fromJson(Json json)
    : isOpen = json.flag('isOpen'),
      readUpTo = json.count('readUpTo'),
      otherReadUpTo = json.count('otherReadUpTo'),
      messages = json.list('messages', ChatMessage.fromJson);
}

class UnreadChat {
  final String requestId;
  final Actor as;
  final int count;

  const UnreadChat(this.requestId, this.as, this.count);

  UnreadChat.fromJson(Json json)
    : requestId = json.text('requestId'),
      as = actorOf(json.integer('as')) ?? Actor.customer,
      count = json.count('count');
}

/// Where the provider is during a trip.
class ProviderPosition {
  final String requestId;
  final double latitude;
  final double longitude;
  final double? heading;
  final int ageSeconds;
  final bool isArrivalRough;

  /// How far away arriving was when this was sent, or null if unknown. Worked
  /// out from the server's own times, because the phone's clock can be wrong.
  final Duration? untilArrival;

  ProviderPosition.fromJson(Json json)
    : requestId = json.text('requestId'),
      latitude = json.amount('latitude'),
      longitude = json.amount('longitude'),
      heading = json.decimal('heading'),
      ageSeconds = json.count('ageSeconds'),
      isArrivalRough = json.flag('isArrivalRough'),
      untilArrival = _untilArrival(json);

  static Duration? _untilArrival(Json json) {
    final arrives = json.moment('arrivesAt');
    final recorded = json.moment('recordedAt');
    if (arrives == null || recorded == null) return null;
    return arrives.difference(recorded) -
        Duration(seconds: json.count('ageSeconds'));
  }
}
