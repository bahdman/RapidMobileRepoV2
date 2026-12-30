import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:rapid_app/route_names.dart';

import '../../data/models/catalogue.dart';
import '../../data/models/issue.dart';
import '../../data/models/service_request.dart';
import '../../marketplace_navigation.dart';
import '../../state/marketplace.dart';
import '../common/reviews_screen.dart';
import '../common/social_sheets.dart';
import '../widgets/files.dart';
import '../widgets/forms.dart';
import '../widgets/maps.dart';
import '../widgets/ui.dart';
import 'countdown.dart';
import 'job_actions.dart';
import 'job_cubit.dart';
import 'job_status.dart';
import 'job_tile.dart';
import 'quote_editor.dart';

const weekDays = [
  'Sunday',
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
];

class StatusHero extends StatelessWidget {
  final ServiceRequest job;
  final VoidCallback onExpired;
  const StatusHero(this.job, {super.key, required this.onExpired});

  /// How far the job is, out of 5.
  int get _progress => switch (job.status) {
    RequestStatus.requested => 0,
    RequestStatus.accepted => 1,
    RequestStatus.onTheWay => 1,
    RequestStatus.arrived => 2,
    RequestStatus.inProgress => 3,
    RequestStatus.awaitingConfirmation || RequestStatus.disputed => 4,
    _ => 5,
  };

