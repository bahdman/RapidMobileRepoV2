import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:rapid_app/core/models/api_error.dart';

import '../../data/models/json.dart';
import '../../data/models/service_request.dart';
import '../../data/services/file_service.dart';
import '../../data/services/location_service.dart';
import '../../marketplace_navigation.dart';
import '../../state/marketplace.dart';
import '../common/social_sheets.dart';
import '../widgets/files.dart';
import '../widgets/forms.dart';
import '../widgets/ui.dart';
import 'job_cubit.dart';
import 'quote_editor.dart';
import 'repair_report_editor.dart';

/// Answered on the card that shows the question, so they need no button of
/// their own.
const inlineActions = {
  RequestAction.respondToTime,
  RequestAction.respondToQuote,
  RequestAction.respondToStay,
  RequestAction.newArrivalCode,
};

/// The one action that moves the job on, or null.
RequestAction? primaryAction(ServiceRequest job) =>
    const [
          RequestAction.accept,
          RequestAction.confirmCompletion,
          RequestAction.startTrip,
          RequestAction.confirmArrival,
          RequestAction.startWork,
          RequestAction.submitRepairReport,
          RequestAction.sendQuote,
        ]
        .where(job.can)
        // Correcting a report is possible then, but not the next step
        .where(
          (a) => a != RequestAction.submitRepairReport || job.report == null,
        )
        // Waiting for an answer to the quote that is there
        .where(
          (a) =>
              a != RequestAction.sendQuote ||
              job.latestQuote?.status != OfferStatus.waiting,
        )
        .firstOrNull;

/// Shown next to the main one, because both answer the same question.
RequestAction? secondaryAction(ServiceRequest job) =>
    switch (primaryAction(job)) {
      RequestAction.accept when job.can(RequestAction.decline) =>
        RequestAction.decline,
      RequestAction.confirmCompletion when job.can(RequestAction.openDispute) =>
        RequestAction.openDispute,
      // They may have gone without telling the app
      RequestAction.startTrip when job.can(RequestAction.confirmArrival) =>
        RequestAction.confirmArrival,
      _ => null,
    };

String actionLabel(RequestAction action, ServiceRequest job) =>
    switch (action) {
      RequestAction.accept => 'Accept',
      RequestAction.decline => 'Decline',
      RequestAction.cancel => 'Cancel the job',
      RequestAction.proposeTime => 'Suggest another time',
      RequestAction.respondToTime => 'Answer the new time',
      RequestAction.startTrip => 'Start trip',
      RequestAction.confirmArrival =>
        job.isVisit ? 'I have arrived' : 'The customer is here',
      RequestAction.newArrivalCode => 'Get a new code',
      RequestAction.sendQuote =>
        job.quotes.isEmpty ? 'Send a quote' : 'Send a new quote',
      RequestAction.respondToQuote => 'Answer the quote',
      RequestAction.requestStay => 'Ask to keep the car longer',
      RequestAction.respondToStay => 'Answer the question',
      RequestAction.startWork => 'Start work',
      RequestAction.submitRepairReport =>
        job.report == null ? 'Finish and report' : 'Correct the report',
      RequestAction.waiveCallOutFee => 'Waive the call-out fee',
      RequestAction.endWithoutRepair => 'End without a repair',
      RequestAction.confirmCompletion => "Confirm it's done",
      RequestAction.openDispute => 'Report a problem',
    };

IconData actionIcon(RequestAction action) => switch (action) {
  RequestAction.cancel || RequestAction.decline => Icons.close_rounded,
  RequestAction.proposeTime => Icons.edit_calendar_outlined,
  RequestAction.startTrip => Icons.navigation_outlined,
  RequestAction.confirmArrival => Icons.pin_drop_outlined,
  RequestAction.sendQuote => Icons.request_quote_outlined,
  RequestAction.requestStay => Icons.garage_outlined,
  RequestAction.waiveCallOutFee => Icons.money_off_rounded,
  RequestAction.endWithoutRepair => Icons.do_not_disturb_on_outlined,
  RequestAction.openDispute => Icons.report_problem_outlined,
  RequestAction.submitRepairReport => Icons.assignment_outlined,
  _ => Icons.check_rounded,
};

