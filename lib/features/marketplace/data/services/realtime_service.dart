import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:rapid_app/core/config/api_config.dart';
import 'package:rapid_app/core/utils/shared_prefs_helper.dart';
import 'package:signalr_netcore/signalr_client.dart';

import '../models/json.dart';
import '../models/social.dart';
import 'request_service.dart';

/// Something the backend announced. The endpoints hold the truth.
sealed class RealtimeEvent {
  const RealtimeEvent();
}

/// The connection is back. Events sent in between were lost, so load again.
class Reconnected extends RealtimeEvent {
  const Reconnected();
}

/// The job changed, or got a new quote.
class RequestChanged extends RealtimeEvent {
  final String requestId;

  /// Null for a quote.
  final int? status;
  const RequestChanged(this.requestId, this.status);
}

class MessageReceived extends RealtimeEvent {
  final ChatMessage message;
  const MessageReceived(this.message);
}

class MessagesRead extends RealtimeEvent {
  final String requestId;
  final int number;
  const MessagesRead(this.requestId, this.number);
}

class OtherIsTyping extends RealtimeEvent {
  final String requestId;
  const OtherIsTyping(this.requestId);
}

class ProviderMoved extends RealtimeEvent {
  final ProviderPosition position;
  const ProviderMoved(this.position);
}

/// Keeps one SignalR connection open while the app is in front.
class RealtimeService {
  final SharedPrefsHelper _prefs;
  final ChatService _chat;

  RealtimeService(this._prefs, this._chat);

  final _events = StreamController<RealtimeEvent>.broadcast();
  final _connected = ValueNotifier(false);

  HubConnection? _hub;
  Timer? _retry;
  bool _wanted = false;
  bool _connecting = false;
  int _failures = 0;
  String? _joined;

  Stream<RealtimeEvent> get events => _events.stream;
  ValueListenable<bool> get connected => _connected;

  /// Connects, and keeps trying until [stop].
  void start() {
    if (_wanted) return;
    _wanted = true;
    _failures = 0;
    unawaited(_connect());
  }

  Future<void> stop() async {
    _wanted = false;
    _retry?.cancel();
    final hub = _hub;
    _hub = null;
    _connected.value = false;
    // Without this, messages for an open chat would come without a push
    if (hub?.state == HubConnectionState.Connected) {
      try {
        if (_joined != null) await hub!.invoke('LeaveRequest');
      } catch (_) {}
    }
    try {
      await hub?.stop();
    } catch (_) {}
  }

  Future<void> _connect() async {
    if (!_wanted || _connecting || _hub != null) return;
    _connecting = true;
    HubConnection? hub;
    try {
      if ((_prefs.getToken() ?? '').isEmpty) {
        _wanted = false;
        return;
      }
      // The hub cannot renew a token, but any normal call does
      if (_prefs.isAccessTokenExpired()) await _chat.unread();
      hub = HubConnectionBuilder()
          .withUrl(
            '${ApiConfig.baseUrl}/hubs/marketplace',
            options: HttpConnectionOptions(
              accessTokenFactory: () async => _prefs.getToken() ?? '',
              // The default of 2 seconds is too short for a mobile network
              requestTimeout: 20000,
            ),
          )
          .build();
      _listen(hub);
      await hub.start();
      if (!_wanted) {
        await hub.stop();
        return;
      }
      _hub = hub;
      _failures = 0;
      final joined = _joined;
      if (joined != null) {
        await hub.invoke('JoinRequest', args: [joined]);
      }
      _connected.value = true;
      _events.add(const Reconnected());
    } catch (e) {
      debugPrint('[Realtime] Could not connect: ${e.runtimeType}');
      if (_hub == null) _scheduleRetry();
    } finally {
      _connecting = false;
    }
  }

  void _listen(HubConnection hub) {
    void on(String name, void Function(Json data) handle) {
      hub.on(name, (args) {
        final data = args?.firstOrNull;
        if (data is! Map) return;
        try {
          handle(Json.from(data));
        } catch (e) {
          debugPrint('[Realtime] Ignored $name: ${e.runtimeType}');
        }
      });
    }

    on(
      'RequestUpdated',
      (d) =>
          _events.add(RequestChanged(d.text('requestId'), d.integer('status'))),
    );
    on(
      'QuoteUpdated',
      (d) => _events.add(RequestChanged(d.text('requestId'), null)),
    );
    on(
      'MessageReceived',
      (d) => _events.add(MessageReceived(ChatMessage.fromJson(d))),
    );
    on(
      'MessagesRead',
      (d) => _events.add(MessagesRead(d.text('requestId'), d.count('number'))),
    );
    on('Typing', (d) => _events.add(OtherIsTyping(d.text('requestId'))));
    on(
      'ProviderLocation',
      (d) => _events.add(ProviderMoved(ProviderPosition.fromJson(d))),
    );
    hub.onclose(({error}) {
      if (!identical(_hub, hub)) return;
      _hub = null;
      _connected.value = false;
      _scheduleRetry();
    });
  }

  void _scheduleRetry() {
    if (!_wanted) return;
    const waits = [1, 3, 6, 15, 30];
    final wait = waits[_failures.clamp(0, waits.length - 1)];
    _failures++;
    _retry?.cancel();
    _retry = Timer(Duration(seconds: wait), _connect);
  }

  /// While joined, this person gets no push for the chat.
  Future<void> joinChat(String requestId) async {
    _joined = requestId;
    await _invoke('JoinRequest', [requestId]);
  }

  Future<void> leaveChat(String requestId) async {
    if (_joined != requestId) return;
    _joined = null;
    await _invoke('LeaveRequest');
  }

  Future<void> typing() => _invoke('Typing');

  Future<void> _invoke(String method, [List<Object>? args]) async {
    final hub = _hub;
    if (hub == null || hub.state != HubConnectionState.Connected) return;
    try {
      await hub.invoke(method, args: args);
    } catch (e) {
      debugPrint('[Realtime] $method failed: ${e.runtimeType}');
    }
  }
}
