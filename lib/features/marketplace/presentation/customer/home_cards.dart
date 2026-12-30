import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:rapid_app/route_names.dart';

import '../../data/models/service_request.dart';
import '../../data/models/social.dart';
import '../../data/services/realtime_service.dart';
import '../../state/marketplace.dart';
import '../job/job_tile.dart';
import '../widgets/ui.dart';

/// The marketplace on the home page: the jobs under way, a question about a past
/// repair, or a way to get help.
class MarketplaceHomeCards extends StatefulWidget {
  const MarketplaceHomeCards({super.key});

  @override
  State<MarketplaceHomeCards> createState() => MarketplaceHomeCardsState();
}

class MarketplaceHomeCardsState extends State<MarketplaceHomeCards> {
  late final Marketplace _market = context.read<Marketplace>();
  late final StreamSubscription<RealtimeEvent> _events;
  Timer? _reload;
  List<RequestListItem> _jobs = [];
  List<FollowUp> _followUps = [];

  @override
  void initState() {
    super.initState();
    _events = _market.realtime.events.listen((event) {
      if (event is! RequestChanged && event is! Reconnected) return;
      _reload?.cancel();
      _reload = Timer(const Duration(milliseconds: 500), reload);
    });
    reload();
  }

  @override
  void dispose() {
    _reload?.cancel();
    _events.cancel();
    super.dispose();
  }

  Future<void> reload() async {
    // One can fail without the other, and the home page works without both
    await Future.wait([
      _market.requests
          .list(Actor.customer, take: 3)
          .then((jobs) {
            if (mounted) setState(() => _jobs = jobs);
          })
          .catchError((_) {}),
      _market.preferences
          .followUps()
          .then((followUps) {
            if (mounted) setState(() => _followUps = followUps);
          })
          .catchError((_) {}),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final followUp = _followUps.firstOrNull;
    return Column(
      children: [
        for (final job in _jobs.take(2))
          JobTile(job, as: Actor.customer, onReturn: reload),
        if (_jobs.length > 2)
          Padding(
            padding: EdgeInsets.only(bottom: 8.h),
            child: TextAction(
              'See all repairs',
              onTap: () => context.goNamed(AppRoutes.repairs),
            ),
          ),
        if (followUp != null)
          _card(
            icon: Icons.rate_review_outlined,
            color: Tone.good,
            title: followUp.isAfterJob
                ? 'Is your car still fixed?'
                : 'How did ${followUp.code ?? 'your code'} turn out?',
            text:
                'One short question about '
                '${dateText(followUp.happenedAt)}',
            onTap: () => context.pushNamed(
              AppRoutes.followUp,
              pathParameters: {'id': followUp.id},
            ),
          ),
        if (_jobs.isEmpty)
          _card(
            icon: Icons.car_repair_rounded,
            color: AppColors.primary,
            title: 'Need a mechanic?',
            text: 'Describe the problem and compare providers near you',
            onTap: () => context.pushNamed(AppRoutes.describeProblem),
          ),
      ],
    );
  }

  Widget _card({
    required IconData icon,
    required Color color,
    required String title,
    required String text,
    required Future<Object?> Function() onTap,
  }) => MarketCard(
    color: context.tint(color),
    borderColor: Colors.transparent,
    onTap: () async {
      await onTap();
      if (mounted) reload();
    },
    child: Row(
      children: [
        IconBadge(icon, color: color),
        SizedBox(width: 14.w),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [Txt.strong(title, size: 16), gap(3), Muted(text)],
          ),
        ),
        Icon(Icons.chevron_right_rounded, color: context.mutedColor),
      ],
    ),
  );
}
