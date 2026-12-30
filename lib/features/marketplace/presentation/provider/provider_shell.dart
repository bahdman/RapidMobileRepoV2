import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';

import '../../data/models/service_request.dart';
import '../../state/marketplace.dart';
import '../job/job_tile.dart';
import '../widgets/ui.dart';
import 'incoming_request.dart';

/// The provider's side of the app, with its own tabs.
class ProviderShell extends StatefulWidget {
  final StatefulNavigationShell child;
  const ProviderShell({super.key, required this.child});

  @override
  State<ProviderShell> createState() => _ProviderShellState();
}

class _ProviderShellState extends State<ProviderShell> {
  static const _tabs = [
    (Icons.home_outlined, Icons.home_rounded, 'Home'),
    (Icons.work_outline_rounded, Icons.work_rounded, 'Jobs'),
    (Icons.payments_outlined, Icons.payments_rounded, 'Earnings'),
    (Icons.person_outline_rounded, Icons.person_rounded, 'Profile'),
  ];

  @override
  void initState() {
    super.initState();
    context.read<Marketplace>().enterForeground();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.pageColor,
    body: IncomingRequests(child: widget.child),
    bottomNavigationBar: Container(
      decoration: BoxDecoration(
        color: context.cardColor,
        border: Border(top: BorderSide(color: context.lineColor, width: 0.5)),
      ),
      child: SafeArea(
        top: false,
        minimum: EdgeInsets.only(bottom: 12.h),
        child: Padding(
          padding: EdgeInsets.only(top: 10.h),
          child: Row(
            children: [
              for (final (index, (icon, selectedIcon, label)) in _tabs.indexed)
                Expanded(child: _tab(index, icon, selectedIcon, label)),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _tab(int index, IconData icon, IconData selectedIcon, String label) {
    final isSelected = widget.child.currentIndex == index;
    final color = isSelected ? AppColors.primary : AppColors.textMediumGrey;
    return Semantics(
      selected: isSelected,
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => widget.child.goBranch(index, initialLocation: isSelected),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(
                  isSelected ? selectedIcon : icon,
                  color: color,
                  size: 26.w,
                ),
                if (index == 1)
                  Positioned(
                    top: -6.w,
                    right: -12.w,
                    child: const UnreadBadge(as: Actor.provider),
                  ),
              ],
            ),
            gap(4),
            Txt(
              label,
              size: 12.5,
              weight: isSelected ? FontWeight.w600 : FontWeight.w500,
              color: color,
            ),
          ],
        ),
      ),
    );
  }
}
