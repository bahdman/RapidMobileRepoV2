import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rapid_app/features/marketplace/data/models/service_request.dart';
import 'package:rapid_app/features/marketplace/presentation/job/job_actions.dart';
import 'package:rapid_app/features/marketplace/presentation/job/job_screen.dart';

import 'marketplace_test_helpers.dart';

void main() {
  late Json job;
  late FakeApi api;

  Future<void> open(
    WidgetTester tester, {
    bool isDark = false,
    Size size = const Size(430, 932),
  }) async {
    api = FakeApi({'ServiceRequest/GetRequest/job-1': (_) => job, ...?extra});
    await pumpScreen(
      tester,
      await newMarketplace(api),
      api,
      const JobScreen(id: 'job-1'),
      isDark: isDark,
      size: size,
    );
  }

  setUp(() => extra = null);

  for (final isDark in [false, true]) {
    testWidgets('every status fits on a small phone, dark: $isDark', (
      tester,
    ) async {
      for (final status in RequestStatus.values) {
        for (final view in [customerJob, providerJob]) {
          job = view(
            status: status.index,
            actions: [
              for (final action in RequestAction.values) action.endpoint,
            ],
            more: {
              'quotes': [quoteJson(version: 2), quoteJson(status: 2)],
              'report': reportJson,
              'arrivalCode': '4821',
              'proposedAt': inMinutes(300),
              'proposedBy': 1,
              'lastStay': {
                'version': 1,
                'status': 0,
                'readyAt': inMinutes(3000),
                'reason': 'The part arrives on Thursday',
              },
              'dispute': {
                'reasonCode': 0,
                'details': 'It still shakes',
                'photoFileIds': <String>[],
                'status': 1,
                'resolutionNote': 'Settled with both people',
                'openedAt': inMinutes(-1),
              },
              'review': {
                'id': 'review-1',
                'rating': 4,
                'comment': 'Quick and friendly',
                'canEdit': true,
                'canReply': true,
              },
            },
          );
          await open(tester, isDark: isDark, size: const Size(360, 640));
          expect(find.byType(JobScreen), findsOneWidget);
          // Builds the rest of the list as well
          await tester.fling(
            find.byType(ListView).first,
            const Offset(0, -4000),
            4000,
          );
          await settle(tester);
          expect(tester.takeException(), isNull, reason: '$status');
          await close(tester);
        }
      }
    });
  }

  testWidgets('offers the allowed actions and no others', (tester) async {
    job = providerJob(status: 1, actions: ['StartTrip', 'Cancel']);
    await open(tester);
    expect(find.text('Start trip'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Cancel the job'), 300);
    final request = ServiceRequest.fromJson(job);
    for (final action in RequestAction.values.where((a) => !request.can(a))) {
      expect(
        find.text(actionLabel(action, request)),
        findsNothing,
        reason: action.name,
      );
    }
    await close(tester);
  });

  testWidgets('answers the version of the quote that is shown', (tester) async {
    job = customerJob(
      status: 3,
      actions: ['RespondToQuote', 'EndWithoutRepair'],
      more: {
        'quotes': [quoteJson(version: 3)],
      },
    );
    extra = {
      'ServiceRequest/RespondToQuote/job-1': (_) => job = customerJob(
        status: 3,
        actions: ['EndWithoutRepair'],
        more: {
          'quotes': [quoteJson(version: 3, status: 1)],
        },
      ),
    };
    await open(tester);
    expect(find.text('Above the usual price'), findsOneWidget);
    await scrollAndTap(tester, find.text('Accept'));
    expect(api.last('ServiceRequest/RespondToQuote/job-1')!.body, {
      'version': 3,
      'accept': true,
    });
    expect(find.text('Accepted', skipOffstage: false), findsOneWidget);
    await close(tester);
  });

  testWidgets('a provider never sees the price comparison', (tester) async {
    job = providerJob(
      status: 3,
      actions: ['SendQuote'],
      more: {
        'quotes': [quoteJson(comparison: null)],
      },
    );
    await open(tester);
    expect(find.textContaining('usual price'), findsNothing);
    await close(tester);
  });

  testWidgets('shows the job from a 409 instead of the old one', (
    tester,
  ) async {
    job = providerJob();
    extra = {
      'ServiceRequest/Accept/job-1': (_) => throw apiError(
        409,
        code: 'REQUEST_STATUS_INVALID',
        data: providerJob(status: 11, actions: []),
      ),
    };
    await open(tester);
    await tester.tap(find.text('Accept'));
    await settle(tester);
    expect(find.text('Job cancelled'), findsOneWidget);
    expect(find.text('Accept'), findsNothing);
    await close(tester);
  });

  testWidgets('a provider needs a reason to cancel', (tester) async {
    job = providerJob(status: 1, actions: ['Cancel']);
    extra = {
      'ServiceRequest/Cancel/job-1': (_) =>
          job = providerJob(status: 11, actions: []),
    };
    await open(tester);
    await scrollAndTap(tester, find.text('Cancel the job'));
    final button = find.text('Cancel the job').last;
    await tester.tap(button);
    await settle(tester);
    expect(api.last('ServiceRequest/Cancel/job-1'), isNull);
    expect(find.text('Account unavailable'), findsNothing);

    await tester.tap(find.text('Not available'));
    await tester.pump();
    await tester.tap(find.text('Cancel the job').last);
    await settle(tester);
    expect(api.last('ServiceRequest/Cancel/job-1')!.body, {'reasonCode': 5});
    await close(tester);
  });

  testWidgets('a wrong arrival code can be tried again', (tester) async {
    job = providerJob(status: 2, actions: ['ConfirmArrival']);
    var attempts = 0;
    extra = {
      'ServiceRequest/ConfirmArrival/job-1': (_) {
        if (attempts++ == 0) throw apiError(400, code: 'ARRIVAL_CODE_INVALID');
        return job = providerJob(status: 3, actions: ['SendQuote']);
      },
    };
    await open(tester);
    await tester.tap(find.text('I have arrived'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), '1111');
    await tester.pump();
    await tester.tap(find.text('Confirm arrival'));
    await settle(tester);
    expect(find.text('Confirm arrival'), findsOneWidget, reason: 'still open');
    await tester.enterText(find.byType(TextField), '4821');
    await tester.pump();
    await tester.tap(find.text('Confirm arrival'));
    await settle(tester);
    expect(find.text('You are together'), findsOneWidget);
    expect(find.text('Send a quote'), findsOneWidget);
    await close(tester);
  });

  testWidgets('warns that confirming ends the contact', (tester) async {
    job = customerJob(
      status: 5,
      actions: ['ConfirmCompletion', 'OpenDispute'],
      more: {'report': reportJson},
    );
    extra = {
      'ServiceRequest/ConfirmCompletion/job-1': (_) => job = customerJob(
        status: 7,
        actions: [],
        more: {'report': reportJson, 'canReview': true},
      ),
    };
    await open(tester);
    await tester.tap(find.text("Confirm it's done"));
    await settle(tester);
    expect(find.textContaining('no longer chat with or call'), findsOneWidget);
    await tester.tap(find.text('Yes, the job is done'));
    await settle(tester);
    expect(
      api.last('ServiceRequest/ConfirmCompletion/job-1')!.body,
      <String, dynamic>{},
    );
    expect(find.text('How was Chidi?'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a declined customer goes back to the matches', (tester) async {
    job = customerJob(status: 9, actions: []);
    await open(tester);
    await tester.tap(find.text('Ask another provider'));
    await settle(tester);
    expect(find.text('at /problem/issue-1'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a job that is not theirs offers a way back', (tester) async {
    job = customerJob();
    extra = {'ServiceRequest/GetRequest/job-1': (_) => throw apiError(404)};
    await open(tester);
    expect(find.text('This job is no longer available'), findsOneWidget);
    await close(tester);
  });
}

/// Handlers of the running test, on top of the job itself.
Map<String, Object? Function(Call call)>? extra;
