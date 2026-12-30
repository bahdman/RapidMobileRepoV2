import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rapid_app/core/models/api_error.dart';

import '../../data/models/service_request.dart';
import '../../data/models/social.dart';
import '../../state/marketplace.dart';
import '../widgets/forms.dart';
import '../widgets/ui.dart';

/// Writes or changes the review of a job. True when saved.
Future<bool> showReviewSheet(
  BuildContext context, {
  required String requestId,
  required String providerName,
  JobReview? review,
}) async =>
    await showSheet<bool>(
      context,
      title: review == null ? 'How was $providerName?' : 'Change your review',
      builder: (_) => _ReviewForm(requestId: requestId, review: review),
    ) ??
    false;

class _ReviewForm extends StatefulWidget {
  final String requestId;
  final JobReview? review;
  const _ReviewForm({required this.requestId, this.review});

  @override
  State<_ReviewForm> createState() => _ReviewFormState();
}

class _ReviewFormState extends State<_ReviewForm> {
  late int _rating = widget.review?.rating ?? 0;
  late final _comment = TextEditingController(
    text: widget.review?.comment ?? '',
  );

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final comment = _comment.text.trim();
    await context.read<Marketplace>().social.saveReview(
      requestId: widget.requestId,
      id: widget.review?.id,
      rating: _rating,
      comment: comment.isEmpty ? null : comment,
    );
    if (!mounted) return;
    showGlobalSnackBar('Thanks for your review');
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Center(
        child: Stars(
          _rating,
          size: 40,
          onChanged: (value) => setState(() => _rating = value),
        ),
      ),
      gap(16),
      Input(
        _comment,
        hint: 'What went well, or not so well? (optional)',
        maxLines: 6,
        maxLength: 1000,
      ),
      const Muted(
        'Write only about this job. No insults, phone numbers or addresses. A '
        'bad review is fine.',
      ),
      gap(16),
      AsyncButton(
        text: 'Send review',
        onPressed: _rating == 0 ? null : _save,
      ),
    ],
  );
}

/// The provider's one answer to a review. True when sent.
Future<bool> showReplySheet(BuildContext context, String reviewId) async {
  final social = context.read<Marketplace>().social;
  final text = await askForText(
    context,
    title: 'Reply to this review',
    text: 'Everyone who sees the review sees your reply. You can reply once.',
    hint: 'Your reply',
    button: 'Send reply',
    maxLength: 1000,
    onSubmit: (text) => social.reply(reviewId, text),
  );
  return text != null;
}

/// Asks for one text. Returns it after [onSubmit] has worked, or null.
Future<String?> askForText(
  BuildContext context, {
  required String title,
  String? text,
  String? hint,
  required String button,
  int maxLength = 500,
  int maxLines = 5,
  bool optional = false,
  Future<void> Function(String text)? onSubmit,
}) => showSheet<String>(
  context,
  title: title,
  text: text,
  builder: (_) => _TextForm(
    hint: hint,
    button: button,
    maxLength: maxLength,
    maxLines: maxLines,
    optional: optional,
    onSubmit: onSubmit,
  ),
);

class _TextForm extends StatefulWidget {
  final String? hint;
  final String button;
  final int maxLength;
  final int maxLines;
  final bool optional;
  final Future<void> Function(String text)? onSubmit;

  const _TextForm({
    required this.hint,
    required this.button,
    required this.maxLength,
    required this.maxLines,
    required this.optional,
    required this.onSubmit,
  });

  @override
  State<_TextForm> createState() => _TextFormState();
}

class _TextFormState extends State<_TextForm> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final canSend = widget.optional || _text.text.trim().isNotEmpty;
    return Column(
      children: [
        Input(
          _text,
          hint: widget.hint,
          maxLines: widget.maxLines,
          maxLength: widget.maxLength,
          autofocus: true,
          onChanged: (_) => setState(() {}),
        ),
        gap(12),
        AsyncButton(
          text: widget.button,
          onPressed: !canSend
              ? null
              : () async {
                  final text = _text.text.trim();
                  await widget.onSubmit?.call(text);
                  if (context.mounted) Navigator.pop(context, text);
                },
        ),
      ],
    );
  }
}

/// [targetId] is the request's ID, except for a provider and a review.
Future<void> showReportSheet(
  BuildContext context, {
  required ReportTarget target,
  required String targetId,
  int? messageNumber,
}) => showSheet<void>(
  context,
  title: switch (target) {
    ReportTarget.message => 'Report this message',
    ReportTarget.review => 'Report this review',
    ReportTarget.job => 'Report this job',
    _ => 'Report this person',
  },
  text: 'They are not told that you reported them.',
  builder: (_) => _ReportForm(target, targetId, messageNumber),
);

class _ReportForm extends StatefulWidget {
  final ReportTarget target;
  final String targetId;
  final int? messageNumber;
  const _ReportForm(this.target, this.targetId, this.messageNumber);

  @override
  State<_ReportForm> createState() => _ReportFormState();
}

class _ReportFormState extends State<_ReportForm> {
  final _details = TextEditingController();
  int? _reason;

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
      await context.read<Marketplace>().social.report(
        target: widget.target,
        targetId: widget.targetId,
        messageNumber: widget.messageNumber,
        reasonCode: _reason!,
        details: details.isEmpty ? null : details,
      );
      showGlobalSnackBar('Thanks. We will look at your report.');
    } catch (e) {
      if (ApiError.from(e).code != ApiErrorCode.reportExists) rethrow;
      showGlobalSnackBar(errorText(e));
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ChoiceChips.indexed(
        labels: reportReasons,
        value: _reason,
        onChanged: (value) => setState(() => _reason = value),
      ),
      gap(16),
      if (_reason == 2)
        const Note(
          'If you are in danger, call the emergency services. We do not watch '
          'reports around the clock.',
          color: Tone.bad,
          icon: Icons.emergency_outlined,
        ),
      Input(
        _details,
        hint: _reason == 4 ? 'What happened?' : 'What happened? (optional)',
        maxLines: 5,
        maxLength: 1000,
      ),
      if (widget.target == ReportTarget.job)
        const Muted(
          'RAPID can read the chat of this job until the report is closed.',
        ),
      gap(16),
      AsyncButton(
        text: 'Send report',
        onPressed: _reason == null ? null : _send,
      ),
    ],
  );
}

/// Blocks the other person on a job. True when done.
Future<bool> confirmBlock(BuildContext context, ServiceRequest job) async {
  final social = context.read<Marketplace>().social;
  final sure = await confirm(
    context,
    title: 'Block ${job.otherName}?',
    text:
        "You will never be matched again, and they are not told."
        '${job.status.isFinished ? '' : ' This job goes on, with its chat, '
                  'until you cancel it.'}',
    yes: 'Block',
    danger: true,
  );
  if (!sure) return false;
  try {
    await social.block(job.id);
    showGlobalSnackBar('${job.otherName} is blocked');
    return true;
  } catch (e) {
    showGlobalSnackBar(errorText(e), isError: true);
    return false;
  }
}
