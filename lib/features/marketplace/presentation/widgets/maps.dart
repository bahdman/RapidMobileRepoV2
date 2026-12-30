import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/services/location_service.dart';
import '../../state/marketplace.dart';
import 'ui.dart';

export 'package:google_maps_flutter/google_maps_flutter.dart'
    show LatLng, Marker, Circle;

/// Whether this build has a Google Maps key. Without one a map is blank on
/// Android and stops the app on iOS, so the screens then do without it.
abstract final class MapSupport {
  static const _channel = MethodChannel('ng.rapidapp.mobile/config');
  static bool _ready = false;

  static bool get isReady => _ready;

  /// Call once at startup.
  static Future<void> check() async {
    try {
      _ready = await _channel.invokeMethod<bool>('hasMapsKey') ?? false;
    } catch (_) {
      _ready = false;
    }
    if (!_ready) debugPrint('[Maps] No Google Maps key in this build.');
  }
}

const _darkStyle =
    '[{"elementType":"geometry","stylers":[{"color":"#1f2125"}]},'
    '{"elementType":"labels.text.fill","stylers":[{"color":"#9aa0a6"}]},'
    '{"elementType":"labels.text.stroke","stylers":[{"color":"#1f2125"}]},'
    '{"featureType":"road","elementType":"geometry",'
    '"stylers":[{"color":"#34373d"}]},'
    '{"featureType":"water","elementType":"geometry",'
    '"stylers":[{"color":"#12151a"}]},'
    '{"featureType":"poi","stylers":[{"visibility":"off"}]}]';

class MarketMap extends StatelessWidget {
  final LatLng center;
  final double zoom;
  final Set<Marker> markers;
  final Set<Circle> circles;
  final bool interactive;
  final void Function(GoogleMapController)? onCreated;
  final void Function(CameraPosition)? onMove;
  final VoidCallback? onIdle;

  const MarketMap({
    super.key,
    required this.center,
    this.zoom = 15,
    this.markers = const {},
    this.circles = const {},
    this.interactive = true,
    this.onCreated,
    this.onMove,
    this.onIdle,
  });

  @override
  Widget build(BuildContext context) => GoogleMap(
    initialCameraPosition: CameraPosition(target: center, zoom: zoom),
    markers: markers,
    circles: circles,
    style: context.isDark ? _darkStyle : null,
    zoomControlsEnabled: false,
    mapToolbarEnabled: false,
    myLocationButtonEnabled: false,
    compassEnabled: false,
    scrollGesturesEnabled: interactive,
    zoomGesturesEnabled: interactive,
    rotateGesturesEnabled: false,
    tiltGesturesEnabled: false,
    onMapCreated: onCreated,
    onCameraMove: onMove,
    onCameraIdle: onIdle,
  );
}

/// The area someone is in, never an exact point.
class AreaMap extends StatelessWidget {
  final double latitude;
  final double longitude;
  const AreaMap({super.key, required this.latitude, required this.longitude});

  @override
  Widget build(BuildContext context) {
    if (!MapSupport.isReady) return const SizedBox.shrink();
    final center = LatLng(latitude, longitude);
    return Padding(
      padding: EdgeInsets.only(bottom: 12.h),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16.r),
        child: SizedBox(
          height: 150.h,
          child: MarketMap(
            center: center,
            zoom: 13.5,
            interactive: false,
            circles: {
              Circle(
                circleId: const CircleId('area'),
                center: center,
                radius: 500,
                fillColor: AppColors.primary.withValues(alpha: 0.2),
                strokeColor: AppColors.primary,
                strokeWidth: 1,
              ),
            },
          ),
        ),
      ),
    );
  }
}

class PickedPlace {
  final double latitude;
  final double longitude;
  final AddressParts? address;
  const PickedPlace(this.latitude, this.longitude, this.address);
}

/// Finds a place from GPS and lets the user move the pin. Without a map key it
/// uses the GPS position as it is.
class PlacePicker extends StatefulWidget {
  final PickedPlace? value;
  final ValueChanged<PickedPlace> onChanged;
  final bool autoLocate;

  const PlacePicker({
    super.key,
    required this.value,
    required this.onChanged,
    this.autoLocate = false,
  });

  @override
  State<PlacePicker> createState() => _PlacePickerState();
}

class _PlacePickerState extends State<PlacePicker> {
  late final LocationService _location = context.read<Marketplace>().location;
  bool _locating = false;
  LocationUnavailable? _problem;

  @override
  void initState() {
    super.initState();
    if (widget.autoLocate && widget.value == null) _locate();
  }

