import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:rapid_app/route_names.dart';

import '../../data/models/service_request.dart';
import '../../marketplace_navigation.dart';
import '../../state/marketplace.dart';
import '../../state/provider_cubit.dart';
import '../job/job_tile.dart';
import '../widgets/ui.dart';

/// On the account page: starts a provider profile, or switches to it.
class ProviderEntry extends StatelessWidget {
  const ProviderEntry({super.key});

  @override
  Widget build(BuildContext context) {
    final market = context.read<Marketplace>();
    return BlocBuilder<ProviderCubit, ProviderState>(
      bloc: market.provider,
      builder: (context, state) {
        final isProvider = state.profile != null;
        return MarketCard(
          onTap: () => isProvider
              ? switchMode(context, market.prefs, Actor.provider)
              : context.pushNamed(AppRoutes.becomeProvider),
          child: Row(
            children: [
              const IconBadge(Icons.handyman_rounded),
              SizedBox(width: 14.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Txt.strong(
                      isProvider ? 'Switch to provider' : 'Become a provider',
                      size: 16,
                    ),
                    gap(3),
                    Muted(
                      isProvider
                          ? 'Your jobs, earnings and profile'
                          : 'Repair cars? Get jobs near you',
                    ),
                  ],
                ),
              ),
              const UnreadBadge(as: Actor.provider),
              Icon(Icons.chevron_right_rounded, color: context.mutedColor),
            ],
          ),
        );
      },
    );
  }
}
