import 'package:flutter_test/flutter_test.dart';
import 'package:rapid_app/features/marketplace/data/models/service_request.dart';
import 'package:rapid_app/features/marketplace/data/models/social.dart';
import 'package:rapid_app/features/marketplace/data/services/file_service.dart';
import 'package:rapid_app/features/marketplace/marketplace_navigation.dart';
import 'package:rapid_app/features/marketplace/presentation/common/phone_sheet.dart';
import 'package:rapid_app/features/marketplace/presentation/job/job_actions.dart';
import 'package:rapid_app/features/marketplace/presentation/job/job_status.dart';
import 'package:rapid_app/features/marketplace/presentation/job/tracking_card.dart';
import 'package:rapid_app/features/marketplace/presentation/provider/sections.dart';
import 'package:rapid_app/features/marketplace/presentation/widgets/format.dart';

import 'marketplace_test_helpers.dart';

void main() {
  ServiceRequest customer(int status, List<String> actions, [Json? more]) =>
      ServiceRequest.fromJson(
        customerJob(status: status, actions: actions, more: more ?? const {}),
      );
  ServiceRequest provider(int status, List<String> actions, [Json? more]) =>
      ServiceRequest.fromJson(
        providerJob(status: status, actions: actions, more: more ?? const {}),
      );

  test('knows whose view of a job it is', () {
    expect(customer(1, []).viewer, Actor.customer);
    expect(customer(1, []).otherName, 'Chidi');
    expect(provider(1, []).viewer, Actor.provider);
    expect(provider(1, []).otherName, 'Ada');
  });

  test('reads every action the backend names, in any case', () {
    for (final action in RequestAction.values) {
      expect(RequestAction.parse(action.endpoint), action);
      expect(RequestAction.parse(action.name), action);
    }
    expect(provider(0, ['SomethingNew', 'Accept']).actions, {
      RequestAction.accept,
    });
  });

  test('the main button is the step that moves the job on', () {
    expect(
      primaryAction(provider(0, ['Accept', 'Decline'])),
      RequestAction.accept,
    );
    expect(
      secondaryAction(provider(0, ['Accept', 'Decline'])),
      RequestAction.decline,
    );
    final waiting = provider(
      3,
      ['SendQuote', 'EndWithoutRepair'],
      {
        'quotes': [quoteJson()],
      },
    );
    expect(
      primaryAction(waiting),
      isNull,
      reason: 'the customer answers first',
    );
    final corrected = provider(
      5,
      ['SubmitRepairReport'],
      {'report': reportJson},
    );
    expect(primaryAction(corrected), isNull);
    final done = customer(5, ['ConfirmCompletion', 'OpenDispute']);
    expect(primaryAction(done), RequestAction.confirmCompletion);
    expect(secondaryAction(done), RequestAction.openDispute);
    expect(primaryAction(customer(1, ['Cancel'])), isNull);
  });

  test('every status has something to say to both people', () {
    for (final status in RequestStatus.values) {
      for (final job in [
        customer(status.index, []),
        provider(status.index, []),
      ]) {
        expect(statusView(job).title, isNotEmpty);
      }
    }
    final cancelled = customer(11, [], {
      'endedBy': 1,
      'endReasonCode': 8,
      'endReason': 'Sold out',
    });
    expect(statusView(cancelled).text, 'Chidi: Parts unavailable. Sold out');
  });

  test('a proposed time goes back exactly as it came', () {
    const raw = '2027-01-05T08:00:00.1234567Z';
    expect(customer(1, [], {'proposedAt': raw}).proposedAtRaw, raw);
  });

  test('arrival is counted without the clock of the phone', () {
    final position = ProviderPosition.fromJson({
      'requestId': 'job-1',
      'latitude': 6.6,
      'longitude': 3.3,
      'recordedAt': '2020-01-01T10:00:00Z',
      'arrivesAt': '2020-01-01T10:20:00Z',
      'ageSeconds': 60,
      'isArrivalRough': false,
    });
    expect(arrivalText(position, Duration.zero), 'Arrives in about 19 minutes');
    expect(arrivalText(position, const Duration(minutes: 30)), 'Arriving soon');
  });

  group('notifications', () {
    test('open the right side of the app', () {
      final quote = notificationTarget('quote_received', 'job-1')!;
      expect(quote.audience, Actor.customer);
      expect(quote.location, '/job/job-1');
      expect(
        notificationTarget('service_request_new', 'job-1')!.audience,
        Actor.provider,
      );
      final chat = notificationTarget('chat_message', 'job-1', 'provider')!;
      expect(chat.audience, Actor.provider);
      expect(chat.location, '/job/job-1/chat');
      expect(
        notificationTarget('follow_up', 'f-1')!.location,
        '/follow-up/f-1',
      );
      expect(notificationTarget('payout_sent', 'x')!.isTab, isTrue);
    });

    test('leave the others alone', () {
      expect(notificationTarget('info', 'x'), isNull);
      expect(notificationTarget(null, null), isNull);
      expect(notificationTarget('quote_received', null), isNull);
    });
  });

  test('money and phone numbers', () {
    expect(money(39000, 'NGN'), '₦39,000');
    expect(money(12.5, 'NGN'), '₦12.50');
    expect(normalisePhone('0801 234 5678'), '+2348012345678');
    expect(normalisePhone('+44 20 7946 0958'), '+442079460958');
    expect(normalisePhone('12'), isNull);
  });

  test('files are recognised by their content', () {
    expect(sniffFileType([0xFF, 0xD8, 0xFF, 0xE0]), 'jpeg');
    expect(sniffFileType('%PDF-1.7'.codeUnits), 'pdf');
    expect(sniffFileType('....ftypheic'.codeUnits), isNull);
  });

  test('every missing part of a provider profile has a screen', () {
    for (final name in missingLabels.keys) {
      expect(
        ProviderSection.values.where((s) => s.covers.contains(name)),
        hasLength(1),
        reason: name,
      );
    }
    expect(changedOnly({'a': 1, 'b': 2}, {'a': 1, 'b': 3}), {'b': 3});
  });
}