  @override
  Widget build(BuildContext context) {
    final view = statusView(job);
    final expiresAt = job.expiresAt;
    final counts = job.status == RequestStatus.requested && expiresAt != null;
    return MarketCard(
      color: context.tint(view.color),
      borderColor: Colors.transparent,
      child: Column(
        children: [
          Row(
            children: [
              IconBadge(view.icon, color: view.color, size: 48),
              SizedBox(width: 14.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Txt.title(view.title),
                    if (view.text.isNotEmpty) ...[
                      gap(4),
                      Txt(view.text, size: 14, height: 1.45),
                    ],
                  ],
                ),
              ),
              if (counts)
                Padding(
                  padding: EdgeInsets.only(left: 10.w),
                  child: Countdown(
                    until: expiresAt,
                    onDone: onExpired,
                    builder: (_, left) => Txt(
                      countdownText(left),
                      size: left.inHours >= 1 ? 15 : 24,
                      weight: FontWeight.w700,
                      color: view.color,
                    ),
                  ),
                ),
            ],
          ),
          if (!job.status.isFinished) ...[
            gap(16),
            Row(
              children: [
                for (var step = 0; step < 5; step++)
                  Expanded(
                    child: Container(
                      height: 5.h,
                      margin: EdgeInsets.only(right: step == 4 ? 0 : 5.w),
                      decoration: BoxDecoration(
                        color: step <= _progress
                            ? view.color
                            : view.color.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(10.r),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// The time that waits for an answer.
class ProposedTimeCard extends StatelessWidget {
  final JobCubit cubit;
  final ServiceRequest job;
  const ProposedTimeCard(this.cubit, this.job, {super.key});

  @override
  Widget build(BuildContext context) {
    final isMine = job.proposedBy == job.viewer;
    return MarketCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Muted(
            isMine
                ? 'You suggested a new time'
                : '${job.otherName} suggests a new time',
          ),
          gap(4),
          Txt.title(dateTimeText(job.proposedAt)),
          if (job.can(RequestAction.respondToTime))
            OfferButtons(
              cubit: cubit,
              action: RequestAction.respondToTime,
              body: {'proposedAt': job.proposedAtRaw},
              yes: 'Accept',
              no: 'Refuse',
              asksWhy: false,
            )
          else if (isMine)
            Muted('Waiting for ${job.otherName} to answer.'),
        ],
      ),
    );
  }
}

class ArrivalCodeCard extends StatelessWidget {
  final JobCubit cubit;
  final ServiceRequest job;
  const ArrivalCodeCard(this.cubit, this.job, {super.key});

  @override
  Widget build(BuildContext context) {
    final code = job.arrivalCode;
    return MarketCard(
      child: Column(
        children: [
          const Txt.strong('Your arrival code'),
          gap(10),
          if (job.arrivalCodeLocked || code == null)
            const Txt(
              'Someone entered a wrong code too many times. Get a new one.',
              color: Tone.bad,
              align: TextAlign.center,
            )
          else
            Semantics(
              label: 'Code ${code.split('').join(' ')}',
              excludeSemantics: true,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final digit in code.split(''))
                    Container(
                      width: 52.w,
                      margin: EdgeInsets.symmetric(horizontal: 5.w),
                      padding: EdgeInsets.symmetric(vertical: 10.h),
                      decoration: BoxDecoration(
                        color: context.raisedColor,
                        borderRadius: BorderRadius.circular(14.r),
                      ),
                      child: Txt(
                        digit,
                        size: 30,
                        weight: FontWeight.w700,
                        align: TextAlign.center,
                      ),
                    ),
                ],
              ),
            ),
          gap(12),
          const Txt.strong(
            'Give this code only when you are together.',
            size: 14,
            align: TextAlign.center,
          ),
          if (job.can(RequestAction.newArrivalCode)) ...[
            gap(12),
            AsyncButton(
              text: 'Get a new code',
              outline: true,
              height: 46,
              onPressed: () => cubit.act(RequestAction.newArrivalCode),
            ),
          ],
        ],
      ),
    );
  }
}

/// Tells the provider whether the customer can see them.
class TripCard extends StatelessWidget {
  final ServiceRequest job;
  const TripCard(this.job, {super.key});

  @override
  Widget build(BuildContext context) {
    final trips = context.read<Marketplace>().trips;
    return ListenableBuilder(
      listenable: trips,
      builder: (context, _) {
        final isSharing = trips.isSharing(job.id);
        if (isSharing && trips.hasProblem) {
          return const Note(
            "Check that your phone's clock is set automatically and that you "
            'have a clear view of the sky.',
            title: 'The customer cannot see you',
            color: Tone.warn,
            icon: Icons.location_disabled_rounded,
          );
        }
        if (isSharing) {
          return Note(
            '${job.otherName} sees you on the map until you arrive.',
            title: 'Sharing your location',
            color: Tone.good,
            icon: Icons.share_location_rounded,
          );
        }
        return Note(
          'The job goes on, but ${job.otherName} cannot see you on the map.',
          title: 'Your location is not shared',
          color: Tone.warn,
          icon: Icons.location_disabled_rounded,
          action: GestureDetector(
            onTap: () => shareTrip(context, job.id),
            child: const Txt.strong(
              'Share my location',
              size: 14,
              color: AppColors.primary,
            ),
          ),
        );
      },
    );
  }
}

class StayCard extends StatelessWidget {
  final JobCubit cubit;
  final ServiceRequest job;
  const StayCard(this.cubit, this.job, {super.key});

  @override
  Widget build(BuildContext context) {
    final stay = job.lastStay;
    final asks = job.can(RequestAction.respondToStay) && stay != null;
    final isWaiting = stay?.status == OfferStatus.waiting;
    if (!asks && job.staysUntil == null && stay == null) {
      return const SizedBox.shrink();
    }
    return MarketCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const IconBadge(Icons.garage_outlined, size: 40),
              SizedBox(width: 12.w),
              Expanded(
                child: Txt.strong(
                  isWaiting
                      ? job.isProviderView
                            ? 'You asked to keep the car'
                            : '${job.otherName} asks to keep your car'
                      : job.staysUntil != null
                      ? 'The car stays at the workshop'
                      : 'Keeping the car was refused',
                ),
              ),
            ],
          ),
          gap(10),
          if (job.staysUntil != null)
            ValueRow('Agreed until', dateTimeText(job.staysUntil)),
          if (isWaiting) ...[
            ValueRow('New date', dateTimeText(stay!.readyAt)),
            if (stay.reason != null) Txt(stay.reason!, height: 1.4),
          ] else if (stay?.status == OfferStatus.rejected &&
              stay?.rejectReason != null)
            Txt(stay!.rejectReason!, height: 1.4),
          if (asks)
            OfferButtons(
              cubit: cubit,
              action: RequestAction.respondToStay,
              body: {'version': stay.version},
              yes: 'Agree',
              no: 'Refuse',
            )
          else if (isWaiting && job.isProviderView)
            Muted('Waiting for ${job.otherName} to answer.'),
        ],
      ),
    );
  }
}