  Future<void> _locate() async {
    setState(() {
      _locating = true;
      _problem = null;
    });
    try {
      final position = await _location.current();
      await _use(position.latitude, position.longitude);
    } on LocationUnavailable catch (e) {
      if (mounted) setState(() => _problem = e);
    } catch (_) {
      if (mounted) {
        setState(
          () => _problem = const LocationUnavailable(
            "We couldn't find your location. Try again.",
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _use(double latitude, double longitude) async {
    final address = await _location.describe(latitude, longitude);
    if (mounted) widget.onChanged(PickedPlace(latitude, longitude, address));
  }

  Future<void> _openMap() async {
    final value = widget.value;
    final picked = await Navigator.of(context, rootNavigator: true)
        .push<LatLng>(
          MaterialPageRoute(
            builder: (_) => _MapPinScreen(
              // Lagos, when there is no position at all
              start: value == null
                  ? const LatLng(6.5244, 3.3792)
                  : LatLng(value.latitude, value.longitude),
              startZoom: value == null ? 11 : 17,
            ),
          ),
        );
    if (picked == null || !mounted) return;
    setState(() {
      _locating = true;
      _problem = null;
    });
    await _use(picked.latitude, picked.longitude);
    if (mounted) setState(() => _locating = false);
  }

  @override
  Widget build(BuildContext context) {
    final value = widget.value;
    final address = value?.address;
    final line = [address?.street, address?.city].nonNulls.join(', ');
    return MarketCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconBadge(
                value == null
                    ? Icons.location_searching_rounded
                    : Icons.location_on_rounded,
                color: value == null ? Tone.quiet : Tone.good,
              ),
              SizedBox(width: 12.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Txt.strong(
                      _locating
                          ? 'Finding your location…'
                          : value == null
                          ? 'Location not set'
                          : 'Location set',
                    ),
                    if (line.isNotEmpty && !_locating) ...[
                      gap(3),
                      Muted(line, maxLines: 2, size: 13),
                    ],
                  ],
                ),
              ),
              if (_locating)
                SizedBox(
                  width: 20.w,
                  height: 20.w,
                  child: const CircularProgressIndicator(strokeWidth: 2.5),
                ),
            ],
          ),
          if (_problem != null) ...[
            gap(10),
            Txt(_problem!.message, size: 13.5, color: Tone.warn),
          ],
          gap(12),
          Row(
            children: [
              Expanded(
                child: RapidButton(
                  text: _problem?.needsSettings ?? false
                      ? 'Open settings'
                      : 'Use GPS',
                  height: 44,
                  fontSize: 14.sp,
                  isOutline: true,
                  onPressed: _locating
                      ? null
                      : _problem?.needsSettings ?? false
                      ? _location.openSettings
                      : _locate,
                ),
              ),
              if (MapSupport.isReady) ...[
                SizedBox(width: 10.w),
                Expanded(
                  child: RapidButton(
                    text: 'Move the pin',
                    height: 44,
                    fontSize: 14.sp,
                    isOutline: true,
                    onPressed: _locating ? null : _openMap,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _MapPinScreen extends StatefulWidget {
  final LatLng start;
  final double startZoom;
  const _MapPinScreen({required this.start, required this.startZoom});

  @override
  State<_MapPinScreen> createState() => _MapPinScreenState();
}

class _MapPinScreenState extends State<_MapPinScreen> {
  late LatLng _center = widget.start;

  @override
  Widget build(BuildContext context) => MarketScaffold(
    title: 'Place the pin',
    bottom: RapidButton(
      text: 'Use this place',
      onPressed: () => Navigator.pop(context, _center),
    ),
    body: Stack(
      alignment: Alignment.center,
      children: [
        MarketMap(
          center: widget.start,
          zoom: widget.startZoom,
          onMove: (camera) => _center = camera.target,
        ),
        // The tip of the pin marks the centre of the map
        IgnorePointer(
          child: Padding(
            padding: EdgeInsets.only(bottom: 46.w),
            child: Icon(
              Icons.location_on_rounded,
              size: 46.w,
              color: AppColors.primary,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Opens Google Maps with directions.
Future<void> openDirections(double latitude, double longitude) => _open(
  Uri.https('www.google.com', '/maps/dir/', {
    'api': '1',
    'destination': '$latitude,$longitude',
  }),
  "We couldn't open Google Maps.",
);

Future<void> openLink(String url) =>
    _open(Uri.parse(url), "We couldn't open the page.");

Future<void> writeEmail(String address) => _open(
  Uri(scheme: 'mailto', path: address),
  "We couldn't open your email app.",
);

Future<void> callPhone(String number) =>
    _open(Uri(scheme: 'tel', path: number), "We couldn't start the call.");

Future<void> _open(Uri uri, String failure) async {
  try {
    if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
  } catch (_) {}
  showGlobalSnackBar(failure, isError: true);
}
