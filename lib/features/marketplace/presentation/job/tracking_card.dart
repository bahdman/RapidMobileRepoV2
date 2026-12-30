import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart'
    show BitmapDescriptor, CameraUpdate, GoogleMapController, MarkerId;
import 'package:rapid_app/core/models/api_error.dart';

import '../../data/models/social.dart';
import '../../data/services/realtime_service.dart';
import '../../state/marketplace.dart';
import '../widgets/maps.dart';
import '../widgets/ui.dart';

/// Shows the customer where the provider is while they travel.
class TrackingCard extends StatefulWidget {
  final String requestId;
  final String providerName;

  /// The backend stopped tracking, so the job has probably moved on.
  final VoidCallback onEnded;

  const TrackingCard({
    super.key,
    required this.requestId,
    required this.providerName,
    required this.onEnded,
  });

  @override
  State<TrackingCard> createState() => _TrackingCardState();
}

class _TrackingCardState extends State<TrackingCard>
    with SingleTickerProviderStateMixin {
  late final Marketplace _market = context.read<Marketplace>();
  late final StreamSubscription<RealtimeEvent> _events;
  late final AnimationController _move;
  late final Timer _tick;

  ProviderPosition? _position;

  /// Runs from the moment [_position] came in. Unlike the clock, the user cannot
  /// change it.
  final _sincePosition = Stopwatch();

  LatLng? _from;
  GoogleMapController? _map;
  bool _ended = false;
  int _seconds = 0;

  @override
  void initState() {
    super.initState();
    // Not created on first use: that could be in dispose, which is too late.
    _move = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
    _events = _market.realtime.events.listen((event) {
      if (event is ProviderMoved &&
          event.position.requestId == widget.requestId) {
        _show(event.position);
      } else if (event is Reconnected) {
        _load();
      }
    });
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      _seconds++;
      if (_seconds % 15 == 0 && !_market.realtime.connected.value) _load();
      // The texts change by the minute, and "last seen" after 60 seconds
      if (mounted && _seconds % 5 == 0) setState(() {});
    });
    _load();
  }

  @override
  void dispose() {
    _events.cancel();
    _tick.cancel();
    _move.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_ended) return;
    try {
      final position = await _market.tracking.position(widget.requestId);
      if (position != null) _show(position);
    } catch (e) {
      if (!mounted) return;
      if (ApiError.from(e).code == ApiErrorCode.trackingNotActive) {
        setState(() => _ended = true);
        widget.onEnded();
      }
    }
  }

  void _show(ProviderPosition position) {
    if (!mounted) return;
    setState(() {
      _from = _shownPoint;
      _position = position;
      _sincePosition
        ..reset()
        ..start();
    });
    _move.forward(from: 0);
    _map?.animateCamera(
      CameraUpdate.newLatLng(LatLng(position.latitude, position.longitude)),
    );
  }

  /// Where the marker is now, on its way between two positions.
  LatLng? get _shownPoint {
    final to = _position;
    if (to == null) return null;
    final from = _from;
    if (from == null) return LatLng(to.latitude, to.longitude);
    final t = Curves.easeInOut.transform(_move.value);
    return LatLng(
      from.latitude + (to.latitude - from.latitude) * t,
      from.longitude + (to.longitude - from.longitude) * t,
    );
  }

  int get _ageSeconds =>
      (_position?.ageSeconds ?? 0) + _sincePosition.elapsed.inSeconds;

  @override
  Widget build(BuildContext context) {
    final position = _position;
    if (_ended || position == null) {
      return Note(
        _ended
            ? 'The map is no longer available, but the job goes on.'
            : 'You will see them on the way here once they share their '
                  'location.',
        title: '${widget.providerName} is on the way',
        icon: Icons.navigation_rounded,
      );
    }
    final isOld = _ageSeconds > 60;
    return MarketCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (MapSupport.isReady)
            ClipRRect(
              borderRadius: BorderRadius.vertical(top: Radius.circular(18.r)),
              child: SizedBox(
                height: 230.h,
                child: AnimatedBuilder(
                  animation: _move,
                  builder: (context, _) {
                    final point = _shownPoint!;
                    return MarketMap(
                      center: point,
                      onCreated: (controller) => _map = controller,
                      markers: {
                        Marker(
                          markerId: const MarkerId('provider'),
                          position: point,
                          alpha: isOld ? 0.45 : 1,
                          icon: BitmapDescriptor.defaultMarkerWithHue(
                            BitmapDescriptor.hueAzure,
                          ),
                        ),
                      },
                    );
                  },
                ),
              ),
            ),
          Padding(
            padding: EdgeInsets.all(16.w),
            child: Row(
              children: [
                IconBadge(
                  isOld
                      ? Icons.location_disabled_rounded
                      : Icons.navigation_rounded,
                  color: isOld ? Tone.warn : Tone.info,
                ),
                SizedBox(width: 12.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Txt(
                        arrivalText(
                          position,
                          _sincePosition.elapsed,
                        ),
                        size: 17,
                        weight: FontWeight.w700,
                      ),
                      Muted(
                        isOld
                            ? 'Last seen '
                                  '${plural(_ageSeconds ~/ 60, 'minute')} ago'
                            : '${widget.providerName} is on the way',
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "Arrives in about 20 minutes", counted from [since] the position came in.
String arrivalText(ProviderPosition position, Duration since) {
  final total = position.untilArrival;
  if (total == null) return 'On the way';
  final left = total - since;
  if (left.inSeconds <= 0) return 'Arriving soon';
  final minutes = (left.inSeconds / 60).ceil();
  final amount = plural(minutes, 'minute');
  return position.isArrivalRough
      ? 'Roughly $amount away'
      : 'Arrives in about $amount';
}
