import 'dart:io';
import 'dart:math';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:rapid_app/core/utils/shared_prefs_helper.dart';

/// The backend's platform numbers, for sign-in and push registration alike.
int get devicePlatform => Platform.isIOS ? 1 : 0;

/// What the phone says about itself. [vendorId] is only set on iOS.
typedef PhoneDetails = ({String name, String osVersion, String? vendorId});

/// Collects the `device` object sent with every request that returns tokens.
class DeviceInfoService {
  final SharedPrefsHelper _prefs;
  final Future<PhoneDetails> Function() _readPhone;
  final Future<String> Function() _readAppVersion;
  Future<Map<String, dynamic>>? _device;

  DeviceInfoService(
    this._prefs, {
    @visibleForTesting Future<PhoneDetails> Function()? readPhone,
    @visibleForTesting Future<String> Function()? readAppVersion,
  }) : _readPhone = readPhone ?? _phoneDetails,
       _readAppVersion = readAppVersion ?? _appVersion;

  /// Returns `{'device': {...}}`. The backend refuses a sign-in without
  /// `deviceId`, so that is always there. Details that cannot be read are left
  /// out and tried again next time.
  Future<Map<String, dynamic>> payload() async => {
    'device': await (_device ??= _collect()),
  };

  Future<Map<String, dynamic>> _collect() async {
    final phone = await _tryRead(_readPhone);
    final appVersion = await _tryRead(_readAppVersion);
    if (phone == null || appVersion == null) _device = null;

    return {
      'deviceId': await _deviceId(phone?.vendorId),
      'platform': devicePlatform,
      if (phone != null) ...{
        'deviceName': shorten(phone.name, 200),
        'osVersion': shorten(phone.osVersion, 50),
      },
      if (appVersion != null) 'appVersion': shorten(appVersion, 50),
    };
  }

  Future<T?> _tryRead<T extends Object>(Future<T> Function() read) async {
    try {
      return await read();
    } catch (e) {
      debugPrint('[DeviceInfoService] Could not read device details: $e');
      return null;
    }
  }

  /// One ID per install, kept after logout. A new ID sends the user a "new
  /// device" email, so it is replaced only when it came from another iPhone's
  /// backup. That shows as a different vendor ID. Android backups leave it out.
  Future<String> _deviceId(String? vendorId) async {
    final savedVendorId = _prefs.getDeviceVendorId();
    final isFromAnotherPhone =
        vendorId != null && savedVendorId != null && vendorId != savedVendorId;

    var id = _prefs.getDeviceId();
    if (id == null || id.isEmpty || isFromAnotherPhone) {
      id = randomUuid();
      await _prefs.saveDeviceId(id);
    }
    if (vendorId != null && vendorId != savedVendorId) {
      await _prefs.saveDeviceVendorId(vendorId);
    }
    return id;
  }

  static Future<String> _appVersion() async =>
      (await PackageInfo.fromPlatform()).version;

  static Future<PhoneDetails> _phoneDetails() async {
    final plugin = DeviceInfoPlugin();
    if (Platform.isIOS) {
      final info = await plugin.iosInfo;
      return (
        name: info.modelName,
        osVersion: info.systemVersion,
        vendorId: info.identifierForVendor,
      );
    }
    final info = await plugin.androidInfo;
    return (
      name: androidDeviceName(info.manufacturer, info.model),
      osVersion: info.version.release,
      vendorId: null,
    );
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
