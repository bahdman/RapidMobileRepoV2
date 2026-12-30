import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../models/service_request.dart';
import 'location_service.dart';
import 'realtime_service.dart';
import 'request_service.dart';

/// Sends the provider's position to the customer during one trip.
///
/// It is started while the app is in front. On Android a foreground service with
/// a permanent notification keeps it going behind other apps, and on iOS the
/// background location mode does, so "while using the app" permission is enough.
class TripSharingService extends ChangeNotifier {
  final TrackingService _tracking;
  final LocationService _location;
  late final StreamSubscription<RealtimeEvent> _events;

  TripSharingService(
    this._tracking,
    this._location,
    Stream<RealtimeEvent> events,
  ) {
    _events = events.listen((event) {
      if (event is RequestChanged &&
          event.requestId == _requestId &&
          event.status != null &&
          event.status != RequestStatus.onTheWay.index) {
        stop();
      }
    });
  }

  StreamSubscription<Position>? _positions;
  String? _requestId;
  Position? _lastSent;
  DateTime? _lastSentAt;
  DateTime? _refusedSince;
  bool _sending = false;
  bool _hasProblem = false;

  bool isSharing(String requestId) => _requestId == requestId;

  /// The backend has refused every position for over a minute, so the phone's
  /// clock or GPS is probably wrong.
  bool get hasProblem => _hasProblem;

  /// Throws [LocationUnavailable] when the phone does not allow it.
  Future<void> start(String requestId) async {
    if (_requestId == requestId) return;
    await _location.ensurePermission();
    await stop();
    _requestId = requestId;
    _positions = Geolocator.getPositionStream(locationSettings: _settings())
        .listen(
          _onPosition,
          onError: (Object e) {
            debugPrint('[Trip] Location stopped: ${e.runtimeType}');
            stop();
          },
        );
    notifyListeners();
  }

  Future<void> stop() async {
    final positions = _positions;
    final wasSharing = _requestId != null;
    _positions = null;
    _requestId = null;
    _lastSent = null;
    _lastSentAt = null;
    _refusedSince = null;
    _hasProblem = false;
    await positions?.cancel();
    if (wasSharing) notifyListeners();
  }

  /// Picks sharing up again after the app was closed. Never asks for permission.
  Future<void> resume(String requestId) async {
    if (_requestId != null || !await _location.hasPermission()) return;
    try {
      await start(requestId);
    } catch (_) {}
  }

  LocationSettings _settings() {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: LocationAccuracy.high,
        intervalDuration: const Duration(seconds: 6),
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'Sharing your location',
          notificationText: 'Your customer can see you until you arrive.',
          enableWakeLock: true,
          setOngoing: true,
        ),
      );
    }
    return AppleSettings(
      accuracy: LocationAccuracy.best,
      activityType: ActivityType.automotiveNavigation,
      pauseLocationUpdatesAutomatically: false,
      allowBackgroundLocationUpdates: true,
      showBackgroundLocationIndicator: true,
    );
  }

  Future<void> _onPosition(Position position) async {
    final requestId = _requestId;
    if (requestId == null || _sending || !_isDue(position)) return;
    _sending = true;
    _lastSent = position;
    _lastSentAt = DateTime.now();
    try {
      final used = await _tracking.send(
        requestId,
        latitude: position.latitude,
        longitude: position.longitude,
        accuracyMetres: position.accuracy,
        heading: position.heading >= 0 && position.heading <= 360
            ? position.heading
            : null,
        recordedAt: position.timestamp,
      );
      if (requestId == _requestId) _noteResult(used);
    } on DioException catch (e) {
      // 409: no longer on the way, or over 3 hours. 404: not their job.
      final status = e.response?.statusCode;
      if ((status == 409 || status == 404) && requestId == _requestId) {
        await stop();
      }
      // Anything else is dropped. The next position is newer anyway.
    } catch (_) {
    } finally {
      _sending = false;
    }
  }

  /// Every 6 seconds while moving, and every 30 when still.
  bool _isDue(Position position) {
    final last = _lastSent;
    final at = _lastSentAt;
    if (last == null || at == null) return true;
    final moved = Geolocator.distanceBetween(
      last.latitude,
      last.longitude,
      position.latitude,
      position.longitude,
    );
    final isMoving = position.speed > 1 || moved > 20;
    return DateTime.now().difference(at) >=
        Duration(milliseconds: isMoving ? 5500 : 29000);
  }

  void _noteResult(bool used) {
    final now = DateTime.now();
    if (used) {
      _refusedSince = null;
    } else {
      _refusedSince ??= now;
    }
    final since = _refusedSince;
    final problem =
        since != null && now.difference(since) > const Duration(minutes: 1);
    if (problem != _hasProblem) {
      _hasProblem = problem;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _events.cancel();
    _positions?.cancel();
    super.dispose();
  }
}
