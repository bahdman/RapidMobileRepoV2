import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:rapid_app/core/models/api_error.dart';
import 'package:rapid_app/route_names.dart';

import '../../data/models/catalogue.dart';
import '../../data/models/provider_profile.dart';
import '../../data/models/service_request.dart';
import '../../data/services/location_service.dart';
import '../../marketplace_config.dart';
import '../../marketplace_navigation.dart';
import '../../state/marketplace.dart';
import '../../state/provider_cubit.dart';
import '../common/mode_switch.dart';
import '../common/reviews_screen.dart';
import '../job/job_tile.dart';
import '../widgets/files.dart';
import '../widgets/forms.dart';
import '../widgets/maps.dart';
import '../widgets/paged_list.dart';
import '../widgets/ui.dart';
import 'sections.dart';

/// A tab with a large title, like the customer's.
class _Tab extends StatelessWidget {
  final String title;
  final Widget body;
  final Widget? below;
  final Widget? trailing;
  const _Tab({
    required this.title,
    required this.body,
    this.below,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.pageColor,
    body: SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(20.w, 16.h, 20.w, 8.h),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Txt(
                        title,
                        size: 26,
                        weight: FontWeight.w700,
                        maxLines: 1,
                      ),
                    ),
                    SizedBox(width: 12.w),
                    const ModeSwitch(to: Actor.customer),
                    ?trailing,
                  ],
                ),
                if (below != null) ...[gap(14), below!],
              ],
            ),
          ),
          Expanded(child: body),
        ],
      ),
    ),
  );
}

/// Builds [builder] once the profile is there.
class _WithProfile extends StatelessWidget {
  final Widget Function(BuildContext context, ProviderProfile profile) builder;
  const _WithProfile(this.builder);

  @override
  Widget build(BuildContext context) {
    final market = context.read<Marketplace>();
    return BlocBuilder<ProviderCubit, ProviderState>(
      bloc: market.provider,
      builder: (context, state) {
        final profile = state.profile;
        if (profile != null) return builder(context, profile);
        if (state.isLoaded) {
          return SingleChildScrollView(
            child: EmptyView(
              icon: Icons.handyman_outlined,
              title: 'You are not a provider yet',
              action: 'Become a provider',
              onAction: () => context.pushNamed(AppRoutes.becomeProvider),
            ),
          );
        }
        final error = state.error;
        return error == null
            ? const Loading()
            : ErrorView(
                message: errorText(error),
                onRetry: market.provider.load,
              );
      },
    );
  }
}

class ProviderHomeScreen extends StatelessWidget {
  const ProviderHomeScreen({super.key});

  @override
  Widget build(BuildContext context) => _Tab(
    title: 'Provider',
    trailing: IconButton(
      tooltip: 'Notifications',
      onPressed: () => context.pushNamed(AppRoutes.notification),
      icon: Icon(Icons.notifications_none_rounded, color: context.textColor),
    ),
    body: _WithProfile(
      (context, profile) => switch (profile.status) {
        ProviderStatus.draft ||
        ProviderStatus.changesRequested => _Setup(profile),
        ProviderStatus.submitted => _StatusPage(
          icon: Icons.hourglass_top_rounded,
          color: Tone.warn,
          title: 'We are reviewing your details',
          text:
              'We let you know as soon as you can start. You cannot change '
              'anything until then.',
        ),
        ProviderStatus.rejected => _StatusPage(
          icon: Icons.block_rounded,
          color: Tone.bad,
          title: 'Your profile was not approved',
          text: profile.statusReason,
        ),
        ProviderStatus.suspended => _StatusPage(
          icon: Icons.pause_circle_outline_rounded,
          color: Tone.bad,
          title: 'Your profile is suspended',
          text: profile.statusReason,
        ),
        ProviderStatus.approved => JobList(
          as: Actor.provider,
          past: false,
          limit: 4,
          alsoLoad: context.read<Marketplace>().provider.load,
          header: [
            _Availability(profile),
            if (!profile.services.any((s) => s.status == ReviewStatus.approved))
              Note(
                'Customers cannot find you until one of your services is '
                'approved.',
                color: Tone.warn,
                action: TextAction(
                  'See services',
                  onTap: () => openSection(context, ProviderSection.services),
                ),
              ),
            SectionTitle(
              'Your jobs',
              action: 'See all',
              onAction: () => context.goNamed(AppRoutes.providerJobs),
            ),
          ],
          empty: EmptyView(
            icon: Icons.inbox_outlined,
            title: 'No jobs right now',
            text: profile.isAvailable
                ? 'We notify you when someone nearby needs help.'
                : 'Go online to get requests near you.',
          ),
        ),
      },
    ),
  );
}

