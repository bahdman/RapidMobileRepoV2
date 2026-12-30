import 'package:flutter/material.dart';

import '../../data/models/service_request.dart';
import '../widgets/ui.dart';

typedef StatusView = ({String title, String text, IconData icon, Color color});

/// Short, for lists.
String statusLabel(RequestStatus status, {bool isProvider = false}) =>
    switch (status) {
      RequestStatus.requested => isProvider ? 'New request' : 'Waiting',
      RequestStatus.accepted => 'Accepted',
      RequestStatus.onTheWay => 'On the way',
      RequestStatus.arrived => 'Arrived',
      RequestStatus.inProgress => 'Work started',
      RequestStatus.awaitingConfirmation =>
        isProvider ? 'Waiting for customer' : 'Ready to confirm',
      RequestStatus.disputed => 'With RAPID',
      RequestStatus.completed => 'Completed',
      RequestStatus.endedWithoutRepair => 'Ended without a repair',
      RequestStatus.declined => 'Declined',
      RequestStatus.expired => 'No answer',
      RequestStatus.cancelled => 'Cancelled',
    };

Color statusColor(RequestStatus status) => switch (status) {
  RequestStatus.requested || RequestStatus.awaitingConfirmation => Tone.warn,
  RequestStatus.disputed => Tone.bad,
  RequestStatus.completed => Tone.good,
  RequestStatus.endedWithoutRepair ||
  RequestStatus.declined ||
  RequestStatus.expired ||
  RequestStatus.cancelled => Tone.quiet,
  _ => Tone.info,
};

/// What is happening, and what this person should do about it.
StatusView statusView(ServiceRequest job) {
  final name = job.otherName;
  final isProvider = job.isProviderView;
  final color = statusColor(job.status);
  final quote = job.latestQuote;
  StatusView view(String title, String text, IconData icon) =>
      (title: title, text: text, icon: icon, color: color);

  switch (job.status) {
    case RequestStatus.requested:
      return isProvider
          ? view(
              'New request',
              '$name needs help. Answer before the time runs out.',
              Icons.notifications_active_outlined,
            )
          : view(
              'Waiting for $name',
              'We tell you as soon as they answer. You can cancel for free.',
              Icons.hourglass_top_rounded,
            );
    case RequestStatus.accepted:
      final when = job.agreedAt == null
          ? ''
          : ' Agreed for ${dateTimeText(job.agreedAt)}.';
      return view(
        isProvider ? 'You accepted this job' : '$name accepted',
        isProvider
            ? job.isVisit
                  ? 'Start the trip when you leave.$when'
                  : 'The customer comes to your workshop.$when'
            : job.isVisit
            ? 'They come to you.$when'
            : 'Go to the workshop.$when',
        Icons.handshake_outlined,
      );
    case RequestStatus.onTheWay:
      return view(
        isProvider ? 'You are on the way' : '$name is on the way',
        isProvider
            ? 'When you are together, ask for the arrival code.'
            : 'Have your arrival code ready.',
        Icons.navigation_outlined,
      );
    case RequestStatus.arrived:
      final text = switch (quote?.status) {
        null || OfferStatus.replaced =>
          isProvider
              ? 'Look at the car, then send a quote.'
              : '$name looks at the car and sends you a quote.',
        OfferStatus.waiting =>
          isProvider
              ? '$name is looking at your quote.'
              : 'Check the quote and answer it.',
        OfferStatus.accepted =>
          isProvider
              ? 'The quote is accepted, so you can start.'
              : 'You accepted the quote. $name can start now.',
        OfferStatus.rejected =>
          isProvider
              ? 'The quote was refused. You can send a new one.'
              : 'You refused the quote. $name can send a new one.',
      };
      return view(
        isProvider ? 'You are together' : '$name has arrived',
        text,
        Icons.pin_drop_outlined,
      );
    case RequestStatus.inProgress:
      return view(
        'Work has started',
        isProvider
            ? 'Send the report when you finish. Found more work? Send a new '
                  'quote first.'
            : quote?.status == OfferStatus.waiting
            ? '$name found more work. Check the new quote.'
            : 'You get a report when the work is done.',
        Icons.build_outlined,
      );
    case RequestStatus.awaitingConfirmation:
      final until = job.completesAt == null
          ? ''
          : ' The job completes by itself on ${dateTimeText(job.completesAt)}.';
      return view(
        isProvider ? 'Report sent' : 'Is your car fixed?',
        isProvider
            ? 'Waiting for $name to confirm.$until'
            : 'Read the report, then confirm or tell us about a problem.$until',
        Icons.assignment_turned_in_outlined,
      );
    case RequestStatus.disputed:
      return view(
        'RAPID is looking at it',
        isProvider
            ? '$name reported a problem. We let you both know what we decide.'
            : 'We let you both know what we decide.',
        Icons.gavel_rounded,
      );
    case RequestStatus.completed:
      return view(
        'Job completed',
        [
          if (job.endedAt != null) dateText(job.endedAt),
          if (job.customerPaidAmount != null)
            '${isProvider ? '$name says they' : 'You'} paid '
                '${money(job.customerPaidAmount!, job.currency)}',
        ].join(' · '),
        Icons.check_circle_outline_rounded,
      );
    case RequestStatus.endedWithoutRepair:
      return view(
        'Ended without a repair',
        _ending(job),
        Icons.do_not_disturb_on_outlined,
      );
    case RequestStatus.declined:
      return view(
        isProvider ? 'You declined' : '$name cannot take this job',
        _ending(job),
        Icons.event_busy_outlined,
      );
    case RequestStatus.expired:
      return view(
        isProvider ? 'You missed this request' : '$name did not answer',
        isProvider
            ? 'Missing two in a row switches your availability off.'
            : 'Your problem is still open, so you can ask someone else.',
        Icons.timer_off_outlined,
      );
    case RequestStatus.cancelled:
      return view('Job cancelled', _ending(job), Icons.cancel_outlined);
  }
}

/// "Ada: Price not agreed. The parts are too dear."
String _ending(ServiceRequest job) {
  final by = job.endedBy == null
      ? null
      : job.endedBy == job.viewer
      ? 'You'
      : job.otherName;
  final code = job.endReasonCode;
  final reason = [
    if (code != null && code != 0) endReasons[code],
    job.endReason,
  ].nonNulls.join('. ');
  if (reason.isEmpty) {
    return by == null || job.status == RequestStatus.declined
        ? ''
        : 'Ended by ${by == 'You' ? 'you' : by}.';
  }
  return by == null ? reason : '$by: $reason';
}
