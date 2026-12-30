import Flutter
import GoogleMaps
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  /// Set MAPS_API_KEY in ios/Flutter/Maps.xcconfig. Nil without it, and then the
  /// app leaves the maps out.
  private var mapsKey: String? {
    let key = Bundle.main.object(forInfoDictionaryKey: "GMSApiKey") as? String
    return key?.isEmpty == false ? key : nil
  }

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    if let mapsKey {
      GMSServices.provideAPIKey(mapsKey)
    }
    // Required for FCM to display notifications when the app is in the foreground on iOS
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let hasMapsKey = mapsKey != nil
    FlutterMethodChannel(
      name: "ng.rapidapp.mobile/config",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    ).setMethodCallHandler { call, result in
      if call.method == "hasMapsKey" {
        result(hasMapsKey)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
  }
}
