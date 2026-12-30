import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:rapid_app/core/models/api_error.dart';
import 'package:rapid_app/route_names.dart';

import '../../data/models/json.dart';
import '../../data/models/social.dart';
import '../../state/marketplace.dart';
import '../job/part_picker.dart';
import '../widgets/forms.dart';
import '../widgets/ui.dart';

/// Asks how a repair or a looked-up code turned out. An answer is final, so
/// everything is sent at the end. Closing the screen sends nothing.
class FollowUpScreen extends StatefulWidget {
  final String id;
  const FollowUpScreen({super.key, required this.id});

  @override
  State<FollowUpScreen> createState() => _FollowUpScreenState();
}

class _FollowUpScreenState extends State<FollowUpScreen> {
  FollowUp? _question;
  bool _loading = true;
  String? _error;

  int? _isFixed;
  int? _whatHappened;
  PartChoice? _part;
  bool _partUnknown = false;
  int? _verdict;
  int? _fixedBy;
  final _cost = TextEditingController();
  bool _costUnknown = false;
  bool _offersNewIssue = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _cost.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final all = await context.read<Marketplace>().preferences.followUps();
      if (!mounted) return;
      setState(() {
        _question = all.where((f) => f.id == widget.id).firstOrNull;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = errorText(e);
        _loading = false;
      });
    }
  }

  Json _answer() {
    if (_question!.isAfterJob) {
      return {
        'isFixed': ?_isFixed,
        if (_isFixed == 1) 'whatHappened': ?_whatHappened,
      };
    }
    final cost = double.tryParse(_cost.text);
    final part = _part;
    return {
      'isFixed': ?_isFixed,
      if (_partUnknown)
        'problemUnknown': true
      else if (part?.componentId != null)
        'componentId': part!.componentId
      else if (part != null)
        'otherProblem': part.name,
      'decodeVerdict': ?_verdict,
      if (_isFixed != 1) 'fixedBy': ?_fixedBy,
      if (_isFixed != 1 && _costUnknown)
        'costUnknown': true
      else if (_isFixed != 1 && cost != null) ...{
        'costAmount': cost,
        'currency': 'NGN',
      },
    };
  }

  Future<void> _send(Json answer) async {
    try {
      await context.read<Marketplace>().preferences.answerFollowUp(
        widget.id,
        answer,
      );
    } catch (e) {
      if (ApiError.from(e).code != ApiErrorCode.followUpClosed) rethrow;
      showGlobalSnackBar(errorText(e));
      if (mounted) Navigator.pop(context, true);
      return;
    }
    if (!mounted) return;
    if (answer.isNotEmpty && _question!.isAfterJob && _isFixed == 1) {
      setState(() => _offersNewIssue = true);
      return;
    }
    if (answer.isNotEmpty) {
      showGlobalSnackBar('Thanks. This helps other drivers.');
    }
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final question = _question;
    final canSend = question != null && !_offersNewIssue;
    return MarketScaffold(
      title: 'How did it go?',
      bottom: !canSend
          ? null
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AsyncButton(
                  text: 'Send answers',
                  onPressed: _isFixed == null ? null : () => _send(_answer()),
                ),
                gap(4),
                TextButton(
                  onPressed: () async {
                    try {
                      await _send(const {});
                    } catch (e) {
                      showGlobalSnackBar(errorText(e), isError: true);
                    }
                  },
                  child: const Text("I don't want to answer"),
                ),
              ],
            ),
      body: _loading
          ? const Loading()
          : _error != null
          ? ErrorView(
              message: _error!,
              onRetry: () {
                setState(() {
                  _error = null;
                  _loading = true;
                });
                _load();
              },
            )
          : question == null
          ? Center(
              child: EmptyView(
                icon: Icons.task_alt_rounded,
                title: 'Nothing to answer here',
                text: 'You already answered, or it was too long ago.',
                action: 'Go back',
                onAction: () => Navigator.pop(context),
              ),
            )
          : _offersNewIssue
          ? Center(
              child: EmptyView(
                icon: Icons.car_repair_rounded,
                color: Tone.warn,
                title: "Sorry it's not fixed",
                text: 'Describe the problem again and we find someone to help.',
                action: 'Describe the problem',
                onAction: () =>
                    context.pushReplacementNamed(AppRoutes.describeProblem),
              ),
            )
          : ListView(
              padding: EdgeInsets.all(20.w),
              children: question.isAfterJob
                  ? _jobQuestions(question)
                  : _lookupQuestions(question),
            ),
    );
  }

  Widget _about(IconData icon, String title, String text) => MarketCard(
    child: Row(
      children: [
        IconBadge(icon),
        SizedBox(width: 12.w),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [Txt.strong(title), gap(3), Muted(text)],
          ),
        ),
      ],
    ),
  );

  Widget _choice(
    String label,
    List<String> options,
    int? value,
    ValueChanged<int> onChanged,
  ) => Field(
    label: label,
    child: ChoiceChips.indexed(
      labels: options,
      value: value,
      onChanged: (v) => setState(() => onChanged(v)),
    ),
  );

  List<Widget> _jobQuestions(FollowUp question) => [
    _about(
      Icons.build_outlined,
      question.categoryName ?? 'Your repair',
      dateText(question.happenedAt),
    ),
    gap(12),
    _choice(
      'Is it still fixed?',
      const ['Yes', 'No', "Don't know"],
      _isFixed,
      (v) => _isFixed = v,
    ),
    if (_isFixed == 1)
      _choice(
        'What happened?',
        const [
          'The problem came back',
          'It was never fixed',
          'A new problem',
          "Don't know",
        ],
        _whatHappened,
        (v) => _whatHappened = v,
      ),
  ];

  List<Widget> _lookupQuestions(FollowUp question) => [
    _about(
      Icons.search_rounded,
      'Code ${question.code ?? ''}',
      [
        dateText(question.happenedAt),
        if (question.primaryCause != null)
          'RAPID suggested: ${question.primaryCause}',
      ].join(' · '),
    ),
    gap(12),
    _choice(
      'Has it been fixed?',
      const ['Yes', 'No', "Don't know"],
      _isFixed,
      (v) => _isFixed = v,
    ),
    if (_isFixed != null) ...[
      Field(
        label: 'What was the problem?',
        optional: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PickerField(
              value: _partUnknown ? null : _part?.name,
              hint: 'Choose the part',
              icon: Icons.search_rounded,
              onTap: () async {
                final part = await pickPart(
                  context,
                  title: 'What was the problem?',
                );
                if (part == null || !mounted) return;
                setState(() {
                  _part = part;
                  _partUnknown = false;
                });
              },
            ),
            gap(8),
            _unknown(
              _partUnknown,
              () => setState(() => _partUnknown = !_partUnknown),
            ),
          ],
        ),
      ),
      _choice(
        'Was RAPID right?',
        const ['Yes', 'Partly', 'No', "Don't know"],
        _verdict,
        (v) => _verdict = v,
      ),
      if (_isFixed != 1) ...[
        _choice(
          'Who fixed it?',
          const ['A mechanic', 'A dealer', 'Me', 'Someone else', "Don't know"],
          _fixedBy,
          (v) => _fixedBy = v,
        ),
        Field(
          label: 'What did it cost?',
          optional: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Input.number(
                _cost,
                decimals: true,
                suffix: 'NGN',
                onChanged: (_) {
                  if (_costUnknown) setState(() => _costUnknown = false);
                },
              ),
              gap(8),
              _unknown(_costUnknown, () {
                _cost.clear();
                setState(() => _costUnknown = !_costUnknown);
              }),
            ],
          ),
        ),
      ],
    ],
  ];

  Widget _unknown(bool value, VoidCallback onTap) => ChoiceChips<bool>(
    options: const {true: "Don't know"},
    value: value ? true : null,
    onChanged: (_) => onTap(),
  );
}
