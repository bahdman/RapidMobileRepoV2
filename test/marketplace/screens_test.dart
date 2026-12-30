import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rapid_app/core/models/issue.dart';
import 'package:rapid_app/features/marketplace/data/models/provider_profile.dart';
import 'package:rapid_app/features/marketplace/presentation/chat/chat_screen.dart';
import 'package:rapid_app/features/marketplace/presentation/common/reviews_screen.dart';
import 'package:rapid_app/features/marketplace/presentation/common/safety_screens.dart';
import 'package:rapid_app/features/marketplace/presentation/customer/describe_problem_screen.dart';
import 'package:rapid_app/features/marketplace/presentation/customer/find_provider_card.dart';
import 'package:rapid_app/features/marketplace/presentation/customer/follow_up_screen.dart';
import 'package:rapid_app/features/marketplace/presentation/customer/home_cards.dart';
import 'package:rapid_app/features/marketplace/presentation/customer/problem_screen.dart';
import 'package:rapid_app/features/marketplace/presentation/customer/repairs_screen.dart';
import 'package:rapid_app/features/marketplace/presentation/customer/vehicles_screen.dart';
import 'package:rapid_app/features/marketplace/presentation/provider/become_provider_screen.dart';
import 'package:rapid_app/features/marketplace/presentation/provider/incoming_request.dart';
import 'package:rapid_app/features/marketplace/presentation/provider/provider_tabs.dart';
import 'package:rapid_app/features/marketplace/presentation/provider/sections.dart';

import 'marketplace_test_helpers.dart';

/// A backend with something of everything in it.
FakeApi fullApi([Map<String, Object? Function(Call call)> more = const {}]) =>
    FakeApi({
      'Vehicle/GetVehicles': (_) => [
        {
          ...vehicleJson,
          'id': 'vehicle-1',
          'segment': 1,
          'plateNumber': 'ABC-123DE',
        },
      ],
      'ServiceCatalogue/GetCategories': (_) => [
        {
          'id': 'cat-1',
          'code': 'MECHANIC',
          'name': 'Mechanic and repair workshop',
          'description': 'Engine, brakes and more',
          'sortOrder': 1,
        },
      ],
      'ServiceCatalogue/GetCommonProblems': (_) => [
        {'id': 'p-1', 'name': 'Engine misfire', 'categoryId': 'cat-1'},
      ],
      'Issue/GetIssues': (_) => [issueJson],
      'Issue/GetIssue/issue-1': (_) => issueJson,
      'Issue/GetMatches/issue-1': (_) => {
        'radiusKm': 25,
        'providers': [
          {
            'id': 'provider-1',
            'firstName': 'Chidi',
            'ratingAverage': null,
            'ratingCount': 2,
            'proofLabel': 0,
            'latitude': 6.6,
            'longitude': 3.35,
            'travelMinutes': 18,
            'callOut': {
              'fee': 5000,
              'subsidyAmount': 2000,
              'customerAmount': 3000,
              'currency': 'NGN',
            },
          },
        ],
      },
      'Issue/GetEstimate/issue-1': (_) => {
        'isAvailable': true,
        'status': 0,
        'lowAmount': 20000,
        'highAmount': 45000,
        'currency': 'NGN',
      },
      'ServiceRequest/GetRequests': (_) => [
        for (var status = 0; status < 12; status++)
          listItem(id: 'job-$status', status: status),
      ],
      'ServiceRequest/GetRequest/job-1': (_) => customerJob(),
      'Chat/GetMessages/job-1': (_) => {
        'isOpen': true,
        'readUpTo': 0,
        'otherReadUpTo': 3,
        'messages': [
          for (final (number, sender, text) in const [
            (1, 3, 'Chidi accepted the job'),
            (2, 1, 'I am at the gate'),
            (3, 0, 'Coming'),
          ])
            {
              'requestId': 'job-1',
              'number': number,
              'sender': sender,
              'type': sender == 3 ? 2 : 0,
              'text': text,
              'sentAt': inMinutes(-5),
            },
        ],
      },
      'Chat/MarkRead/job-1': (_) => null,
      'FollowUp/GetPending': (_) => [
        {
          'id': 'follow-1',
          'type': 0,
          'job': {
            'requestId': 'job-1',
            'categoryName': 'Mechanic and repair workshop',
            'endedAt': inMinutes(-20000),
          },
        },
        {
          'id': 'follow-2',
          'type': 1,
          'decode': {
            'code': 'P0301',
            'primaryCause': 'Worn spark plug',
            'lookedUpAt': inMinutes(-20000),
          },
        },
      ],
      'TrainingConsent/GetConsent': (_) => [
        {'scope': 0, 'granted': false, 'shouldAsk': false},
        {'scope': 1, 'granted': null, 'shouldAsk': true},
      ],
      'Review/GetProviderReviews/*': (_) => {
        'average': 4.3,
        'count': 12,
        'ratingCounts': [0, 1, 1, 4, 6],
        'reviews': [
          {
            'id': 'review-1',
            'firstName': 'Ada',
            'month': '2026-12',
            'rating': 5,
            'comment': 'Quick and friendly',
          },
        ],
      },
      'Report/GetMyReports': (_) => [
        {
          'id': 'report-1',
          'targetType': 4,
          'reasonCode': 3,
          'status': 1,
          'sentAt': inMinutes(-100),
        },
      ],
      'Block/GetBlocked': (_) => [
        {'id': 'block-1', 'firstName': 'Ada', 'blockedAt': inMinutes(-100)},
      ],
      'Provider/GetMyProvider': (_) => providerJson(),
      'PayoutAccount/GetAccount': (_) => {
        'account': {
          'bankName': 'GTBank',
          'accountName': 'Chidi Obi',
          'lastFour': '6789',
          'status': 2,
        },
        'change': {
          'bankName': 'Access Bank',
          'accountName': 'Chidi Obi',
          'lastFour': '1111',
          'status': 1,
        },
      },
      'Payout/GetMyPayouts': (_) => {
        'totals': [
          {'currency': 'NGN', 'owed': 2000, 'held': 1000, 'paid': 6000000},
        ],
        'payouts': [
          for (var status = 0; status < 4; status++)
            {
              'id': 'payout-$status',
              'requestId': 'job-1',
              'amount': 2000,
              'currency': 'NGN',
              'status': status,
              'earnedAt': inMinutes(-100),
            },
        ],
      },
      ...more,
    });

