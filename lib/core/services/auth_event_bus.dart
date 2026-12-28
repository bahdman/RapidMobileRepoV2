import 'dart:async';

/// A singleton event bus used to broadcast authentication-level events
/// (e.g. session expiry) from services/interceptors to the UI layer
/// without coupling them through BuildContext or router.
class AuthEventBus {
  AuthEventBus._();
  static final AuthEventBus instance = AuthEventBus._();

  final _controller = StreamController<AuthEvent>.broadcast();

  Stream<AuthEvent> get stream => _controller.stream;

  void publish(AuthEvent event) => _controller.add(event);

  void dispose() => _controller.close();
}

enum AuthEvent {
  /// The session cannot be renewed, so the user has to log in again.
  sessionExpired,

  /// The session was ended from another device.
  sessionEnded,

  /// The user has to accept the terms again through Google sign-in.
  termsRequired,

  accountDeactivated,
}