class QuoteCard extends StatelessWidget {
  final JobCubit cubit;
  final ServiceRequest job;
  final Quote quote;
  const QuoteCard(this.cubit, this.job, this.quote, {super.key});

  @override
  Widget build(BuildContext context) {
    final isLatest = quote == job.latestQuote;
    final asks = isLatest && job.can(RequestAction.respondToQuote);
    final comparison = quote.comparison;
    return MarketCard(
      borderColor: asks ? AppColors.primary : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Txt(
                  job.quotes.length > 1 ? 'Quote ${quote.version}' : 'Quote',
                  size: 16,
                  weight: FontWeight.w700,
                ),
              ),
              switch (quote.status) {
                OfferStatus.waiting => const Pill(
                  'Waiting for an answer',
                  color: Tone.warn,
                ),
                OfferStatus.accepted => const Pill(
                  'Accepted',
                  color: Tone.good,
                ),
                OfferStatus.rejected => const Pill('Refused', color: Tone.bad),
                OfferStatus.replaced => const Pill(
                  'Replaced',
                  color: Tone.quiet,
                ),
              },
            ],
          ),
          gap(10),
          for (final item in quote.items)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 5.h),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    item.isPart
                        ? Icons.settings_outlined
                        : Icons.handyman_outlined,
                    size: 18.w,
                    color: context.mutedColor,
                  ),
                  SizedBox(width: 10.w),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Txt(item.description, size: 14.5),
                        gap(3),
                        Muted(
                          [
                            '${quantityText(item.quantity)} × '
                                '${money(item.unitPrice, quote.currency)}',
                            labelAt(partConditions, item.partCondition),
                          ].nonNulls.join(' · '),
                          size: 13,
                        ),
                      ],
                    ),
                  ),
                  SizedBox(width: 10.w),
                  Txt(
                    money(item.amount, quote.currency),
                    size: 14.5,
                    weight: FontWeight.w500,
                  ),
                ],
              ),
            ),
          Divider(height: 20.h, color: context.lineColor),
          ValueRow('Labour', money(quote.labourAmount, quote.currency)),
          ValueRow('Parts', money(quote.partsAmount, quote.currency)),
          ValueRow(
            'Total',
            money(quote.totalAmount, quote.currency),
            strong: true,
          ),
          if (comparison != null) ...[
            gap(8),
            switch (comparison) {
              0 => const Pill(
                'Below the usual price',
                color: Tone.good,
                icon: Icons.trending_down_rounded,
              ),
              1 => const Pill(
                'Around the usual price',
                icon: Icons.check_rounded,
              ),
              _ => const Pill(
                'Above the usual price',
                color: Tone.warn,
                icon: Icons.trending_up_rounded,
              ),
            },
          ],
          if (quote.note != null) ...[gap(8), Txt(quote.note!, height: 1.4)],
          if (quote.rejectReason != null) ...[
            gap(8),
            Muted('Refused: ${quote.rejectReason}'),
          ],
          if (asks) ...[
            gap(8),
            const Muted(
              'This is the most the repair can cost. If more work is needed, '
              'you get a new quote first.',
            ),
            OfferButtons(
              cubit: cubit,
              action: RequestAction.respondToQuote,
              body: {'version': quote.version},
              yes: 'Accept',
              no: 'Refuse',
            ),
          ],
        ],
      ),
    );
  }
}

class ReportCard extends StatelessWidget {
  final ServiceRequest job;
  const ReportCard(this.job, {super.key});