/// Asks for what [action] needs and runs it. Throws when the call fails outside
/// a form that shows its own errors.
Future<void> performAction(
  BuildContext context,
  JobCubit cubit,
  RequestAction action,
) async {
  final job = cubit.state.job;
  if (job == null) return;
  switch (action) {
    case RequestAction.accept:
      try {
        await cubit.act(action);
      } catch (e) {
        final isBusy = ApiError.from(e).code == ApiErrorCode.providerBusy;
        if (!isBusy || !context.mounted) rethrow;
        await showSheet<void>(
          context,
          title: 'Finish your current job first',
          text:
              'If that car stays at your workshop, open that job and ask the '
              'customer to agree. Then you can take this one.',
          builder: (context) =>
              RapidButton(text: 'OK', onPressed: () => Navigator.pop(context)),
        );
      }

    case RequestAction.startWork || RequestAction.newArrivalCode:
      await cubit.act(action);

    case RequestAction.decline ||
        RequestAction.cancel ||
        RequestAction.endWithoutRepair:
      await _askReason(context, cubit, job, action);

    case RequestAction.proposeTime:
      final now = DateTime.now();
      final time = await pickDateTime(
        context,
        first: now.add(const Duration(hours: 1, minutes: 5)),
        last: now.add(const Duration(days: 30)),
        initial: job.agreedAt ?? job.preferredAt,
      );
      if (time == null) return;
      await cubit.act(action, {'proposedAt': momentToJson(time)});
      showGlobalSnackBar('Time suggested');

    case RequestAction.startTrip:
      await cubit.act(action);
      if (context.mounted && job.isVisit) await shareTrip(context, job.id);

    case RequestAction.confirmArrival:
      await showSheet<void>(
        context,
        title: 'Enter the arrival code',
        text:
            'Ask ${job.otherName} for the 4-digit code in their app. It shows '
            'that you are together.',
        builder: (_) => _ArrivalForm(cubit),
      );

    case RequestAction.sendQuote:
      await openPage<void>(context, QuoteEditorScreen(cubit));

    case RequestAction.submitRepairReport:
      await openPage<void>(context, RepairReportEditorScreen(cubit));

    case RequestAction.requestStay:
      await showSheet<void>(
        context,
        title: 'Keep the car longer',
        text:
            'Once ${job.otherName} agrees, you can take another job that is '
            'needed now. Without it you cannot.',
        builder: (_) => _StayForm(cubit),
      );

    case RequestAction.waiveCallOutFee:
      final callOut = job.callOut;
      final hasSubsidy = (callOut?.subsidyAmount ?? 0) > 0;
      final sure = await confirm(
        context,
        title: 'Waive the call-out fee?',
        text: callOut == null
            ? null
            : '${job.otherName} no longer owes you '
                  '${money(callOut.customerAmount, callOut.currency)}.'
                  '${hasSubsidy ? ' You also give up the '
                            '${money(callOut.subsidyAmount, callOut.currency)} '
                            'from RAPID.' : ''} You cannot undo this.',
        yes: 'Waive the fee',
      );
      if (sure) await cubit.act(action);

    case RequestAction.confirmCompletion:
      await showSheet<void>(
        context,
        title: 'Is the job done?',
        text:
            'After this you can no longer chat with or call the provider in '
            'the app.',
        builder: (_) => _CompletionForm(cubit),
      );

    case RequestAction.openDispute:
      await showSheet<void>(
        context,
        title: 'What went wrong?',
        text:
            'RAPID looks at it and decides. You paid the provider directly, so '
            'RAPID cannot refund you.',
        builder: (_) => _DisputeForm(cubit),
      );

    case RequestAction.respondToTime:
    case RequestAction.respondToQuote:
    case RequestAction.respondToStay:
      break;
  }
}

