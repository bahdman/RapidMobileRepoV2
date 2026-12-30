import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:rapid_app/core/models/api_error.dart';
import 'package:rapid_app/route_names.dart';

import '../../data/models/issue.dart';
import '../../data/models/service_request.dart';
import '../../marketplace_navigation.dart';
import '../../state/marketplace.dart';
import '../common/phone_sheet.dart';
import '../widgets/files.dart';
import '../widgets/forms.dart';
import '../widgets/maps.dart';
import '../widgets/ui.dart';
import 'describe_problem_screen.dart';

/// One problem: who can fix it, and the likely price.
class ProblemScreen extends StatefulWidget {
  final String issueId;
  const ProblemScreen({super.key, required this.issueId});

  @override
  State<ProblemScreen> createState() => _ProblemScreenState();
}

class _ProblemScreenState extends State<ProblemScreen> {
  late final Marketplace _market = context.read<Marketplace>();
  Issue? _issue;
  Matches? _matches;
  PriceEstimate? _estimate;
  bool _estimating = false;
  String? _error;
  String? _matchError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final issue = await _market.issues.one(widget.issueId);
      if (!mounted) return;
      setState(() {
        _issue = issue;
        _error = null;
      });
      if (!issue.isOpen || issue.activeRequest != null) return;
      // Separate, because the estimate can take a few seconds
      _loadEstimate();
      await _loadMatches();
    } catch (e) {
      if (!mounted) return;
      if (_issue == null) {
        setState(() => _error = errorText(e));
      } else {
        showGlobalSnackBar(errorText(e), isError: true);
      }
    }
  }

  Future<void> _loadMatches() async {
    try {
      final matches = await _market.issues.matches(widget.issueId);
      if (!mounted) return;
      setState(() {
        _matches = matches;
        _matchError = null;
      });
    } catch (e) {
      if (!mounted) return;
      if (ApiError.from(e).code == ApiErrorCode.issueNotOpen) {
        return _reloadIssue();
      }
      setState(() => _matchError = errorText(e));
    }
  }

  Future<void> _loadEstimate() async {
    if (_estimating) return;
    setState(() => _estimating = true);
    try {
      final estimate = await _market.issues.estimate(widget.issueId);
      if (mounted) setState(() => _estimate = estimate);
    } catch (_) {
      // Only a help, so leave it out
    } finally {
      if (mounted) setState(() => _estimating = false);
    }
  }

  Future<void> _reloadIssue() async {
    try {
      final issue = await _market.issues.one(widget.issueId);
      if (mounted) setState(() => _issue = issue);
    } catch (_) {}
  }

  Future<void> _openJob(String id) async {
    await context.pushNamed(AppRoutes.job, pathParameters: {'id': id});
    // It may have been declined, and then the problem is open again
    if (mounted) {
      setState(() => _matches = null);
      await _load();
    }
  }

  Future<void> _edit([int step = 0]) async {
    final issue = await openPage<Issue>(
      context,
      DescribeProblemScreen(
        args: DescribeArgs(issue: _issue, startStep: step),
      ),
    );
    if (issue == null || !mounted) return;
    setState(() {
      _issue = issue;
      _matches = null;
      _estimate = null;
    });
    await _load();
  }

  Future<void> _close() async {
    final sure = await confirm(
      context,
      title: 'Close this problem?',
      text: 'Do this when you no longer need help with it.',
      yes: 'Close it',
      no: 'Keep it open',
      danger: true,
    );
    if (!sure) return;
    try {
      await _market.issues.close(widget.issueId);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      showGlobalSnackBar(errorText(e), isError: true);
      await _reloadIssue();
    }
  }

  Future<void> _choose(ProviderMatch provider) async {
    final result = await showSheet<_SendResult>(
      context,
      title: provider.firstName,
      builder: (_) => _ProviderSheet(
        issue: _issue!,
        provider: provider,
      ),
    );
    if (result == null || !mounted) return;
    if (result.request != null) return _openJob(result.request!.id);
    // Unavailable, or someone was already asked
    setState(() => _matches = null);
    await _load();
    final active = _issue?.activeRequest;
    if (result.openActive && active != null && mounted) {
      await _openJob(active.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final issue = _issue;
    return MarketScaffold(
      title: 'Find a provider',
      actions: [
        if (issue != null && issue.isOpen && issue.activeRequest == null)
          PopupMenuButton<String>(
            icon: Icon(Icons.more_vert_rounded, color: context.textColor),
            onSelected: (value) => value == 'edit' ? _edit() : _close(),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'edit', child: Text('Edit problem')),
              PopupMenuItem(value: 'close', child: Text('No longer needed')),
            ],
          ),
      ],
      body: issue == null
          ? _error == null
                ? const Loading()
                : ErrorView(
                    message: _error!,
                    onRetry: () {
                      setState(() => _error = null);
                      _load();
                    },
                  )
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(20.w, 8.h, 20.w, 32.h),
                children: [
                  _IssueSummary(issue),
                  if (issue.activeRequest != null)
                    _statusNote(
                      'A provider has been asked',
                      'Open the job to see how it is going.',
                      'Open the job',
                      () => _openJob(issue.activeRequest!.id),
                    )
                  else if (!issue.isOpen)
                    _statusNote(
                      switch (issue.status) {
                        IssueStatus.expired => 'This problem expired',
                        IssueStatus.matched => 'This problem has a provider',
                        _ => 'This problem is closed',
                      },
                      'If you still need help, describe it again.',
                      'Describe a new problem',
                      () => context.pushReplacementNamed(
                        AppRoutes.describeProblem,
                      ),
                    )
                  else ...[
                    _estimateCard(),
                    ..._providers(issue),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _statusNote(
    String title,
    String text,
    String action,
    VoidCallback onTap,
  ) => EmptyView(
    icon: Icons.info_outline_rounded,
    title: title,
    text: text,
    action: action,
    onAction: onTap,
  );

  Widget _estimateCard() {
    final estimate = _estimate;
    if (estimate == null) {
      return _estimating ? const Skeleton(86) : const SizedBox.shrink();
    }
    if (!estimate.hasRange) {
      if (estimate.status != 1) return const SizedBox.shrink();
      return Note(
        'Add a vehicle or a longer description, and we may be able to '
        'estimate it.',
        title: 'No price estimate yet',
        icon: Icons.payments_outlined,
        action: GestureDetector(
          onTap: _edit,
          child: const Txt.strong(
            'Add details',
            size: 14,
            color: AppColors.primary,
          ),
        ),
      );
    }
    return MarketCard(
      color: context.tint(Tone.good),
      borderColor: Colors.transparent,
      child: Row(
        children: [
          const IconBadge(Icons.payments_outlined, color: Tone.good),
          SizedBox(width: 12.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Txt(
                  'Usually ${money(estimate.low!, estimate.currency)} to '
                  '${money(estimate.high!, estimate.currency)}',
                  size: 16,
                  weight: FontWeight.w700,
                ),
                const Muted(
                  'An estimate, not a quote. A call-out fee is not included.',
                  size: 13,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _providers(Issue issue) {
    if (_matchError != null) {
      return [
        EmptyView(
          icon: Icons.cloud_off_rounded,
          color: Tone.warn,
          title: "We couldn't load providers",
          text: _matchError,
          action: 'Try again',
          onAction: () {
            setState(() => _matchError = null);
            _loadMatches();
          },
        ),
      ];
    }
    final matches = _matches;
    if (matches == null) {
      return [
        const SectionTitle('Looking for providers near you…'),
        for (var i = 0; i < 3; i++) const Skeleton(104),
      ];
    }
    if (matches.providers.isEmpty) {
      return [
        EmptyView(
          icon: Icons.person_search_rounded,
          title: 'Nobody is free nearby right now',
          text: matches.radiusKm > 0
              ? 'We looked within ${matches.radiusKm} km. Try one of these:'
              : 'Try one of these:',
        ),
        RowGroup(
          children: [
            LinkRow(
              icon: Icons.refresh_rounded,
              title: 'Look again',
              onTap: () {
                setState(() => _matches = null);
                _loadMatches();
              },
            ),
            LinkRow(
              icon: Icons.schedule_rounded,
              title: issue.isNow ? 'Choose a later time' : 'Change the time',
              onTap: () => _edit(2),
            ),
            if (issue.serviceMode == 0)
              LinkRow(
                icon: Icons.garage_rounded,
                title: 'Go to a workshop instead',
                onTap: () => _edit(2),
              ),
            LinkRow(
              icon: Icons.category_outlined,
              title: 'Try another kind of help',
              onTap: () => _edit(1),
            ),
          ],
        ),
      ];
    }
    return [
      SectionTitle(
        '${plural(matches.providers.length, 'provider')} nearby',
        action: 'Refresh',
        onAction: () {
          setState(() => _matches = null);
          _loadMatches();
        },
      ),
      for (final provider in matches.providers)
        _ProviderCard(provider, onTap: () => _choose(provider)),
    ];
  }
}

class _IssueSummary extends StatelessWidget {
  final Issue issue;
  const _IssueSummary(this.issue);

  @override
  Widget build(BuildContext context) => MarketCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Txt(issue.title, size: 16, weight: FontWeight.w600, maxLines: 3),
        gap(4),
        Muted(
          [
            issue.vehicle?.name,
            issue.isNow
                ? 'As soon as possible'
                : dateTimeText(issue.preferredAt),
            issue.serviceMode == 0 ? 'At your place' : 'At the workshop',
          ].nonNulls.join(' · '),
        ),
        gap(10),
        Wrap(
          spacing: 6.w,
          runSpacing: 6.h,
          children: [
            Pill(issue.categoryName),
            for (final code in issue.faultCodes)
              Pill(code, color: Tone.warn),
          ],
        ),
        if (issue.photoFileIds.isNotEmpty) ...[
          gap(12),
          PhotoRow(issue.photoFileIds),
        ],
      ],
    ),
  );
}

class _ProviderCard extends StatelessWidget {
  final ProviderMatch provider;
  final VoidCallback onTap;
  const _ProviderCard(this.provider, {required this.onTap});

  @override
  Widget build(BuildContext context) => MarketCard(
    onTap: onTap,
    child: Row(
      children: [
        Face(provider.facePhotoFileId, size: 56),
        SizedBox(width: 14.w),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Txt.strong(provider.firstName, size: 16, maxLines: 1),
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
                  Muted('about ${provider.travelMinutes} min', size: 13),
                ],
              ),
              if (labelAtProof(provider.proofLabel) != null) ...[
                gap(6),
                Pill(
                  labelAtProof(provider.proofLabel)!,
                  color: Tone.good,
                  icon: Icons.verified_rounded,
                ),
              ],
            ],
          ),
        ),
        SizedBox(width: 8.w),
        if (provider.callOut != null)
          CallOutPrice(provider.callOut!)
        else
          Icon(Icons.chevron_right_rounded, color: context.mutedColor),
      ],
    ),
  );
}

String? labelAtProof(int? label) =>
    label != null && label >= 0 && label < proofLabels.length
    ? proofLabels[label]
    : null;

class CallOutPrice extends StatelessWidget {
  final CallOut callOut;
  const CallOutPrice(this.callOut, {super.key});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      if (callOut.subsidyAmount > 0)
        Text(
          money(callOut.fee, callOut.currency),
          style: textStyle(
            context,
            size: 13,
            color: context.mutedColor,
          ).copyWith(decoration: TextDecoration.lineThrough),
        ),
      Txt(
        money(callOut.customerAmount, callOut.currency),
        size: 16,
        weight: FontWeight.w700,
      ),
      const Muted('call-out', size: 12),
    ],
  );
}