  @override
  Widget build(BuildContext context) {
    final report = job.report!;
    return MarketCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Txt('Repair report', size: 16, weight: FontWeight.w700),
              ),
              Pill(
                labelAt(repairResults, report.result) ?? '',
                color: switch (report.result) {
                  0 => Tone.good,
                  1 => Tone.warn,
                  _ => Tone.bad,
                },
              ),
            ],
          ),
          gap(10),
          if (report.fault != null) ValueRow('What was wrong', report.fault!),
          for (final item in report.items)
            ValueRow(
              item.name,
              [
                labelAt(repairActions, item.action),
                labelAt(partConditions, item.partCondition)?.toLowerCase(),
              ].nonNulls.join(', '),
            ),
          Divider(height: 20.h, color: context.lineColor),
          ValueRow('Labour', money(report.labourAmount, job.currency)),
          ValueRow('Parts', money(report.partsAmount, job.currency)),
          ValueRow(
            'Total',
            money(report.totalAmount, job.currency),
            strong: true,
          ),
          if (report.partDetails != null)
            ValueRow('Part details', report.partDetails!),
          if (report.mileageKm != null)
            ValueRow('Mileage', kmText(report.mileageKm!)),
          if ((report.warrantyDays ?? 0) > 0)
            ValueRow('Warranty', plural(report.warrantyDays!, 'day')),
          if (report.notes != null) ...[
            gap(8),
            Txt(report.notes!, height: 1.4),
          ],
          if (report.photoFileIds.isNotEmpty) ...[
            gap(12),
            PhotoRow(report.photoFileIds),
          ],
        ],
      ),
    );
  }
}

class DisputeCard extends StatelessWidget {
  final Dispute dispute;
  const DisputeCard(this.dispute, {super.key});

  @override
  Widget build(BuildContext context) => MarketCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Txt('Reported problem', size: 16, weight: FontWeight.w700),
            ),
            Pill(
              dispute.isResolved ? 'Settled' : 'Being looked at',
              color: dispute.isResolved ? Tone.good : Tone.warn,
            ),
          ],
        ),
        gap(8),
        Txt.strong(labelAt(disputeReasons, dispute.reasonCode) ?? ''),
        if (dispute.details != null) Txt(dispute.details!, height: 1.4),
        if (dispute.photoFileIds.isNotEmpty) ...[
          gap(10),
          PhotoRow(dispute.photoFileIds),
        ],
        if (dispute.resolutionNote != null) ...[
          gap(12),
          const Muted('What RAPID decided'),
          Txt(dispute.resolutionNote!, height: 1.4),
        ],
      ],
    ),
  );
}

class ReviewCard extends StatelessWidget {
  final ServiceRequest job;
  final VoidCallback onChanged;
  const ReviewCard(this.job, {super.key, required this.onChanged});

  Future<void> _write(BuildContext context) async {
    final saved = await showReviewSheet(
      context,
      requestId: job.id,
      providerName: job.otherName,
      review: job.review,
    );
    if (saved) onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final review = job.review;
    if (review == null) {
      if (!job.canReview) return const SizedBox.shrink();
      return MarketCard(
        onTap: () => _write(context),
        child: Column(
          children: [
            Txt.strong('How was ${job.otherName}?', size: 16),
            gap(10),
            const Stars(0, size: 34),
            gap(8),
            const Muted('Your review helps other drivers.'),
          ],
        ),
      );
    }
    return MarketCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Txt(
                  job.isProviderView ? 'Review of you' : 'Your review',
                  size: 16,
                  weight: FontWeight.w700,
                ),
              ),
              Stars(review.rating),
            ],
          ),
          if (review.comment != null) ...[
            gap(8),
            Txt(review.comment!, height: 1.4),
          ],
          if (review.isHidden) ...[
            gap(10),
            Note(
              review.hiddenReason ?? 'It breaks our rules.',
              title: 'RAPID has hidden this review',
              color: Tone.warn,
            ),
          ],
          if (review.reply != null) ReplyBox(review.reply!),
          if (review.canEdit) ...[
            gap(12),
            RapidButton(
              text: 'Change review',
              isOutline: true,
              height: 46,
              onPressed: () => _write(context),
            ),
          ],
          if (review.canReply) ...[
            gap(12),
            RapidButton(
              text: 'Reply',
              isOutline: true,
              height: 46,
              onPressed: () async {
                if (await showReplySheet(context, review.id)) onChanged();
              },
            ),
          ],
        ],
      ),
    );
  }
}

