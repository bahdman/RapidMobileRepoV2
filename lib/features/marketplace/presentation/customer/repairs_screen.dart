import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:rapid_app/route_names.dart';

import '../../data/models/issue.dart';
import '../../data/models/service_request.dart';
import '../../state/marketplace.dart';
import '../common/mode_switch.dart';
import '../job/job_tile.dart';
import '../widgets/ui.dart';

/// The customer's tab: problems that still need someone, and their jobs.
class RepairsScreen extends StatefulWidget {
  const RepairsScreen({super.key});

  @override
  State<RepairsScreen> createState() => _RepairsScreenState();
}

class _RepairsScreenState extends State<RepairsScreen> {
  int _tab = 0;
  List<Issue> _issues = [];

  /// Changes when the user comes back from a problem, to load the list again.
  int _visit = 0;

  Future<void> _loadIssues() async {
    final issues = await context.read<Marketplace>().issues.open();
    if (!mounted) return;
    setState(
      () => _issues = issues.where((i) => i.activeRequest == null).toList(),
    );
  }

  Future<void> _describe() async {
    await context.pushNamed(AppRoutes.describeProblem);
    if (mounted) setState(() => _visit++);
  }

  Future<void> _openIssue(Issue issue) async {
    await context.pushNamed(
      AppRoutes.problem,
      pathParameters: {'id': issue.id},
    );
    if (mounted) setState(() => _visit++);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.pageColor,
    floatingActionButton: FloatingActionButton.extended(
      heroTag: 'describe-problem',
      onPressed: _describe,
      backgroundColor: AppColors.primary,
      foregroundColor: Colors.white,
      icon: const Icon(Icons.add_rounded),
      label: const Txt.strong('Get help', color: Colors.white),
    ),
    body: SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(20.w, 16.h, 20.w, 8.h),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Txt('Repairs', size: 26, weight: FontWeight.w700),
                    ),
                    const ModeSwitch(to: Actor.provider),
                  ],
                ),
                gap(14),
                SegmentBar(
                  labels: const ['Active', 'Past'],
                  value: _tab,
                  onChanged: (tab) => setState(() => _tab = tab),
                ),
              ],
            ),
          ),
          Expanded(
            child: _tab == 0
                ? JobList(
                    key: ValueKey('active-$_visit'),
                    as: Actor.customer,
                    past: false,
                    alsoLoad: _loadIssues,
                    header: [
                      if (_issues.isNotEmpty) ...[
                        const SectionTitle('Needs a provider'),
                        for (final issue in _issues)
                          _IssueTile(issue, () => _openIssue(issue)),
                        const SectionTitle('Jobs'),
                      ],
                    ],
                    empty: _issues.isNotEmpty
                        ? const Muted('Jobs appear here once you ask someone.')
                        : EmptyView(
                            icon: Icons.car_repair_rounded,
                            title: 'Something wrong with your car?',
                            text:
                                'Describe the problem, compare providers near '
                                'you and agree the price before any work '
                                'starts.',
                            action: 'Describe a problem',
                            onAction: _describe,
                          ),
                  )
                : const JobList(
                    key: ValueKey('past'),
                    as: Actor.customer,
                    past: true,
                    empty: EmptyView(
                      icon: Icons.history_rounded,
                      title: 'No past repairs',
                      text: 'Finished jobs and their reports stay here.',
                    ),
                  ),
          ),
        ],
      ),
    ),
  );
}

class _IssueTile extends StatelessWidget {
  final Issue issue;
  final VoidCallback onTap;
  const _IssueTile(this.issue, this.onTap);

  @override
  Widget build(BuildContext context) => MarketCard(
    onTap: onTap,
    child: Row(
      children: [
        const IconBadge(Icons.person_search_rounded, color: Tone.warn),
        SizedBox(width: 14.w),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Txt.strong(issue.title, maxLines: 2),
              gap(3),
              Muted(
                [issue.vehicle?.name, issue.categoryName].nonNulls.join(' · '),
                size: 13,
                maxLines: 1,
              ),
            ],
          ),
        ),
        SizedBox(width: 8.w),
        const Pill('Find help', icon: Icons.search_rounded),
      ],
    ),
  );
}
