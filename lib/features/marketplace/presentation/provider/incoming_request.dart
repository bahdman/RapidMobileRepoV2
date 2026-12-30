import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:rapid_app/route_names.dart';

import '../../data/models/service_request.dart';
import '../../data/services/realtime_service.dart';
import '../../state/marketplace.dart';
import '../job/countdown.dart';
import '../job/job_actions.dart';
import '../job/job_cards.dart';
import '../job/job_cubit.dart';
import '../job/job_tile.dart';
import '../widgets/forms.dart';
import '../widgets/ui.dart';

/// Shows a new request over whatever the provider is doing. Missing two in a row
/// switches their availability off, so it has to be hard to miss.
class IncomingRequests extends StatefulWidget {
  final Widget child;
  const IncomingRequests({super.key, required this.child});

  @override
  State<IncomingRequests> createState() => _IncomingRequestsState();
}

class _IncomingRequestsState extends State<IncomingRequests> {
  late final Marketplace _market = context.read<Marketplace>();
  late final StreamSubscription<RealtimeEvent> _events;
  final _shown = <String>{};
  bool _isShowing = false;
  bool _checkAgain = false;

  @override
  void initState() {
    super.initState();
    _events = _market.realtime.events.listen((event) {
      if (event is Reconnected ||
          (event is RequestChanged &&
              event.status == RequestStatus.requested.index)) {
        _check();
      }
    });
    _check();
  }

  @override
  void dispose() {
    _events.cancel();
    super.dispose();
  }

  Future<void> _check() async {
    if (_isShowing) {
      _checkAgain = true;
      return;
    }
    _isShowing = true;
    try {
      do {
        _checkAgain = false;
        final jobs = await _market.requests.list(Actor.provider);
        final job = jobs
            .where(
              (j) =>
                  j.status == RequestStatus.requested && !_shown.contains(j.id),
            )
            .firstOrNull;
        if (job == null || !mounted) break;
        _shown.add(job.id);
        if (!_isOpen(job.id)) {
          await Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute<void>(
              fullscreenDialog: true,
              builder: (_) => IncomingRequestScreen(id: job.id),
            ),
          );
        }
        _checkAgain = true;
      } while (_checkAgain && mounted);
    } catch (_) {
      // The list on the home tab shows it as well
    } finally {
      _isShowing = false;
    }
  }

  /// The provider is already looking at it.
  bool _isOpen(String id) {
    final open = GoRouter.of(context).routerDelegate.currentConfiguration;
    return open.isNotEmpty &&
        open.last.matchedLocation.startsWith('/${AppRoutes.job}/$id');
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class IncomingRequestScreen extends StatefulWidget {
  final String id;
  const IncomingRequestScreen({super.key, required this.id});

  @override
  State<IncomingRequestScreen> createState() => _IncomingRequestScreenState();
}

class _IncomingRequestScreenState extends State<IncomingRequestScreen> {
  late final JobCubit _cubit;
  late final Timer _ring;
  int _rings = 0;

  @override
  void initState() {
    super.initState();
    final market = context.read<Marketplace>();
    _cubit = JobCubit(widget.id, market.requests, market.realtime);
    _alert();
    // For half a minute. After that the countdown on the screen has to do.
    _ring = Timer.periodic(const Duration(seconds: 2), (timer) {
      _alert();
      if (++_rings >= 15) timer.cancel();
    });
  }

  void _alert() {
    HapticFeedback.vibrate();
    SystemSound.play(SystemSoundType.alert);
  }

  @override
  void dispose() {
    _ring.cancel();
    _cubit.close();
    super.dispose();
  }

  void _onChange(BuildContext context, JobState state) {
    final job = state.job;
    if (job == null || job.status == RequestStatus.requested) return;
    // Only the first time, while this screen is on top
    if (!(ModalRoute.of(context)?.isCurrent ?? false)) return;
    _ring.cancel();
    final isAccepted = !job.status.isFinished;
    final router = GoRouter.of(context);
    Navigator.pop(context);
    if (isAccepted) {
      router.pushNamed(AppRoutes.job, pathParameters: {'id': job.id});
    } else if (job.status != RequestStatus.declined) {
      showGlobalSnackBar('This request is no longer there.');
    }
  }

  @override
  Widget build(BuildContext context) => BlocConsumer<JobCubit, JobState>(
    bloc: _cubit,
    listener: _onChange,
    builder: (context, state) {
      final job = state.job;
      final error = state.error;
      if (job == null) {
        return MarketScaffold(
          title: 'New request',
          body: error == null
              ? const Loading()
              : ErrorView(message: errorText(error), onRetry: _cubit.load),
        );
      }
      final problem = job.problem;
      final callOut = job.callOut;
      final area = [problem?.city, problem?.state].nonNulls.join(', ');
      return MarketScaffold(
        title: 'New request',
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              openJob(context, job.id);
            },
            child: const Txt.strong(
              'Details',
              size: 14,
              color: AppColors.primary,
            ),
          ),
        ],
        bottom: Row(
          children: [
            if (job.can(RequestAction.decline)) ...[
              Expanded(
                child: AsyncButton(
                  text: 'Decline',
                  outline: true,
                  onPressed: () =>
                      performAction(context, _cubit, RequestAction.decline),
                ),
              ),
              SizedBox(width: 10.w),
            ],
            if (job.can(RequestAction.accept))
              Expanded(
                flex: 2,
                child: AsyncButton(
                  text: 'Accept',
                  onPressed: () =>
                      performAction(context, _cubit, RequestAction.accept),
                ),
              ),
          ],
        ),
        body: ListView(
          padding: EdgeInsets.all(20.w),
          children: [
            if (job.expiresAt != null)
              Center(
                child: Countdown(
                  until: job.expiresAt!,
                  onDone: _cubit.load,
                  builder: (context, left) => Column(
                    children: [
                      Txt(
                        countdownText(left),
                        size: 52,
                        weight: FontWeight.w700,
                        color: left.inSeconds < 60 ? Tone.bad : Tone.warn,
                      ),
                      gap(3),
                      const Muted('left to answer'),
                    ],
                  ),
                ),
              ),
            gap(20),
            MarketCard(
              child: Column(
                children: [
                  ValueRow('Customer', job.otherName),
                  ValueRow(
                    'When',
                    job.isNow ? 'Now' : dateTimeText(job.preferredAt),
                    strong: true,
                  ),
                  ValueRow(
                    'Where',
                    job.isVisit
                        ? [
                            'You go to them',
                            if (area.isNotEmpty) area,
                          ].join(', ')
                        : 'They come to you',
                  ),
                  ValueRow(
                    'Distance',
                    'about ${plural(job.travelMinutes, 'minute')}',
                  ),
                  if (callOut != null)
                    ValueRow(
                      'Call-out fee',
                      money(callOut.fee, callOut.currency),
                      strong: true,
                    ),
                ],
              ),
            ),
            if (job.isCloseToAnotherJob)
              const Note(
                'You have another job within 3 hours of this one.',
                color: Tone.warn,
                icon: Icons.event_repeat_rounded,
              ),
            ProblemCard(job),
            const Muted(
              'Missing two requests in a row switches your availability off.',
              align: TextAlign.center,
            ),
          ],
        ),
      );
    },
  );
}