/// The other person, and how to reach them.
class PersonCard extends StatelessWidget {
  final ServiceRequest job;
  const PersonCard(this.job, {super.key});

  @override
  Widget build(BuildContext context) {
    final provider = job.provider;
    final details = provider?.details;
    final phone = job.otherPhone;
    // Whichever of them travels gets the address of the other
    final place = job.isProviderView ? job.problem?.place : details?.workshop;
    final proof = labelAt(proofLabels, provider?.proofLabel);
    final hasChat = job.status != RequestStatus.requested;
    return MarketCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              job.isProviderView
                  ? const IconBadge(Icons.person_outline_rounded, size: 52)
                  : Face(provider?.facePhotoFileId, size: 56),
              SizedBox(width: 14.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Txt(
                      job.otherName,
                      size: 17,
                      weight: FontWeight.w700,
                      maxLines: 1,
                    ),
                    if (provider?.businessName != null) ...[
                      gap(3),
                      Muted(provider!.businessName!, maxLines: 1),
                    ],
                    if (provider != null) ...[
                      gap(4),
                      Wrap(
                        spacing: 8.w,
                        runSpacing: 4.h,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Rating(
                            average: provider.ratingAverage,
                            count: provider.ratingCount,
                          ),
                          if (proof != null)
                            Pill(
                              proof,
                              color: Tone.good,
                              icon: Icons.verified_rounded,
                            ),
                        ],
                      ),
                    ] else if (job.status == RequestStatus.requested)
                      Muted('about ${job.travelMinutes} min away'),
                  ],
                ),
              ),
            ],
          ),
          if (details?.bio != null) ...[
            gap(14),
            Txt(details!.bio!, size: 14.5, height: 1.45),
          ],
          if (details != null) ...[
            gap(6),
            Muted(
              [
                if (details.yearsOfExperience != null)
                  '${plural(details.yearsOfExperience!, 'year')} of experience',
                if (details.completedJobs > 0)
                  '${plural(details.completedJobs, 'job')} on RAPID',
              ].join(' · '),
            ),
          ],
          if (place?.address != null) ...[
            gap(10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.location_on_outlined,
                  size: 18.w,
                  color: context.mutedColor,
                ),
                SizedBox(width: 6.w),
                Expanded(child: Txt(place!.address!, size: 14.5)),
              ],
            ),
          ],
          if (details != null && details.photos.isNotEmpty) ...[
            gap(12),
            PhotoRow([for (final photo in details.photos) photo.fileId]),
          ],
          if (hasChat || phone != null || place != null) ...[
            gap(16),
            Row(
              spacing: 8.w,
              children: [
                if (hasChat)
                  _contact(
                    context,
                    job.isChatOpen ? 'Chat' : 'Messages',
                    Icons.chat_bubble_outline_rounded,
                    () => context.pushNamed(
                      AppRoutes.jobChat,
                      pathParameters: {'id': job.id},
                    ),
                    badge: UnreadBadge(requestId: job.id),
                  ),
                if (phone != null)
                  _contact(
                    context,
                    'Call',
                    Icons.call_outlined,
                    () => callPhone(phone),
                  ),
                if (place != null)
                  _contact(
                    context,
                    'Directions',
                    Icons.directions_outlined,
                    () => openDirections(place.latitude, place.longitude),
                  ),
              ],
            ),
          ],
          if (details != null)
            Padding(
              padding: EdgeInsets.only(top: 6.h),
              child: Wrap(
                spacing: 24.w,
                children: [
                  if (provider!.ratingCount > 0)
                    TextAction(
                      'Read reviews',
                      onTap: () => openPage<void>(
                        context,
                        ReviewsScreen(
                          providerId: provider.id,
                          providerName: provider.firstName,
                        ),
                      ),
                    ),
                  if (details.workingHours.isNotEmpty)
                    TextAction(
                      'Working hours',
                      onTap: () => showSheet<void>(
                        context,
                        title: 'Working hours',
                        builder: (_) => WorkingHoursList(details.workingHours),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _contact(
    BuildContext context,
    String label,
    IconData icon,
    VoidCallback onTap, {
    Widget? badge,
  }) => Expanded(
    child: Semantics(
      button: true,
      child: Material(
        color: context.tint(AppColors.primary),
        borderRadius: BorderRadius.circular(14.r),
        child: InkWell(
          borderRadius: BorderRadius.circular(14.r),
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 12.h),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                children: [
                  Icon(icon, size: 19.w, color: AppColors.primary),
                  SizedBox(width: 7.w),
                  Txt.strong(label, size: 14, color: AppColors.primary),
                  if (badge != null)
                    Padding(
                      padding: EdgeInsets.only(left: 6.w),
                      child: badge,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class WorkingHoursList extends StatelessWidget {
  final List<WorkingHours> hours;
  const WorkingHoursList(this.hours, {super.key});

  @override
  Widget build(BuildContext context) => Column(
    children: [
      // The week starts on Monday
      for (final day in const [1, 2, 3, 4, 5, 6, 0])
        ValueRow(
          weekDays[day],
          hours.where((h) => h.day == day).isEmpty
              ? 'Closed'
              : hours
                    .where((h) => h.day == day)
                    .map(
                      (h) =>
                          '${clockText(h.opensAt)} – ${clockText(h.closesAt)}',
                    )
                    .join(', '),
        ),
    ],
  );
}

/// What the provider has to repair.
class ProblemCard extends StatelessWidget {
  final ServiceRequest job;
  const ProblemCard(this.job, {super.key});

  @override
  Widget build(BuildContext context) {
    final problem = job.problem;
    final vehicle = job.vehicle;
    final decode = problem?.decode;
    final specs = [
      problem?.plateNumber,
      vehicle?.colour,
      labelAt(fuelTypes, vehicle?.fuelType),
      labelAt(transmissions, vehicle?.transmission),
      if (vehicle?.engineSizeLitres != null) '${vehicle!.engineSizeLitres} L',
      if (vehicle?.mileageKm != null) kmText(vehicle!.mileageKm!),
    ].nonNulls.join(' · ');
    return MarketCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Txt(
            problem?.commonProblemName ?? job.categoryName,
            size: 16,
            weight: FontWeight.w700,
          ),
          if (problem?.commonProblemName != null) ...[
            gap(3),
            Muted(job.categoryName),
          ],
          if (problem?.description != null) ...[
            gap(10),
            Txt(problem!.description!, height: 1.45),
          ],
          gap(12),
          Wrap(
            spacing: 6.w,
            runSpacing: 6.h,
            children: [
              Pill(switch ((job.isVisit, job.isProviderView)) {
                (true, true) => 'You go to them',
                (true, false) => 'At your place',
                (false, true) => 'At your workshop',
                (false, false) => 'At the workshop',
              }),
              if (problem != null)
                Pill(
                  labelAt(canDriveLabels, problem.canDrive) ?? '',
                  color: problem.canDrive == 0 ? Tone.good : Tone.warn,
                ),
              for (final code in problem?.faultCodes ?? const <String>[])
                Pill(code, color: Tone.warn),
            ],
          ),
          if (problem != null && problem.photoFileIds.isNotEmpty) ...[
            gap(12),
            PhotoRow(problem.photoFileIds),
          ],
          if (vehicle != null) ...[
            Divider(height: 24.h, color: context.lineColor),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.directions_car_outlined,
                  size: 22.w,
                  color: context.mutedColor,
                ),
                SizedBox(width: 12.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Txt.strong(vehicle.name),
                      if (specs.isNotEmpty) ...[gap(3), Muted(specs)],
                    ],
                  ),
                ),
              ],
            ),
          ],
          if (decode != null) ...[
            Divider(height: 24.h, color: context.lineColor),
            Txt.strong('RAPID result for ${decode.code}'),
            if (decode.faultDescription != null) ...[
              gap(3),
              Muted(decode.faultDescription!),
            ],
            if (decode.possibleCauses.isNotEmpty) ...[
              gap(12),
              const Muted('Possible causes, not confirmed'),
              for (final cause in decode.possibleCauses) ...[
                gap(6),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Txt('•', size: 14.5),
                    SizedBox(width: 8.w),
                    Expanded(child: Txt(cause, size: 14.5)),
                  ],
                ),
              ],
            ],
          ],
          if (job.preferredAt != null) ...[
            Divider(height: 24.h, color: context.lineColor),
            ValueRow('Asked for', dateTimeText(job.preferredAt)),
            if (job.agreedAt != null)
              ValueRow('Agreed', dateTimeText(job.agreedAt)),
          ],
        ],
      ),
    );
  }
}