/// Explains sharing before the phone asks for permission. The job goes on
/// without the map when the provider says no.
Future<void> shareTrip(BuildContext context, String requestId) async {
  final market = context.read<Marketplace>();
  if (!await market.location.hasPermission()) {
    if (!context.mounted) return;
    final agrees = await confirm(
      context,
      title: 'Share your location during this trip',
      text:
          'The customer sees where you are from now until you arrive. We keep '
          'only your latest position, and delete it when the trip ends.',
      yes: 'Share my location',
      no: 'Not now',
    );
    if (!agrees) return;
  }
  try {
    await market.trips.start(requestId);
  } on LocationUnavailable catch (e) {
    showGlobalSnackBar('${e.message} The job goes on without the map.');
  } catch (_) {
    showGlobalSnackBar('Your location is not shared. The job goes on.');
  }
}

Future<void> _askReason(
  BuildContext context,
  JobCubit cubit,
  ServiceRequest job,
  RequestAction action,
) {
  // The arrival is what makes the fee owed
  final callOut = job.callOut;
  final owes =
      callOut != null &&
      callOut.isOwed &&
      !callOut.isWaived &&
      callOut.customerAmount > 0;
  return showSheet<void>(
    context,
    title: switch (action) {
      RequestAction.decline => 'Decline this job?',
      RequestAction.cancel => 'Cancel this job?',
      _ => 'End without a repair?',
    },
    text: owes
        ? 'The call-out fee of '
              '${money(callOut.customerAmount, callOut.currency)} is still owed.'
        : action == RequestAction.cancel && !job.isProviderView
        ? 'Cancelling is free until the provider arrives.'
        : null,
    builder: (_) => _ReasonForm(
      cubit: cubit,
      action: action,
      isRequired: action == RequestAction.cancel && job.isProviderView,
      reasons: switch ((job.viewer, action)) {
        (_, RequestAction.decline) => const [5, 4, 6, 8, 0],
        (Actor.customer, RequestAction.cancel) => const [1, 2, 3, 9, 10, 0],
        (Actor.provider, RequestAction.cancel) => const [5, 4, 9, 6, 10, 0],
        (Actor.customer, _) => const [7, 1, 3, 6, 10, 0],
        (Actor.provider, _) => const [7, 8, 6, 9, 10, 0],
      },
    ),
  );
}

class _ReasonForm extends StatefulWidget {
  final JobCubit cubit;
  final RequestAction action;
  final List<int> reasons;
  final bool isRequired;
  const _ReasonForm({
    required this.cubit,
    required this.action,
    required this.reasons,
    required this.isRequired,
  });

  @override
  State<_ReasonForm> createState() => _ReasonFormState();
}

class _ReasonFormState extends State<_ReasonForm> {
  final _text = TextEditingController();
  int? _reason;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _text.text.trim();
    if (_reason == null && widget.isRequired) {
      return showGlobalSnackBar('Choose a reason.', isError: true);
    }
    if (_reason == 0 && text.isEmpty) {
      return showGlobalSnackBar('Say why in a few words.', isError: true);
    }
    await widget.cubit.act(widget.action, {
      'reasonCode': ?_reason,
      if (text.isNotEmpty) 'reason': text,
    });
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Txt.strong(widget.isRequired ? 'Why?' : 'Why? (optional)'),
      gap(10),
      ChoiceChips<int>(
        options: {for (final code in widget.reasons) code: endReasons[code]!},
        value: _reason,
        onChanged: (v) => setState(() => _reason = v == _reason ? null : v),
      ),
      if (_reason == 0) ...[
        gap(14),
        Input(_text, hint: 'What happened?', maxLines: 4, maxLength: 500),
      ],
      if (_reason == 10) ...[
        gap(14),
        const Note(
          'If you are in danger, call the emergency services. You can also '
          'report this person from the menu of the job.',
          color: Tone.bad,
          icon: Icons.emergency_outlined,
        ),
      ],
      gap(20),
      AsyncButton(
        text: switch (widget.action) {
          RequestAction.decline => 'Decline',
          RequestAction.cancel => 'Cancel the job',
          _ => 'End the job',
        },
        color: AppColors.tertiaryRed,
        onPressed: _send,
      ),
      gap(10),
      RapidButton(
        text: 'Go back',
        isOutline: true,
        onPressed: () => Navigator.pop(context),
      ),
    ],
  );
}

