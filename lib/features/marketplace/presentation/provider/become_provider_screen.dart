import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:rapid_app/core/models/api_error.dart';

import '../../data/models/service_request.dart';
import '../../marketplace_navigation.dart';
import '../../state/marketplace.dart';
import '../widgets/forms.dart';
import '../widgets/ui.dart';

/// Says what being a provider means and what is needed, then starts a profile.
class BecomeProviderScreen extends StatelessWidget {
  const BecomeProviderScreen({super.key});

  Future<void> _start(BuildContext context) async {
    final market = context.read<Marketplace>();
    try {
      market.provider.show(await market.providers.create());
    } catch (e) {
      if (ApiError.from(e).code != ApiErrorCode.providerExists) rethrow;
      await market.provider.load();
    }
    if (context.mounted) {
      await switchMode(context, market.prefs, Actor.provider);
    }
  }

  @override
  Widget build(BuildContext context) => MarketScaffold(
    title: 'Become a provider',
    bottom: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AsyncButton(text: 'Start', onPressed: () => _start(context)),
        gap(6),
        const Muted(
          'You can stop and come back at any time.',
          align: TextAlign.center,
        ),
      ],
    ),
    body: ListView(
      padding: EdgeInsets.all(20.w),
      children: [
        const IconBadge(Icons.handyman_rounded, size: 72),
        gap(16),
        const Txt(
          'Get repair jobs near you',
          size: 26,
          weight: FontWeight.w700,
          align: TextAlign.center,
        ),
        gap(8),
        const Muted(
          'Drivers describe their problem, and you choose which jobs to take. '
          'They pay you directly.',
          size: 15,
          align: TextAlign.center,
        ),
        gap(24),
        RowGroup(
          children: [
            for (final (icon, title, text) in const [
              (
                Icons.location_on_outlined,
                'Jobs in your area',
                'At your workshop, at the customer, or both.',
              ),
              (
                Icons.request_quote_outlined,
                'You set the price',
                'Send a quote before you start. You also choose your call-out fee.',
              ),
              (
                Icons.toggle_on_outlined,
                'Work when you want',
                'Switch yourself on when you are free.',
              ),
            ])
              Padding(
                padding: EdgeInsets.all(16.w),
                child: Row(
                  children: [
                    IconBadge(icon),
                    SizedBox(width: 14.w),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [Txt.strong(title), gap(3), Muted(text)],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SectionTitle('What you need'),
        for (final item in const [
          'A government ID',
          'A certificate, trade test or association letter for each service',
          'Photos of your workshop, tools or service vehicle',
          'A bank account',
        ])
          Padding(
            padding: EdgeInsets.symmetric(vertical: 5.h),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.check_rounded, color: Tone.good, size: 20.w),
                SizedBox(width: 10.w),
                Expanded(child: Txt(item)),
              ],
            ),
          ),
        gap(12),
        const Note(
          'RAPID checks every provider before they get jobs. Your account also '
          'stays a customer account, and you can switch at any time.',
        ),
      ],
    ),
  );
}
