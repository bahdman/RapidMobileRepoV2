import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../data/models/catalogue.dart';
import '../../data/models/social.dart';
import '../../state/marketplace.dart';
import '../widgets/forms.dart';
import '../widgets/paged_list.dart';
import '../widgets/ui.dart';

class BlockedPeopleScreen extends StatelessWidget {
  const BlockedPeopleScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final social = context.read<Marketplace>().social;
    return MarketScaffold(
      title: 'Blocked people',
      body: PagedList<BlockedUser>(
        load: social.blocked,
        empty: const EmptyView(
          icon: Icons.block_rounded,
          title: 'You have not blocked anyone',
          text:
              'You can block someone from the menu of a job. You are then never '
              'matched again, and they are not told.',
        ),
        itemBuilder: (context, person, reload) => MarketCard(
          child: Row(
            children: [
              const IconBadge(Icons.person_off_outlined, color: Tone.quiet),
              SizedBox(width: 14.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Txt.strong(person.firstName),
                    gap(3),
                    Muted('Blocked ${dateText(person.blockedAt)}'),
                  ],
                ),
              ),
              TextButton(
                onPressed: () async {
                  final sure = await confirm(
                    context,
                    title: 'Unblock ${person.firstName}?',
                    text: 'You can be matched with each other again.',
                    yes: 'Unblock',
                  );
                  if (!sure) return;
                  try {
                    await social.unblock(person.id);
                  } catch (e) {
                    showGlobalSnackBar(errorText(e), isError: true);
                  }
                  if (context.mounted) reload();
                },
                child: const Text('Unblock'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class MyReportsScreen extends StatelessWidget {
  const MyReportsScreen({super.key});

  @override
  Widget build(BuildContext context) => MarketScaffold(
    title: 'My reports',
    body: PagedList<MyReport>(
      load: context.read<Marketplace>().social.myReports,
      empty: const EmptyView(
        icon: Icons.flag_outlined,
        title: 'No reports',
        text:
            'You can report a job, a person or a message from the job itself.',
      ),
      itemBuilder: (context, report, _) => MarketCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Txt.strong(
                    labelAt(reportTargetLabels, report.targetType) ?? 'Report',
                  ),
                ),
                Pill(
                  labelAt(reportStatuses, report.status) ?? '',
                  color: switch (report.status) {
                    0 || 1 => Tone.warn,
                    2 => Tone.good,
                    _ => Tone.quiet,
                  },
                ),
              ],
            ),
            gap(4),
            Muted(
              [
                labelAt(reportReasons, report.reasonCode),
                dateText(report.sentAt),
              ].nonNulls.join(' · '),
            ),
            if (report.details != null) ...[
              gap(8),
              Txt(report.details!, height: 1.4),
            ],
          ],
        ),
      ),
    ),
  );
}
