import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:rapid_app/core/utils/shared_prefs_helper.dart';
import 'package:rapid_app/core/utils/snackbar_utils.dart';
import 'package:rapid_app/route_names.dart';

import 'data/models/service_request.dart';

/// Where a notification leads. Tabs replace what is open; other screens go on top.
class NotificationTarget {
  final Actor? audience;
  final String location;
  final bool isTab;
  const NotificationTarget(this.audience, this.location, {this.isTab = false});
}

const _customerJobCategories = {
  'service_request_accepted',
  'service_request_declined',
  'service_request_expired',
  'service_request_on_the_way',
  'quote_received',
  'stay_requested',
  'work_started',
  'repair_report_ready',
  'repair_report_reminder',
  'review_reply',
};
const _providerJobCategories = {
  'service_request_new',
  'service_request_missed',
  'quote_accepted',
  'quote_rejected',
  'stay_accepted',
  'stay_rejected',
  'service_request_completed',
  'dispute_opened',
  'review_received',
};
const _sharedJobCategories = {
  'service_request_cancelled',
  'service_request_ended',
  'service_request_time_proposed',
  'service_request_time_answered',
  'service_request_reminder',
  'service_request_stuck',
  'dispute_resolved',
};

/// Null for notifications that are not about the marketplace. Push data names
/// the [audience]; the inbox does not, so there it comes from the category.
NotificationTarget? notificationTarget(
  String? category,
  String? entityId, [
  String? audience,
]) {
  final said = switch (audience) {
    'customer' => Actor.customer,
    'provider' => Actor.provider,
    _ => null,
  };
  final id = entityId ?? '';
  const provider = Actor.provider;

  if (_customerJobCategories.contains(category) ||
      _providerJobCategories.contains(category) ||
      _sharedJobCategories.contains(category)) {
    if (id.isEmpty) return null;
    final role = _customerJobCategories.contains(category)
        ? Actor.customer
        : _providerJobCategories.contains(category)
        ? provider
        : null;
    return NotificationTarget(said ?? role, '/${AppRoutes.job}/$id');
  }
  switch (category) {
    case 'chat_message' when id.isNotEmpty:
      return NotificationTarget(said, '/${AppRoutes.job}/$id/chat');
    case 'follow_up' when id.isNotEmpty:
      return NotificationTarget(Actor.customer, '/${AppRoutes.followUp}/$id');
    case 'provider_submitted' ||
        'provider_approved' ||
        'provider_changes_requested' ||
        'provider_rejected' ||
        'provider_suspended' ||
        'provider_reinstated' ||
        'provider_availability_off':
      return const NotificationTarget(
        provider,
        '/${AppRoutes.providerHome}',
        isTab: true,
      );
    case 'provider_category_approved' || 'provider_category_rejected':
      return const NotificationTarget(
        provider,
        '/${AppRoutes.providerSection}/services',
      );
    case 'provider_change_approved' ||
        'provider_change_rejected' ||
        'provider_document_expiring':
      return const NotificationTarget(
        provider,
        '/${AppRoutes.providerProfile}',
        isTab: true,
      );
    case 'payout_account_changed' ||
        'payout_account_approved' ||
        'payout_account_rejected':
      return const NotificationTarget(
        provider,
        '/${AppRoutes.providerSection}/bank',
      );
    case 'payout_sent':
      return const NotificationTarget(
        provider,
        '/${AppRoutes.providerEarnings}',
        isTab: true,
      );
  }
  return null;
}

/// Opens [target], first switching to the side of the app it belongs to.
Future<void> openNotificationTarget(
  GoRouter router,
  SharedPrefsHelper prefs,
  NotificationTarget target,
) async {
  final audience = target.audience;
  if (audience != null) {
    final wantsProvider = audience == Actor.provider;
    if (prefs.isProviderMode() != wantsProvider) {
      await prefs.setProviderMode(wantsProvider);
      router.go('/${homeRouteFor(prefs)}');
    }
  }
  if (target.isTab) {
    router.go(target.location);
    return;
  }
  final open = router.routerDelegate.currentConfiguration;
  if (open.isNotEmpty && open.last.matchedLocation == target.location) return;
  await router.push(target.location);
}

/// The first screen of the side in use.
String homeRouteFor(SharedPrefsHelper prefs) =>
    prefs.isProviderMode() ? AppRoutes.providerHome : AppRoutes.home;

Future<void> switchMode(
  BuildContext context,
  SharedPrefsHelper prefs,
  Actor mode,
) async {
  await prefs.setProviderMode(mode == Actor.provider);
  if (!context.mounted) return;
  context.goNamed(homeRouteFor(prefs));
  showGlobalSnackBar(
    mode == Actor.provider
        ? 'You are on the provider side'
        : 'You are on the customer side',
  );
}

/// Opens a screen that only makes sense from the one before it, so it has no
/// route of its own.
Future<T?> openPage<T>(BuildContext context, Widget page) => Navigator.of(
  context,
  rootNavigator: true,
).push<T>(MaterialPageRoute(builder: (_) => page));
