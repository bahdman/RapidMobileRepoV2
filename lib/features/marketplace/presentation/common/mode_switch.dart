import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../data/models/service_request.dart';
import '../../marketplace_navigation.dart';
import '../../state/marketplace.dart';
import '../../state/provider_cubit.dart';
import '../job/job_tile.dart';
import '../widgets/ui.dart';

/// Goes to the other side of the app. In the same corner on both sides, so the
/// way back is where the user left from.
class ModeSwitch extends StatelessWidget {
  /// The side that it leads to.
  final Actor to;

  /// White, for the blue header of the home page.
  final bool onBlue;

  /// Shown instead when the user has only one side.
  final Widget otherwise;

  const ModeSwitch({
    super.key,
    required this.to,
    this.onBlue = false,
    this.otherwise = const SizedBox.shrink(),
  });

  @override
  Widget build(BuildContext context) {
    final market = context.read<Marketplace>();
    if (to == Actor.customer) return _pill(context, market);
    return BlocBuilder<ProviderCubit, ProviderState>(
      bloc: market.provider,
      builder: (context, state) =>
          state.profile == null ? otherwise : _pill(context, market),
    );
  }

  Widget _pill(BuildContext context, Marketplace market) {
    final label = to == Actor.customer ? 'Customer' : 'Provider';
    final color = onBlue ? Colors.white : AppColors.primary;
    return Semantics(
      button: true,
      label: 'Switch to ${label.toLowerCase()}',
      excludeSemantics: true,
      child: Material(
        color: onBlue
            ? Colors.white.withValues(alpha: 0.18)
            : context.tint(AppColors.primary),
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: () => switchMode(context, market.prefs, to),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 9.h),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.swap_horiz_rounded, size: 20.w, color: color),
                SizedBox(width: 6.w),
                Txt.strong(label, size: 14, color: color),
                // Messages that wait on the other side
                Padding(
                  padding: EdgeInsets.only(left: 4.w),
                  child: UnreadBadge(as: to),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