class _StatusPage extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String? text;
  const _StatusPage({
    required this.icon,
    required this.color,
    required this.title,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    final market = context.read<Marketplace>();
    return RefreshIndicator(
      onRefresh: market.provider.load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          gap(40),
          EmptyView(
            icon: icon,
            color: color,
            title: title,
            text: text,
            action: 'Use RAPID as a customer',
            onAction: () => switchMode(context, market.prefs, Actor.customer),
          ),
          const _SupportLink(),
        ],
      ),
    );
  }
}

class _SupportLink extends StatelessWidget {
  const _SupportLink();

  @override
  Widget build(BuildContext context) => MarketplaceConfig.supportEmail.isEmpty
      ? const SizedBox.shrink()
      : Center(
          child: TextButton(
            onPressed: () => writeEmail(MarketplaceConfig.supportEmail),
            child: const Text('Contact support'),
          ),
        );
}

/// What is left to fill in, then Submit.
class _Setup extends StatelessWidget {
  final ProviderProfile profile;
  const _Setup(this.profile);

  Future<void> _submit(BuildContext context) async {
    final market = context.read<Marketplace>();
    try {
      market.provider.show(await market.providers.submit());
    } catch (e) {
      // Shows what is missing according to the backend
      if (ApiError.from(e).code == ApiErrorCode.providerIncomplete) {
        await market.provider.load();
      }
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) {
    final needed = ProviderSection.values.where((s) => s.covers.isNotEmpty);
    final done = needed.where((s) => s.open(profile.missing).isEmpty).length;
    final isComplete = profile.missing.isEmpty;
    final next = needed
        .where((s) => s.open(profile.missing).isNotEmpty)
        .firstOrNull;
    return RefreshIndicator(
      onRefresh: context.read<Marketplace>().provider.load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(20.w, 8.h, 20.w, 32.h),
        children: [
          if (profile.status == ProviderStatus.changesRequested)
            Note(
              profile.statusReason ?? 'Check your details and send them again.',
              title: 'RAPID needs a change',
              color: Tone.warn,
              icon: Icons.edit_note_rounded,
            ),
          MarketCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Txt.title(isComplete ? 'Ready to send' : 'Finish your profile'),
                gap(4),
                Muted(
                  isComplete
                      ? 'We check your details before you get jobs.'
                      : '$done of ${needed.length} parts done',
                ),
                gap(12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(10.r),
                  child: LinearProgressIndicator(
                    value: done / needed.length,
                    minHeight: 8.h,
                    color: isComplete ? Tone.good : AppColors.primary,
                    backgroundColor: context.raisedColor,
                  ),
                ),
              ],
            ),
          ),
          RowGroup(
            children: [
              for (final section in ProviderSection.values)
                SectionRow(section, profile),
            ],
          ),
          gap(8),
          // Always leads somewhere, so nobody has to look for what is missing
          if (isComplete || next == null)
            AsyncButton(
              text: 'Send to RAPID',
              onPressed: isComplete ? () => _submit(context) : null,
            )
          else
            RapidButton(
              text: 'Continue: ${next.title}',
              onPressed: () => openSection(context, next),
            ),
        ],
      ),
    );
  }
}

class _Availability extends StatefulWidget {
  final ProviderProfile profile;
  const _Availability(this.profile);

  @override
  State<_Availability> createState() => _AvailabilityState();
}

class _AvailabilityState extends State<_Availability> {
  bool _busy = false;

