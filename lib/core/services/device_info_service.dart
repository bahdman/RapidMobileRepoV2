import 'dart:io';
import 'dart:math';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:rapid_app/core/utils/shared_prefs_helper.dart';

/// The backend's platform numbers, for sign-in and push registration alike.
int get devicePlatform => Platform.isIOS ? 1 : 0;

/// Collects the `device` object sent with every request that returns tokens.
class DeviceInfoService {
  final SharedPrefsHelper _prefs;
  Future<Map<String, dynamic>>? _device;

  DeviceInfoService(this._prefs);

  /// Returns `{'device': {...}}`, or an empty map when the details cannot be
  /// read. They are optional, so this must never stop someone signing in.
  Future<Map<String, dynamic>> payload() async {
    try {
      return {'device': await (_device ??= _collect())};
    } catch (e) {
      _device = null;
      debugPrint('[DeviceInfoService] Could not read device details: $e');
      return const {};
    }
  }

  Future<Map<String, dynamic>> _collect() async {
    final plugin = DeviceInfoPlugin();
    final app = await PackageInfo.fromPlatform();

    final String name;
    final String osVersion;
    String? vendorId;
    if (Platform.isIOS) {
      final info = await plugin.iosInfo;
      name = info.modelName;
      osVersion = info.systemVersion;
      vendorId = info.identifierForVendor;
    } else {
      final info = await plugin.androidInfo;
      name = androidDeviceName(info.manufacturer, info.model);
      osVersion = info.version.release;
    }

    return {
      'deviceId': await _deviceId(vendorId),
      'deviceName': shorten(name, 200),
      'platform': devicePlatform,
      'osVersion': shorten(osVersion, 50),
      'appVersion': shorten(app.version, 50),
    };
  }

  /// One ID per install. On iOS the vendor ID is used for a new install, and a
  /// saved ID is dropped if it came from another phone's backup.
  Future<String> _deviceId(String? vendorId) async {
    final saved = _prefs.getDeviceId();
    if (saved != null && (vendorId == null || saved == vendorId)) return saved;
    final id = vendorId ?? randomUuid();
    await _prefs.saveDeviceId(id);
    return id;
  }
}

/// "samsung" and "SM-A546E" become "Samsung SM-A546E". Some models already
/// start with the manufacturer's name.
@visibleForTesting
String androidDeviceName(String manufacturer, String model) {
  if (manufacturer.isEmpty ||
      model.toLowerCase().startsWith(manufacturer.toLowerCase())) {
    return model;
  }
  return '${manufacturer[0].toUpperCase()}${manufacturer.substring(1)} $model';
}

/// The backend refuses the whole sign-in when a device value is too long.
@visibleForTesting
String shorten(String value, int maxLength) =>
    value.length <= maxLength ? value : value.substring(0, maxLength);

/// A random version 4 UUID.
@visibleForTesting
String randomUuid() {
  final random = Random.secure();
  final bytes = List.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}
