import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:rapid_app/core/models/api_error.dart';

import '../../data/models/social.dart';
import '../../data/services/realtime_service.dart';
import '../../data/services/request_service.dart';

/// A message of this user that the backend does not have yet.
class OutgoingMessage {
  /// The same one for every attempt, so that it never arrives twice.
  final String clientId;
  final String? text;
  final String? fileId;
  final String? error;

  const OutgoingMessage(this.clientId, {this.text, this.fileId, this.error});

  OutgoingMessage withError(String? value) =>
      OutgoingMessage(clientId, text: text, fileId: fileId, error: value);
}

/// The messages of one job. Numbers have no gaps, so a missing one shows.
class ChatController extends ChangeNotifier {
  final String requestId;
  final ChatService _chat;
  final RealtimeService _realtime;

  /// Turns an error into something to show.
  final String Function(Object error) describeError;
  final VoidCallback onRead;

  late final StreamSubscription<RealtimeEvent> _events;
  late final Timer _poll;
  Timer? _typingEnds;
  DateTime? _typingSentAt;

  final Map<int, ChatMessage> _byNumber = {};
  List<OutgoingMessage> _outgoing = [];
  bool _loaded = false;
  bool _isOpen = false;
  bool _hasOlder = false;
  bool _loadingOlder = false;
  bool _catchingUp = false;
  bool _catchUpAgain = false;
  bool _otherIsTyping = false;
  bool _disposed = false;
  int _readUpTo = 0;
  int _otherReadUpTo = 0;
  Object? _error;

  ChatController({
    required this.requestId,
    required ChatService chat,
    required RealtimeService realtime,
    required this.describeError,
    required this.onRead,
  }) : _chat = chat,
       _realtime = realtime {
    _events = _realtime.events.listen(_onEvent);
    unawaited(_realtime.joinChat(requestId));
    _poll = Timer.periodic(const Duration(seconds: 15), (_) {
      if (!_realtime.connected.value && _isOpen) catchUp();
    });
    load();
  }

  /// Oldest first.
  List<ChatMessage> get messages =>
      (_byNumber.keys.toList()..sort()).map((n) => _byNumber[n]!).toList();
  List<OutgoingMessage> get outgoing => _outgoing;
  bool get isLoaded => _loaded;
  bool get isOpen => _isOpen;
  bool get hasOlder => _hasOlder;
  bool get otherIsTyping => _otherIsTyping;
  int get otherReadUpTo => _otherReadUpTo;
  Object? get error => _error;
  int get _last => _byNumber.keys.fold(0, max);

  Future<void> load() async {
    _error = null;
    try {
      final page = await _chat.messages(requestId);
      _hasOlder = page.messages.length >= ChatService.pageSize;
      _readUpTo = max(_readUpTo, page.readUpTo);
      _addPage(page);
      _loaded = true;
      // Something may have come in while this was loading
      if (_catchUpAgain) unawaited(catchUp());
    } catch (e) {
      _error = e;
    }
    _changed();
    _markRead();
  }

  Future<void> loadOlder() async {
    if (!_hasOlder || _loadingOlder || _byNumber.isEmpty) return;
    _loadingOlder = true;
    try {
      final page = await _chat.messages(
        requestId,
        before: _byNumber.keys.reduce(min),
      );
      _hasOlder = page.messages.length >= ChatService.pageSize;
      _addPage(page);
      _changed();
    } catch (_) {
      // Scrolling up again tries again
    } finally {
      _loadingOlder = false;
    }
  }

  /// Gets everything after the last message this phone has.
  Future<void> catchUp() async {
    _catchUpAgain = true;
    if (_catchingUp || !_loaded) return;
    _catchingUp = true;
    try {
      while (_catchUpAgain && !_disposed) {
        _catchUpAgain = false;
        final page = await _chat.messages(requestId, after: _last);
        _addPage(page);
        if (page.messages.length >= ChatService.pageSize) _catchUpAgain = true;
        _changed();
      }
      _markRead();
    } catch (_) {
      // The next event, reconnect or poll does it
    } finally {
      _catchingUp = false;
    }
  }