class _ArrivalForm extends StatefulWidget {
  final JobCubit cubit;
  const _ArrivalForm(this.cubit);

  @override
  State<_ArrivalForm> createState() => _ArrivalFormState();
}

class _ArrivalFormState extends State<_ArrivalForm> {
  final _code = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    try {
      await widget.cubit.act(RequestAction.confirmArrival, {
        'code': _code.text,
      });
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = errorText(e);
        _code.clear();
      });
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      TextField(
        controller: _code,
        autofocus: true,
        textAlign: TextAlign.center,
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(4),
        ],
        onChanged: (_) => setState(() => _error = null),
        style: textStyle(
          context,
          size: 36,
          weight: FontWeight.w700,
        ).copyWith(letterSpacing: 16.w),
        decoration: InputDecoration(
          hintText: '0000',
          hintStyle: textStyle(
            context,
            size: 36,
            weight: FontWeight.w700,
            color: context.lineColor,
          ).copyWith(letterSpacing: 16.w),
          fillColor: context.cardColor,
        ),
      ),
      if (_error != null) ...[
        gap(10),
        Txt(_error!, color: Tone.bad, align: TextAlign.center),
      ],
      gap(16),
      AsyncButton(
        text: 'Confirm arrival',
        onPressed: _code.text.length == 4 ? _check : null,
      ),
    ],
  );
}

class _StayForm extends StatefulWidget {
  final JobCubit cubit;
  const _StayForm(this.cubit);

  @override
  State<_StayForm> createState() => _StayFormState();
}

class _StayFormState extends State<_StayForm> {
  final _reason = TextEditingController();
  DateTime? _readyAt;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final reason = _reason.text.trim();
    if (_readyAt == null || reason.isEmpty) {
      return showGlobalSnackBar(
        'Say when the car is ready, and why it takes longer.',
        isError: true,
      );
    }
    await widget.cubit.act(RequestAction.requestStay, {
      'readyAt': momentToJson(_readyAt!),
      'reason': reason,
    });
    if (!mounted) return;
    showGlobalSnackBar('Question sent');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Field(
        label: 'When is the car ready?',
        child: PickerField(
          value: _readyAt == null ? null : dateTimeText(_readyAt),
          hint: 'Choose a date and time',
          icon: Icons.calendar_today_rounded,
          onTap: () async {
            final now = DateTime.now();
            final picked = await pickDateTime(
              context,
              first: now.add(const Duration(hours: 1, minutes: 5)),
              last: now.add(const Duration(days: 90)),
              initial: _readyAt,
            );
            if (picked != null && mounted) setState(() => _readyAt = picked);
          },
        ),
      ),
      Field(
        label: 'Why does it take longer?',
        child: Input(
          _reason,
          hint: 'e.g. The part arrives on Thursday',
          maxLines: 4,
          maxLength: 500,
        ),
      ),
      AsyncButton(text: 'Ask the customer', onPressed: _send),
    ],
  );
}

class _CompletionForm extends StatefulWidget {
  final JobCubit cubit;
  const _CompletionForm(this.cubit);

  @override
  State<_CompletionForm> createState() => _CompletionFormState();
}

class _CompletionFormState extends State<_CompletionForm> {
  final _paid = TextEditingController();

