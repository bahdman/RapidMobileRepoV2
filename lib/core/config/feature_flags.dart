/// Screens that are finished but wait for backend endpoints that are not live.
abstract final class FeatureFlags {
  /// The backend's authentication update, which goes live in one step. Turns on
  /// "Devices & sessions" in Settings and changing the profile email with a
  /// code. While this is off, the email is edited directly in the profile form.
  ///
  /// Try it with `--dart-define=NEW_AUTH_API=true`, and add
  /// `defaultValue: true` once the backend is deployed.
  static const newAuthApi = bool.fromEnvironment('NEW_AUTH_API');
}