  Future<void> _set(bool available) async {
    final market = context.read<Marketplace>();
    setState(() => _busy = true);
    try {
      await market.provider.setAvailable(available);
    } on LocationUnavailable catch (e) {
      showGlobalSnackBar(e.message, isError: true);
      if (e.needsSettings) await market.location.openSettings();
    } catch (e) {
      showGlobalSnackBar(errorText(e), isError: true);
      await market.provider.load();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isOn = widget.profile.isAvailable;
    final until = widget.profile.availableUntil;
    final quiet = isOn ? Colors.white.withValues(alpha: 0.85) : null;
    return MarketCard(
      color: isOn ? Tone.good : null,
      borderColor: isOn ? Colors.transparent : null,
      padding: EdgeInsets.all(18.w),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Txt(
                      isOn ? "You're online" : "You're offline",
                      size: 20,
                      weight: FontWeight.w700,
                      color: isOn ? Colors.white : null,
                    ),
                    gap(4),
                    Txt(
                      !isOn
                          ? 'Go online for 12 hours to get jobs near you.'
                          : until == null
                          ? 'Customers can find you now'
                          : 'Until ${dateTimeText(until)}',
                      size: 14,
                      color: quiet ?? context.mutedColor,
                    ),
                  ],
                ),
              ),
              SizedBox(width: 12.w),
              if (_busy)
                Padding(
                  padding: EdgeInsets.all(12.w),
                  child: SizedBox(
                    width: 24.w,
                    height: 24.w,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: isOn ? Colors.white : null,
                    ),
                  ),
                )
              else
                Semantics(
                  label: 'Available for jobs',
                  child: Switch(
                    value: isOn,
                    activeTrackColor: Colors.white.withValues(alpha: 0.35),
                    trackOutlineColor: const WidgetStatePropertyAll(
                      Colors.transparent,
                    ),
                    onChanged: _set,
                  ),
                ),
            ],
          ),
          if (isOn && until != null) ...[
            gap(6),
            TextAction(
              'Stay online 12 more hours',
              icon: Icons.update_rounded,
              color: Colors.white,
              onTap: _busy ? null : () => _set(true),
            ),
          ] else if (!isOn) ...[
            gap(12),
            Row(
              children: [
                Icon(
                  Icons.lock_outline_rounded,
                  size: 16.w,
                  color: context.mutedColor,
                ),
                SizedBox(width: 6.w),
                const Expanded(
                  child: Muted(
                    'We use your location for this. Customers see it only roughly.',
                    size: 13,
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

class ProviderJobsScreen extends StatefulWidget {
  const ProviderJobsScreen({super.key});

  @override
  State<ProviderJobsScreen> createState() => _ProviderJobsScreenState();
}

class _ProviderJobsScreenState extends State<ProviderJobsScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) => _Tab(
    title: 'Jobs',
    below: SegmentBar(
      labels: const ['Active', 'Past'],
      value: _tab,
      onChanged: (tab) => setState(() => _tab = tab),
    ),
    body: _WithProfile(
      (_, _) => JobList(
        key: ValueKey(_tab),
        as: Actor.provider,
        past: _tab == 1,
        empty: EmptyView(
          icon: _tab == 0 ? Icons.inbox_outlined : Icons.history_rounded,
          title: _tab == 0 ? 'No active jobs' : 'No past jobs',
          text: _tab == 0
              ? 'Requests appear here when you are available.'
              : 'Finished jobs and your reports stay here.',
        ),
      ),
    ),
  );
}

class ProviderEarningsScreen extends StatefulWidget {
  const ProviderEarningsScreen({super.key});

  @override
  State<ProviderEarningsScreen> createState() => _ProviderEarningsScreenState();
}

class _ProviderEarningsScreenState extends State<ProviderEarningsScreen> {
  static const _statuses = ['To be paid', 'Under review', 'Paid', 'Cancelled'];
  List<EarningsTotal> _totals = [];
  int? _status;

  @override
  Widget build(BuildContext context) => _Tab(
    title: 'Earnings',
    body: _WithProfile(
      (_, _) => PagedList<Payout>(
        key: ValueKey(_status),
        load: (skip) async {
          final page = await context.read<Marketplace>().providers.earnings(
            status: _status,
            skip: skip,
          );
          if (skip == 0 && mounted) setState(() => _totals = page.totals);
          return page.payouts;
        },
        header: [
          for (final total in _totals) _total(total),
          Padding(
            padding: EdgeInsets.only(top: 2.h, bottom: 18.h),
            child: const Muted(
              'What RAPID adds to your call-out fees. Customers pay you '
              'directly, so that is not counted here.',
            ),
          ),
          Padding(
            padding: EdgeInsets.only(bottom: 14.h),
            child: ChoiceChips<int?>(
              oneLine: true,
              options: {null: 'All', ..._statuses.asMap()},
              value: _status,
              onChanged: (status) => setState(() => _status = status),
            ),
          ),
        ],
        empty: const EmptyView(
          icon: Icons.payments_outlined,
          title: 'Nothing here yet',
          text: 'A payout appears when a job ends for which RAPID pays a part.',
        ),
        itemBuilder: (context, payout, _) => MarketCard(
          onTap: payout.requestId == null
              ? null
              : () => openJob(context, payout.requestId!),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Txt(
                      money(payout.amount, payout.currency),
                      size: 17,
                      weight: FontWeight.w700,
                    ),
                  ),
                  Pill(
                    labelAt(_statuses, payout.status) ?? '',
                    color: switch (payout.status) {
                      0 => Tone.info,
                      1 => Tone.warn,
                      2 => Tone.good,
                      _ => Tone.quiet,
                    },
                  ),
                ],
              ),
              gap(4),
              Muted('Earned ${dateText(payout.earnedAt)}'),
              if (payout.paidAt != null) ...[
                gap(3),
                Muted('Paid ${dateText(payout.paidAt)}'),
              ],
              if (payout.transferReference != null) ...[
                gap(3),
                Muted('Reference ${payout.transferReference}'),
              ],
              if (payout.status == 1) const _SupportLink(),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _total(EarningsTotal total) => MarketCard(
    color: AppColors.primary,
    borderColor: Colors.transparent,
    padding: EdgeInsets.all(20.w),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Txt('To be paid', size: 14, color: Colors.white),
        gap(4),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Txt(
            money(total.owed, total.currency),
            size: 34,
            weight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
        gap(16),
        Row(
          spacing: 16.w,
          children: [
            _part('Under review', money(total.held, total.currency)),
            _part('Paid so far', money(total.paid, total.currency)),
          ],
        ),
      ],
    ),
  );

  Widget _part(String label, String amount) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Txt(label, size: 13, color: Colors.white.withValues(alpha: 0.85)),
        gap(2),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Txt(
            amount,
            size: 16,
            weight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
      ],
    ),
  );
}

class ProviderProfileScreen extends StatelessWidget {
  const ProviderProfileScreen({super.key});

  static const _business = [
    ProviderSection.about,
    ProviderSection.services,
    ProviderSection.work,
    ProviderSection.hours,
    ProviderSection.photos,
  ];
  static const _private = [
    ProviderSection.identity,
    ProviderSection.bank,
    ProviderSection.terms,
  ];

  @override
  Widget build(BuildContext context) {
    final market = context.read<Marketplace>();
    return _Tab(
      title: 'Profile',
      body: _WithProfile(
        (context, profile) => RefreshIndicator(
          onRefresh: market.provider.load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(20.w, 8.h, 20.w, 32.h),
            children: [
              _header(context, profile),
              if (profile.lastChange case final change?) _changeNote(change),
              const SectionTitle('Your business'),
              RowGroup(
                children: [
                  for (final section in _business)
                    SectionRow(section, profile, brief: true),
                ],
              ),
              const SectionTitle('Private'),
              RowGroup(
                children: [
                  for (final section in _private)
                    SectionRow(section, profile, brief: true),
                ],
              ),
              const SectionTitle('App'),
              RowGroup(
                children: [
                  LinkRow(
                    icon: Icons.settings_outlined,
                    title: 'Settings',
                    onTap: () => context.pushNamed(AppRoutes.settings),
                  ),
                  LinkRow(
                    icon: Icons.swap_horiz_rounded,
                    title: 'Switch to customer',
                    onTap: () =>
                        switchMode(context, market.prefs, Actor.customer),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context, ProviderProfile profile) {
    final average = profile.ratingAverage;
    return MarketCard(
      child: Column(
        children: [
          Face(profile.facePhotoFileId, size: 76),
          gap(12),
          Txt(
            profile.displayName.isEmpty ? 'Your name' : profile.displayName,
            size: 20,
            weight: FontWeight.w700,
            align: TextAlign.center,
          ),
          if (profile.isApproved) ...[
            gap(16),
            IntrinsicHeight(
              child: Row(
                children: [
                  _figure(
                    average == null ? 'New' : average.toStringAsFixed(1),
                    'Rating',
                    star: average != null,
                  ),
                  _line(context),
                  _figure('${profile.completedJobs}', 'Jobs done'),
                  _line(context),
                  _figure('${profile.ratingCount}', 'Reviews'),
                ],
              ),
            ),
            gap(8),
            TextAction(
              'Read my reviews',
              onTap: () => openPage<void>(
                context,
                ReviewsScreen(providerId: profile.id, isMine: true),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _line(BuildContext context) =>
      VerticalDivider(width: 1, color: context.lineColor);

  Widget _figure(String value, String label, {bool star = false}) => Expanded(
    child: Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (star) ...[
              Icon(
                Icons.star_rounded,
                size: 18.w,
                color: AppColors.tertiaryOrange,
              ),
              SizedBox(width: 3.w),
            ],
            Txt(value, size: 18, weight: FontWeight.w700),
          ],
        ),
        gap(2),
        Muted(label, size: 13),
      ],
    ),
  );

  Widget _changeNote(ProviderChange change) => switch (change.status) {
    ReviewStatus.waiting => Note(
      '${changeText(change.fields)}. Customers see the old details until then.',
      title: 'RAPID is checking your change',
      color: Tone.warn,
      icon: Icons.hourglass_top_rounded,
    ),
    ReviewStatus.rejected => Note(
      change.reason ?? changeText(change.fields),
      title: 'Your last change was not approved',
      color: Tone.bad,
    ),
    ReviewStatus.approved => const SizedBox.shrink(),
  };
}