  @override
  void dispose() {
    _paid.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    await widget.cubit.act(RequestAction.confirmCompletion, {
      'paidAmount': ?double.tryParse(_paid.text),
    });
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Field(
        label: 'How much did you pay?',
        optional: true,
        hint: 'This helps us give better price estimates.',
        child: Input.number(
          _paid,
          decimals: true,
          suffix: widget.cubit.state.job?.currency,
        ),
      ),
      AsyncButton(text: 'Yes, the job is done', onPressed: _confirm),
      gap(10),
      RapidButton(
        text: 'Not yet',
        isOutline: true,
        onPressed: () => Navigator.pop(context),
      ),
    ],
  );
}

class _DisputeForm extends StatefulWidget {
  final JobCubit cubit;
  const _DisputeForm(this.cubit);

  @override
  State<_DisputeForm> createState() => _DisputeFormState();
}

class _DisputeFormState extends State<_DisputeForm> {
  final _details = TextEditingController();
  int? _reason;
  List<String> _photos = [];

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final details = _details.text.trim();
    if (_reason == 4 && details.isEmpty) {
      return showGlobalSnackBar('Tell us what happened.', isError: true);
    }
    try {
      await widget.cubit.act(RequestAction.openDispute, {
        'reasonCode': _reason,
        if (details.isNotEmpty) 'details': details,
        'photoFileIds': _photos,
      });
    } catch (e) {
      if (mounted && ApiError.from(e).code == ApiErrorCode.fileInvalid) {
        setState(() => _photos = []);
      }
      rethrow;
    }
    if (!mounted) return;
    showGlobalSnackBar('We will look at it and let you know.');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      ChoiceChips.indexed(
        labels: disputeReasons,
        value: _reason,
        onChanged: (v) => setState(() => _reason = v),
      ),
      gap(16),
      Input(
        _details,
        hint: _reason == 4 ? 'What happened?' : 'What happened? (optional)',
        maxLines: 5,
        maxLength: 1000,
      ),
      Field(
        label: 'Photos',
        optional: true,
        child: PhotoPicker(
          fileIds: _photos,
          purpose: FilePurpose.repair,
          onChanged: (photos) => setState(() => _photos = photos),
        ),
      ),
      AsyncButton(
        text: 'Send to RAPID',
        color: AppColors.tertiaryRed,
        onPressed: _reason == null ? null : _send,
      ),
    ],
  );
}

/// Accepts the quote, stay or time on a card, or refuses it.
class OfferButtons extends StatelessWidget {
  final JobCubit cubit;
  final RequestAction action;
  final Json body;
  final String yes;
  final String no;

  /// Asks why before refusing.
  final bool asksWhy;

  const OfferButtons({
    super.key,
    required this.cubit,
    required this.action,
    required this.body,
    required this.yes,
    required this.no,
    this.asksWhy = true,
  });

  Future<void> _refuse(BuildContext context) async {
    if (!asksWhy) {
      await cubit.act(action, {...body, 'accept': false});
      return;
    }
    await askForText(
      context,
      title: no,
      text: 'You can say why, so that they can make a better offer.',
      hint: 'Your reason (optional)',
      button: no,
      optional: true,
      onSubmit: (reason) => cubit.act(action, {
        ...body,
        'accept': false,
        if (reason.isNotEmpty) 'reason': reason,
      }),
    );
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: 14.h),
    child: Row(
      children: [
        Expanded(
          child: AsyncButton(
            text: no,
            outline: true,
            height: 48,
            onPressed: () => _refuse(context),
          ),
        ),
        SizedBox(width: 10.w),
        Expanded(
          child: AsyncButton(
            text: yes,
            height: 48,
            onPressed: () => cubit.act(action, {...body, 'accept': true}),
          ),
        ),
      ],
    ),
  );
}

/// Stops the job, so it is shown in red.
bool isEnding(RequestAction action) =>
    action == RequestAction.cancel ||
    action == RequestAction.decline ||
    action == RequestAction.endWithoutRepair ||
    action == RequestAction.openDispute;
