import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:rapid_app/route_names.dart';

import '../../data/models/service_request.dart';
import '../../data/models/social.dart';
import '../../data/services/realtime_service.dart';
import '../../state/marketplace.dart';
import '../../state/unread_cubit.dart';
import '../widgets/files.dart';
import '../widgets/paged_list.dart';
import '../widgets/ui.dart';
import 'countdown.dart';
import 'job_status.dart';

/// Opens a job and waits until its screen closes.
Future<void> openJob(BuildContext context, String id) =>
    context.pushNamed(AppRoutes.job, pathParameters: {'id': id});

class JobTile extends StatelessWidget {
  final RequestListItem job;
  final Actor as;
  final VoidCallback? onReturn;
  const JobTile(this.job, {super.key, required this.as, this.onReturn});

  @override
  Widget build(BuildContext context) {
    final isProvider = as == Actor.provider;
    final isNew = job.status == RequestStatus.requested;
    final expiresAt = job.expiresAt;
    // The car comes first: the service is often the same, and long
    final about = [
      job.vehicle,
      if (job.name != null) job.categoryName,
    ].nonNulls.join(' · ');
    return MarketCard(
      borderColor: isNew && isProvider ? Tone.warn : null,
      onTap: () async {
        await openJob(context, job.id);
        onReturn?.call();
      },
      child: Row(
        children: [
          isProvider
              ? IconBadge(
                  Icons.directions_car_outlined,
                  size: 48,
                  color: statusColor(job.status),
                )
              : Face(job.facePhotoFileId, size: 48),
          SizedBox(width: 14.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Txt.strong(
                        job.name ?? job.categoryName,
                        size: 16,
                        maxLines: 1,
                      ),
                    ),
                    SizedBox(width: 8.w),
                    if (isNew && expiresAt != null)
                      Countdown(
                        until: expiresAt,
                        builder: (_, left) => Txt.strong(
                          countdownText(left),
                          size: 14,
                          color: Tone.warn,
                        ),
                      )
                    else
                      Muted(
                        job.status.isFinished
                            ? dateText(job.endedAt)
                            : job.agreedAt != null
                            ? dateTimeText(job.agreedAt)
                            : agoText(job.sentAt),
                        size: 12.5,
                      ),
                  ],
                ),
                if (about.isNotEmpty) ...[
                  gap(3),
                  Muted(about, maxLines: 1, size: 13.5),
                ],
                gap(10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Pill(
                        statusLabel(job.status, isProvider: isProvider),
                        color: statusColor(job.status),
                      ),
                    ),

                    UnreadBadge(requestId: job.id),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The number of unread messages of one job, or of one side of the app.
class UnreadBadge extends StatelessWidget {
  final String? requestId;
  final Actor? as;
  const UnreadBadge({super.key, this.requestId, this.as});

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<UnreadCubit, List<UnreadChat>>(
        bloc: context.read<Marketplace>().unread,
        builder: (context, _) {
          final unread = context.read<Marketplace>().unread;
          final count = requestId != null
              ? unread.countFor(requestId!)
              : unread.total(as!);
          if (count == 0) return const SizedBox.shrink();
          return Semantics(
            label: plural(count, 'unread message'),
            child: Container(
              constraints: BoxConstraints(minWidth: 20.w),
              padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 2.h),
              decoration: BoxDecoration(
                color: AppColors.tertiaryRed,
                borderRadius: BorderRadius.circular(100.r),
              ),
              child: Txt(
                count > 99 ? '99+' : '$count',
                size: 12,
                weight: FontWeight.w700,
                color: Colors.white,
                align: TextAlign.center,
              ),
            ),
          );
        },
      );
}

/// Jobs under way or finished, kept up to date by the live connection.
class JobList extends StatefulWidget {
  final Actor as;
  final bool past;
  final Widget empty;
  final List<Widget> header;

  /// Shows no more than this, with the ones that wait for an answer first.
  final int? limit;

  /// Runs together with loading the first page.
  final Future<void> Function()? alsoLoad;

  const JobList({
    super.key,
    required this.as,
    required this.past,
    required this.empty,
    this.header = const [],
    this.limit,
    this.alsoLoad,
  });

  @override
  State<JobList> createState() => _JobListState();
}

class _JobListState extends State<JobList> {
  late final Marketplace _market = context.read<Marketplace>();
  final _list = GlobalKey<PagedListState<RequestListItem>>();
  late final StreamSubscription<RealtimeEvent> _events;
  Timer? _reload;

  @override
  void initState() {
    super.initState();
    _events = _market.realtime.events.listen((event) {
      if (event is! RequestChanged && event is! Reconnected) return;
      // One step can send several events
      _reload?.cancel();
      _reload = Timer(
        const Duration(milliseconds: 400),
        () => _list.currentState?.reload(),
      );
    });
  }

  @override
  void dispose() {
    _reload?.cancel();
    _events.cancel();
    super.dispose();
  }

  List<RequestListItem> _limited(List<RequestListItem> jobs) {
    final limit = widget.limit;
    if (limit == null) return jobs;
    bool isNew(RequestListItem job) => job.status == RequestStatus.requested;
    return [
      ...jobs.where(isNew),
      ...jobs.where((job) => !isNew(job)),
    ].take(limit).toList();
  }

  @override
  Widget build(BuildContext context) => PagedList<RequestListItem>(
    key: _list,
    load: (skip) async {
      final jobs = _market.requests
          .list(widget.as, past: widget.past, skip: skip)
          .then(_limited);
      if (skip > 0 || widget.alsoLoad == null) return jobs;
      return (await Future.wait<Object?>([jobs, widget.alsoLoad!()])).first
          as List<RequestListItem>;
    },
    header: widget.header,
    empty: widget.empty,
    itemBuilder: (_, job, reload) =>
        JobTile(job, as: widget.as, onReturn: reload),
  );
}
