import 'package:flutter/foundation.dart';
import 'package:geocoding/geocoding.dart' hide Location;
import 'package:geolocator/geolocator.dart';

/// Why there is no position. [message] is for the user.
class LocationUnavailable implements Exception {
  final String message;

  /// Only the phone's settings can fix it.
  final bool needsSettings;
  const LocationUnavailable(this.message, {this.needsSettings = false});
}

class AddressParts {
  final String? street;
  final String? city;
  final String? state;
  final String? countryCode;
  const AddressParts({this.street, this.city, this.state, this.countryCode});
}

class LocationService {
  const LocationService();

  /// Asks for permission when needed. Throws [LocationUnavailable].
  Future<void> ensurePermission() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const LocationUnavailable("Turn on your phone's location first.");
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.deniedForever) {
      throw const LocationUnavailable(
        "Location is off for RAPID. Allow it in your phone's settings.",
        needsSettings: true,
      );
    }
    if (permission == LocationPermission.denied) {
      throw const LocationUnavailable('RAPID needs your location for this.');
    }
  }

  Future<bool> hasPermission() async {
    try {
      final permission = await Geolocator.checkPermission();
      return permission == LocationPermission.always ||
          permission == LocationPermission.whileInUse;
    } catch (_) {
      return false;
    }
  }

  Future<Position> current() async {
    await ensurePermission();
    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
    } catch (_) {
      final last = await Geolocator.getLastKnownPosition();
      final isRecent =
          last != null &&
          DateTime.now().difference(last.timestamp) <
              const Duration(minutes: 10);
      if (isRecent) return last;
      throw const LocationUnavailable(
        "We couldn't find your location. Try again outside or near a window.",
      );
    }
  }

  Future<void> openSettings() => Geolocator.openAppSettings();

  /// Uses the phone's own geocoder. Null when it knows nothing.
  Future<AddressParts?> describe(double latitude, double longitude) async {
    try {
      final places = await Geocoding()
          .placemarkFromCoordinates(latitude, longitude)
          .timeout(const Duration(seconds: 8));
      final place = places.firstOrNull;
      if (place == null) return null;
      String? clean(String? value) =>
          value == null || value.trim().isEmpty ? null : value.trim();
      return AddressParts(
        street: clean(place.street),
        city:
            clean(place.locality) ??
            clean(place.subLocality) ??
            clean(place.subAdministrativeArea),
        state: clean(place.administrativeArea),
        countryCode: clean(place.isoCountryCode),
      );
    } catch (e) {
      debugPrint('[Location] No address found: ${e.runtimeType}');
      return null;
    }
  }
}
