import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:rapid_app/core/models/api_error.dart';
import 'package:rapid_app/route_names.dart';

import '../../data/models/service_request.dart';
import '../../data/models/social.dart';
import '../../state/marketplace.dart';
import '../common/social_sheets.dart';
import '../widgets/forms.dart';
import '../widgets/ui.dart';
import 'job_actions.dart';
import 'job_cards.dart';
import 'job_cubit.dart';
import 'tracking_card.dart';

/// A job, for the customer and for the provider. The buttons come from
/// `allowedActions` and nothing else.
class JobScreen extends StatelessWidget {
  final String id;
  const JobScreen({super.key, required this.id});

  @override
  Widget build(BuildContext context) {
    final market = context.read<Marketplace>();
    return BlocProvider(
      create: (_) => JobCubit(id, market.requests, market.realtime),
      child: BlocConsumer<JobCubit, JobState>(
        listener: (context, state) {
          final job = state.job;
          if (job == null || !job.isProviderView) return;
          if (job.status == RequestStatus.onTheWay && job.isVisit) {
            market.trips.resume(job.id);
          } else if (market.trips.isSharing(job.id)) {
            market.trips.stop();
          }
        },
        builder: (context, state) {
          final job = state.job;
          if (job != null) return _JobView(job);
          final error = state.error;
          return MarketScaffold(
            title: 'Job',
            body: error == null
                ? const Loading()
                : ApiError.from(error).statusCode == 404
                ? Center(
                    child: EmptyView(
                      icon: Icons.search_off_rounded,
                      title: 'This job is no longer available',
                      action: 'Go back',
                      onAction: () => Navigator.of(context).maybePop(),
                    ),
                  )
                : ErrorView(
                    message: errorText(error),
                    onRetry: context.read<JobCubit>().load,
                  ),
          );
        },
      ),
    );
  }
}

class _JobView extends StatelessWidget {
  final ServiceRequest job;
  const _JobView(this.job);

  Future<void> _menu(BuildContext context, String choice) async {
    final cubit = context.read<JobCubit>();
    switch (choice) {
      case 'job':
        await showReportSheet(
          context,
          target: ReportTarget.job,
          targetId: job.id,
        );
      case 'person':
        await showReportSheet(
          context,
          target: job.isProviderView
              ? ReportTarget.customer
              : ReportTarget.provider,
          targetId: job.isProviderView ? job.id : job.provider!.id,
        );
      case 'block':
        final blocked = await confirmBlock(context, job);
        if (!blocked || !context.mounted) return;
        // The job goes on, so offer to stop it as well
        final stop = [
          RequestAction.cancel,
          RequestAction.decline,
          RequestAction.endWithoutRepair,
        ].where(job.can).firstOrNull;
        if (stop != null) await _run(context, cubit, stop);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<JobCubit>();
    final primary = primaryAction(job);
    final secondary = secondaryAction(job);
    final others = job.actions
        .where(
          (a) => a != primary && a != secondary && !inlineActions.contains(a),
        )
        .toList();
    final quote = job.latestQuote;
    final isOver = job.status.isFinished;
    final canAskSomeoneElse =
        !job.isProviderView &&
        const {
          RequestStatus.declined,
          RequestStatus.expired,
          RequestStatus.cancelled,
        }.contains(job.status);

    return MarketScaffold(
      title: job.categoryName.isEmpty ? 'Job' : job.categoryName,
      actions: [
        PopupMenuButton<String>(
          icon: Icon(Icons.more_vert_rounded, color: context.textColor),
          onSelected: (choice) => _menu(context, choice),
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'job', child: Text('Report this job')),
            if (job.isProviderView || job.provider != null) ...[
              PopupMenuItem(
                value: 'person',
                child: Text('Report ${job.otherName}'),
              ),
              PopupMenuItem(
                value: 'block',
                child: Text('Block ${job.otherName}'),
              ),
            ],
          ],
        ),
      ],
      bottom: primary != null
          ? Row(
              children: [
                if (secondary != null) ...[
                  Expanded(
                    child: AsyncButton(
                      text: actionLabel(secondary, job),
                      outline: true,
                      onPressed: () =>
                          performAction(context, cubit, secondary),
                    ),
                  ),
                  SizedBox(width: 10.w),
                ],
                Expanded(
                  child: AsyncButton(
                    text: actionLabel(primary, job),
                    onPressed: () => performAction(context, cubit, primary),
                  ),
                ),
              ],
            )
          : canAskSomeoneElse
          ? RapidButton(
              text: 'Ask another provider',
              onPressed: () => context.pushReplacementNamed(
                AppRoutes.problem,
                pathParameters: {'id': job.issueId},
              ),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: cubit.load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(20.w, 8.h, 20.w, 32.h),
          children: [
            StatusHero(job, onExpired: cubit.load),
            if (job.isProviderView && job.isCloseToAnotherJob && !isOver)
              const Note(
                'You have another job within 3 hours of this one.',
                color: Tone.warn,
                icon: Icons.event_repeat_rounded,
              ),
            if (job.status == RequestStatus.onTheWay && job.isVisit)
              job.isProviderView
                  ? TripCard(job)
                  : TrackingCard(
                      requestId: job.id,
                      providerName: job.otherName,
                      onEnded: cubit.load,
                    ),
            if (job.arrivalCode != null || job.arrivalCodeLocked)
              ArrivalCodeCard(cubit, job),
            if (job.proposedAt != null && !isOver) ProposedTimeCard(cubit, job),
            if (!isOver) StayCard(cubit, job),
            // The report is what counts once it is there
            if (job.report != null) ReportCard(job),
            if (job.dispute != null) DisputeCard(job.dispute!),
            ReviewCard(job, onChanged: cubit.load),
            if (quote != null && job.report == null)
              QuoteCard(cubit, job, quote),
            PersonCard(job),
            const SectionTitle('The problem'),
            ProblemCard(job),
            if (job.callOut != null) ...[
              const SectionTitle('Call-out'),
              CallOutCard(job),
            ],
            if (others.isNotEmpty) ...[
              const SectionTitle('More options'),
              RowGroup(
                children: [
                  for (final action in others)
                    LinkRow(
                      icon: actionIcon(action),
                      title: actionLabel(action, job),
                      color: isEnding(action) ? AppColors.tertiaryRed : null,
                      onTap: () => _run(context, cubit, action),
                    ),
                ],
              ),
            ],
            if (job.quotes.length > 1 ||
                (quote != null && job.report != null)) ...[
              SectionTitle(job.report == null ? 'Earlier quotes' : 'Quotes'),
              for (final old in job.report == null
                  ? job.quotes.skip(1)
                  : job.quotes)
                QuoteCard(cubit, job, old),
            ],
            if (job.history.isNotEmpty) ...[
              const SectionTitle('What happened'),
              HistoryCard(job),
            ],
            if (!isOver)
              const Muted(
                'RAPID does not take payments. The customer pays the provider '
                'directly.',
                align: TextAlign.center,
              ),
          ],
        ),
      ),
    );
  }
}

Future<void> _run(
  BuildContext context,
  JobCubit cubit,
  RequestAction action,
) async {
  try {
    await performAction(context, cubit, action);
  } catch (e) {
    showGlobalSnackBar(errorText(e), isError: true);
  }
}