  Future<void> sendText(String text) =>
      _send(OutgoingMessage(_newId(), text: text));

  Future<void> sendPhoto(String fileId) =>
      _send(OutgoingMessage(_newId(), fileId: fileId));

  Future<void> retry(OutgoingMessage message) => _send(message);

  void drop(OutgoingMessage message) {
    _outgoing = _outgoing.where((m) => m.clientId != message.clientId).toList();
    _changed();
  }

  Future<void> _send(OutgoingMessage message) async {
    final clean = message.withError(null);
    final isKnown = _outgoing.any((m) => m.clientId == clean.clientId);
    _outgoing = isKnown
        ? [for (final m in _outgoing) m.clientId == clean.clientId ? clean : m]
        : [..._outgoing, clean];
    _changed();
    try {
      final sent = await _chat.send(
        requestId,
        clientMessageId: clean.clientId,
        text: clean.text,
        fileId: clean.fileId,
      );
      _receive(sent);
    } catch (e) {
      if (ApiError.from(e).code == ApiErrorCode.chatClosed) {
        _isOpen = false;
        unawaited(catchUp());
      }
      _outgoing = [
        for (final m in _outgoing)
          m.clientId == clean.clientId ? m.withError(describeError(e)) : m,
      ];
      _changed();
    }
  }

  /// Call for every change of the text. Tells the other at most every 2 seconds.
  void typing() {
    final now = DateTime.now();
    final last = _typingSentAt;
    if (last != null && now.difference(last) < const Duration(seconds: 2)) {
      return;
    }
    _typingSentAt = now;
    unawaited(_realtime.typing());
  }

  void _onEvent(RealtimeEvent event) {
    switch (event) {
      case Reconnected():
        _loaded ? catchUp() : load();
      case MessageReceived(:final message) when message.requestId == requestId:
        _receive(message);
      case MessagesRead(requestId: final id, :final number)
          when id == requestId:
        _otherReadUpTo = max(_otherReadUpTo, number);
        _changed();
      case RequestChanged(requestId: final id) when id == requestId:
        // The chat may have closed
        catchUp();
      case OtherIsTyping(requestId: final id) when id == requestId:
        _otherIsTyping = true;
        _typingEnds?.cancel();
        _typingEnds = Timer(const Duration(seconds: 3), () {
          _otherIsTyping = false;
          _changed();
        });
        _changed();
      default:
        break;
    }
  }

  void _receive(ChatMessage message) {
    if (!_loaded || message.number > _last + 1) {
      _settle(message);
      _changed();
      catchUp();
      return;
    }
    _byNumber[message.number] = message;
    _settle(message);
    if (message.type != ChatMessageType.system) _otherIsTyping = false;
    _changed();
    _markRead();
  }

  void _addPage(ChatPage page) {
    _isOpen = page.isOpen;
    _otherReadUpTo = max(_otherReadUpTo, page.otherReadUpTo);
    for (final message in page.messages) {
      _byNumber[message.number] = message;
      _settle(message);
    }
  }

  /// [message] has arrived, so it is no longer on its way.
  void _settle(ChatMessage message) {
    final id = message.clientMessageId;
    if (id == null) return;
    _outgoing = _outgoing.where((m) => m.clientId != id).toList();
  }

  Future<void> _markRead() async {
    final last = _last;
    if (_disposed || !_loaded) return;
    onRead();
    if (last <= _readUpTo) return;
    final before = _readUpTo;
    _readUpTo = last;
    try {
      await _chat.markRead(requestId, last);
    } catch (_) {
      if (_readUpTo == last) _readUpTo = before;
    }
  }

  static String _newId() {
    final random = Random.secure();
    return List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _events.cancel();
    _poll.cancel();
    _typingEnds?.cancel();
    unawaited(_realtime.leaveChat(requestId));
    super.dispose();
  }
}