class CallOutCard extends StatelessWidget {
  final ServiceRequest job;
  const CallOutCard(this.job, {super.key});

  @override
  Widget build(BuildContext context) {
    final callOut = job.callOut!;
    final currency = callOut.currency;
    final hasSubsidy = callOut.subsidyAmount > 0;
    final String text;
    if (callOut.isWaived) {
      text = job.isProviderView
          ? 'You waived this fee.'
          : '${job.otherName} waived this fee, so you owe nothing for it.';
    } else if (job.isProviderView) {
      text = hasSubsidy
          ? 'Collect ${money(callOut.customerAmount, currency)} from the '
                'customer. RAPID sends you '
                '${money(callOut.subsidyAmount, currency)} after the job.'
          : callOut.isOwed
          ? '${job.otherName} pays you directly.'
          : 'Owed once you have arrived.';
    } else {
      text = callOut.isOwed
          ? 'You owe this to ${job.otherName}, also without a repair. It is '
                'not part of the quote.'
          : job.status.isFinished
          ? 'You owe nothing for this.'
          : 'You owe this once the provider arrives. Until then, cancelling is '
                'free.';
    }
    return MarketCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (hasSubsidy) ...[
            ValueRow('Call-out fee', money(callOut.fee, currency)),
            ValueRow('RAPID pays', money(callOut.subsidyAmount, currency)),
          ],
          ValueRow(
            hasSubsidy
                ? job.isProviderView
                      ? 'The customer pays'
                      : 'You pay'
                : 'Call-out fee',
            callOut.isWaived
                ? 'Waived'
                : money(callOut.customerAmount, currency),
            strong: true,
          ),
          gap(6),
          Muted(text),
        ],
      ),
    );
  }
}

class HistoryCard extends StatelessWidget {
  final ServiceRequest job;
  const HistoryCard(this.job, {super.key});

  @override
  Widget build(BuildContext context) => MarketCard(
    child: Column(
      children: [
        for (final (index, step) in job.history.indexed)
          Padding(
            padding: EdgeInsets.symmetric(vertical: 5.h),
            child: Row(
              children: [
                Icon(
                  Icons.circle,
                  size: 9.w,
                  color: index == job.history.length - 1
                      ? statusColor(step.status)
                      : context.lineColor,
                ),
                SizedBox(width: 12.w),
                Expanded(child: Txt(_stepText(step.status), size: 14)),
                Muted(dateTimeText(step.at), size: 13),
              ],
            ),
          ),
      ],
    ),
  );

  String _stepText(RequestStatus status) => switch (status) {
    RequestStatus.requested => 'Request sent',
    RequestStatus.awaitingConfirmation => 'Report sent',
    RequestStatus.disputed => 'Problem reported',
    _ => statusLabel(status),
  };
}