class _SendResult {
  final ServiceRequest? request;
  final bool openActive;
  const _SendResult({this.request, this.openActive = false});
}

/// Shows what the customer is agreeing to, then sends the request.
class _ProviderSheet extends StatefulWidget {
  final Issue issue;
  final ProviderMatch provider;
  const _ProviderSheet({
    required this.issue,
    required this.provider,
  });

  @override
  State<_ProviderSheet> createState() => _ProviderSheetState();
}

class _ProviderSheetState extends State<_ProviderSheet> {
  late CallOut? _callOut = widget.provider.callOut;
  bool _feeChanged = false;

  Future<void> _send() async {
    try {
      final request = await context.read<Marketplace>().requests.send(
        issueId: widget.issue.id,
        providerId: widget.provider.id,
        callOutAmount: _callOut?.customerAmount ?? 0,
      );
      if (mounted) Navigator.pop(context, _SendResult(request: request));
    } catch (e) {
      final error = ApiError.from(e);
      if (!mounted) return;
      switch (error.code) {
        case ApiErrorCode.phoneRequired:
          if (await askForPhone(context) && mounted) await _send();
        case ApiErrorCode.callOutFeeChanged:
          final callOut = error.data?['callOut'];
          if (callOut is! Map<String, dynamic>) rethrow;
          setState(() {
            _callOut = CallOut.fromJson(callOut, currency: _callOut?.currency);
            _feeChanged = true;
          });
        case ApiErrorCode.providerUnavailable || ApiErrorCode.issueNotOpen:
          Navigator.pop(context, const _SendResult());
          showGlobalSnackBar(error.message, isError: true);
        case ApiErrorCode.issueHasActiveRequest:
          Navigator.pop(context, const _SendResult(openActive: true));
          showGlobalSnackBar(error.message, isError: true);
        default:
          rethrow;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = widget.provider;
    final callOut = _callOut;
    final proof = labelAtProof(provider.proofLabel);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Face(provider.facePhotoFileId, size: 72),
            SizedBox(width: 16.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Rating(
                    average: provider.ratingAverage,
                    count: provider.ratingCount,
                  ),
                  gap(6),
                  Muted('about ${provider.travelMinutes} min away', size: 14),
                  if (proof != null) ...[
                    gap(6),
                    Pill(
                      proof,
                      color: Tone.good,
                      icon: Icons.verified_rounded,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        gap(16),
        AreaMap(latitude: provider.latitude, longitude: provider.longitude),
        if (_feeChanged)
          const Note(
            'Check the new amount below before you send.',
            title: 'The call-out fee has changed',
            color: Tone.warn,
            icon: Icons.price_change_outlined,
          ),
        if (callOut != null)
          MarketCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ValueRow('Call-out fee', money(callOut.fee, callOut.currency)),
                if (callOut.subsidyAmount > 0)
                  ValueRow(
                    'RAPID pays',
                    '− ${money(callOut.subsidyAmount, callOut.currency)}',
                  ),
                ValueRow(
                  'You pay',
                  money(callOut.customerAmount, callOut.currency),
                  strong: true,
                ),
                gap(6),
                const Muted(
                  'You owe this once the provider arrives, even without a '
                  'repair. Until then, cancelling is free. The repair is quoted '
                  'separately, and you pay the provider directly.',
                ),
              ],
            ),
          )
        else
          const Note(
            'You go to the workshop, so there is no call-out fee. The repair '
            'is quoted when you are there.',
          ),
        gap(4),
        AsyncButton(
          text: _feeChanged ? 'Send with the new fee' : 'Send request',
          onPressed: _send,
        ),
        gap(8),
        Muted(
          widget.issue.isNow
              ? '${provider.firstName} has 5 minutes to answer.'
              : '${provider.firstName} has up to 12 hours to answer.',
          align: TextAlign.center,
        ),
      ],
    );
  }
}