void main() {
  final screens = <String, Widget>{
    'vehicles': const VehiclesScreen(),
    'describe': const DescribeProblemScreen(),
    'problem': const ProblemScreen(issueId: 'issue-1'),
    'repairs': const RepairsScreen(),
    'home cards': const Scaffold(
      body: SingleChildScrollView(child: MarketplaceHomeCards()),
    ),
    'follow-up on a job': const FollowUpScreen(id: 'follow-1'),
    'follow-up on a code': const FollowUpScreen(id: 'follow-2'),
    'chat': const ChatScreen(requestId: 'job-1'),
    'reviews': const ReviewsScreen(providerId: 'provider-1', isMine: true),
    'reports': const MyReportsScreen(),
    'blocked': const BlockedPeopleScreen(),
    'become a provider': const BecomeProviderScreen(),
    'provider home': const ProviderHomeScreen(),
    'provider jobs': const ProviderJobsScreen(),
    'provider earnings': const ProviderEarningsScreen(),
    'provider profile': const ProviderProfileScreen(),
    'find a provider': const Scaffold(
      body: SingleChildScrollView(
        child: FindProviderCard(
          DiagnosticIssue(
            code: 'P0301',
            title: 'Misfire',
            severity: DiagnosticSeverity.critical,
            description: '',
            recommendedAction: '',
            estimatedCost: '',
            possibleCauses: [],
          ),
        ),
      ),
    ),
    for (final section in ProviderSection.values)
      'section ${section.name}': ProviderSectionScreen(section: section),
  };

  for (final MapEntry(key: name, value: screen) in screens.entries) {
    testWidgets('$name shows its content without errors', (tester) async {
      for (final (size, isDark) in const [
        (Size(430, 932), false),
        (Size(360, 640), true),
      ]) {
        final api = fullApi();
        final market = await newMarketplace(api);
        await market.provider.load();
        await pumpScreen(
          tester,
          market,
          api,
          screen,
          isDark: isDark,
          size: size,
        );
        expect(tester.takeException(), isNull);
        expect(find.text("That didn't load"), findsNothing);
        final lists = find.byType(Scrollable);
        if (lists.evaluate().isNotEmpty) {
          await tester.fling(lists.first, const Offset(0, -2000), 3000);
          await settle(tester);
          expect(tester.takeException(), isNull);
        }
        await close(tester);
        market.provider.reset();
      }
    });
  }

  testWidgets('every provider tab leads back to the customer side', (
    tester,
  ) async {
    for (final screen in const [
      ProviderHomeScreen(),
      ProviderJobsScreen(),
      ProviderEarningsScreen(),
      ProviderProfileScreen(),
    ]) {
      final api = fullApi();
      final market = await newMarketplace(api);
      await market.prefs.setProviderMode(true);
      await market.provider.load();
      await pumpScreen(tester, market, api, screen);
      await tester.tap(find.bySemanticsLabel('Switch to customer').first);
      await settle(tester);
      expect(find.text('at /home'), findsOneWidget);
      expect(market.prefs.isProviderMode(), isFalse);
      await close(tester);
    }
  });

  testWidgets('only providers get the switch on Repairs', (tester) async {
    for (final isProvider in [true, false]) {
      final api = fullApi({
        if (!isProvider)
          'Provider/GetMyProvider': (_) =>
              throw apiError(404, code: 'PROVIDER_NOT_FOUND'),
      });
      final market = await newMarketplace(api);
      await market.provider.load();
      await pumpScreen(tester, market, api, const RepairsScreen());
      expect(
        find.bySemanticsLabel('Switch to provider'),
        isProvider ? findsOneWidget : findsNothing,
      );
      await close(tester);
    }
  });

  testWidgets('an unfinished profile continues with what is missing', (
    tester,
  ) async {
    final api = fullApi({
      'Provider/GetMyProvider': (_) =>
          providerJson(status: 0, missing: ['category']),
    });
    final market = await newMarketplace(api);
    await market.provider.load();
    await pumpScreen(tester, market, api, const ProviderHomeScreen());
    final next = find.text('Continue: Services');
    await tester.ensureVisible(next);
    await tester.pump();
    await tester.tap(next);
    await settle(tester);
    expect(find.text('at /provider-section/services'), findsOneWidget);
    await close(tester);
  });

  testWidgets('every provider status has its own home', (tester) async {
    for (final (status, text) in const [
      (ProviderStatus.draft, 'Finish your profile'),
      (ProviderStatus.submitted, 'We are reviewing your details'),
      (ProviderStatus.approved, "You're offline"),
      (ProviderStatus.changesRequested, 'RAPID needs a change'),
      (ProviderStatus.rejected, 'Your profile was not approved'),
      (ProviderStatus.suspended, 'Your profile is suspended'),
    ]) {
      final api = fullApi({
        'Provider/GetMyProvider': (_) => providerJson(
          status: status.index,
          missing: ['terms', 'category'],
          more: {'statusReason': 'The photo is not clear'},
        ),
      });
      final market = await newMarketplace(api);
      await market.provider.load();
      await pumpScreen(tester, market, api, const ProviderHomeScreen());
      expect(find.text(text), findsOneWidget);
      expect(tester.takeException(), isNull);
      await close(tester);
    }
  });

  testWidgets('a changed call-out fee is shown and agreed again', (
    tester,
  ) async {
    var attempts = 0;
    final api = fullApi({
      'ServiceRequest/SendRequest': (_) {
        if (attempts++ > 0) return customerJob(status: 0);
        throw apiError(
          409,
          code: 'CALL_OUT_FEE_CHANGED',
          data: {
            'callOut': {
              'fee': 5000,
              'subsidyAmount': 0,
              'customerAmount': 5000,
              'currency': 'NGN',
            },
          },
        );
      },
    });
    final market = await newMarketplace(api);
    await pumpScreen(
      tester,
      market,
      api,
      const ProblemScreen(issueId: 'issue-1'),
    );
    await scrollAndTap(tester, find.text('Chidi'));
    await tester.tap(find.text('Send request'));
    await settle(tester);
    expect(find.text('The call-out fee has changed'), findsOneWidget);
    await tester.ensureVisible(find.text('Send with the new fee'));
    await tester.pump();
    await tester.tap(find.text('Send with the new fee'));
    await settle(tester);
    expect(
      (api.last('ServiceRequest/SendRequest')!.body! as Json)['callOutAmount'],
      5000,
    );
    expect(find.text('at /job/job-1'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a follow-up can be refused, or lead to a new problem', (
    tester,
  ) async {
    final api = fullApi({'FollowUp/Answer/follow-1': (_) => null});
    final market = await newMarketplace(api);
    await pumpScreen(tester, market, api, const FollowUpScreen(id: 'follow-1'));
    await tester.tap(find.text('No'));
    await settle(tester);
    await tester.tap(find.text('The problem came back'));
    await tester.pump();
    await tester.tap(find.text('Send answers'));
    await settle(tester);
    expect(api.last('FollowUp/Answer/follow-1')!.body, {
      'isFixed': 1,
      'whatHappened': 0,
    });
    await tester.tap(find.text('Describe the problem'));
    await settle(tester);
    expect(find.text('at /describe-problem'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a new request can be accepted from the full screen', (
    tester,
  ) async {
    var job = providerJob();
    final api = fullApi({
      'ServiceRequest/GetRequest/job-1': (_) => job,
      'ServiceRequest/Accept/job-1': (_) =>
          job = providerJob(status: 1, actions: ['StartTrip']),
    });
    final market = await newMarketplace(api);
    await pumpScreen(
      tester,
      market,
      api,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const IncomingRequestScreen(id: 'job-1'),
            ),
          ),
          child: const Text('open'),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await settle(tester);
    expect(find.text('left to answer'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Accept'));
    await settle(tester);
    expect(find.text('at /job/job-1'), findsOneWidget);
    await close(tester);
  });

  testWidgets('only the changed fields of a profile are sent', (tester) async {
    final api = fullApi({
      'Provider/UpdateProvider': (_) => {
        'applied': ['bio'],
        'queued': <String>[],
        'provider': providerJson(),
      },
    });
    final market = await newMarketplace(api);
    await market.provider.load();
    await pumpScreen(
      tester,
      market,
      api,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) =>
                  const ProviderSectionScreen(section: ProviderSection.about),
            ),
          ),
          child: const Text('open'),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await settle(tester);
    final bio = find.widgetWithText(
      TextField,
      'e.g. Toyota and Honda specialist',
    );
    await tester.scrollUntilVisible(
      bio,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(bio, 'Brakes');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await settle(tester);
    expect(api.last('Provider/UpdateProvider')!.body, {'bio': 'Brakes'});
    await close(tester);
  });
}
