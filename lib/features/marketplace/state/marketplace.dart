import 'dart:async';

import 'package:rapid_app/core/services/api_service.dart';
import 'package:rapid_app/core/utils/shared_prefs_helper.dart';

import '../data/models/service_request.dart';
import '../data/services/api_client.dart';
import '../data/services/customer_services.dart';
import '../data/services/file_service.dart';
import '../data/services/location_service.dart';
import '../data/services/provider_service.dart';
import '../data/services/realtime_service.dart';
import '../data/services/request_service.dart';
import '../data/services/social_service.dart';
import '../data/services/trip_sharing_service.dart';
import 'provider_cubit.dart';
import 'unread_cubit.dart';

/// Everything the marketplace screens use, built once in `main`.
class Marketplace {
  final SharedPrefsHelper prefs;
  final VehicleService vehicles;
  final CatalogueService catalogue;
  final IssueService issues;
  final RequestService requests;
  final ProviderAccountService providers;
  final SocialService social;
  final PreferenceService preferences;
  final ChatService chat;
  final TrackingService tracking;
  final FileService files;
  final LocationService location;
  final RealtimeService realtime;
  final TripSharingService trips;
  final ProviderCubit provider;
  final UnreadCubit unread;

  Marketplace._({
    required this.prefs,
    required ApiClient client,
    required this.files,
    required this.chat,
    required this.tracking,
    required this.providers,
    required this.location,
    required this.realtime,
  }) : vehicles = VehicleService(client),
       catalogue = CatalogueService(client),
       issues = IssueService(client),
       requests = RequestService(client),
       social = SocialService(client),
       preferences = PreferenceService(client),
       trips = TripSharingService(tracking, location, realtime.events),
       provider = ProviderCubit(providers, location),
       unread = UnreadCubit(chat, realtime.events);

  factory Marketplace(ApiService api, SharedPrefsHelper prefs) {
    final client = ApiClient(api);
    final chat = ChatService(client);
    return Marketplace._(
      prefs: prefs,
      client: client,
      files: FileService(api),
      chat: chat,
      tracking: TrackingService(client),
      providers: ProviderAccountService(client),
      location: const LocationService(),
      realtime: RealtimeService(prefs, chat),
    );
  }

  bool get isSignedIn => (prefs.getToken() ?? '').isNotEmpty;

  /// Call when a signed-in screen opens and when the app comes to the front.
  void enterForeground() {
    if (!isSignedIn) return;
    realtime.start();
    unawaited(unread.refresh());
    unawaited(_loadProvider());
  }

  /// Push takes over from here. A trip goes on being shared.
  void enterBackground() {
    provider.pausePositionUpdates();
    unawaited(realtime.stop());
  }

  Future<void> _loadProvider() async {
    await provider.load();
    if (provider.state.profile?.isApproved ?? false) await _resumeTrip();
  }

  Future<void> _resumeTrip() async {
    try {
      final jobs = await requests.list(Actor.provider);
      final trip = jobs
          .where((j) => j.status == RequestStatus.onTheWay && j.serviceMode == 0)
          .firstOrNull;
      if (trip != null) await trips.resume(trip.id);
    } catch (_) {
      // Opening the job starts it as well
    }
  }

  /// Leaves nothing of this user behind for the next one.
  Future<void> signOut() async {
    provider.reset();
    unread.reset();
    files.clear();
    await trips.stop();
    await realtime.stop();
  }
}
