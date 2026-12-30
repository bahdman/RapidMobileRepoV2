import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/models/service_request.dart';
import '../data/models/social.dart';
import '../data/services/realtime_service.dart';
import '../data/services/request_service.dart';

/// Chats with unread messages, for both modes.
class UnreadCubit extends Cubit<List<UnreadChat>> {
  final ChatService _chat;
  late final StreamSubscription<RealtimeEvent> _events;
  Timer? _reload;
  int _user = 0;

  UnreadCubit(this._chat, Stream<RealtimeEvent> events) : super(const []) {
    _events = events.listen((event) {
      if (event is! MessageReceived && event is! Reconnected) return;
      // Several messages often come together
      _reload?.cancel();
      _reload = Timer(const Duration(milliseconds: 800), refresh);
    });
  }

  Future<void> refresh() async {
    final user = _user;
    try {
      final counts = await _chat.unread();
      if (!isClosed && user == _user) emit(counts);
    } catch (_) {}
  }

  int countFor(String requestId) => state
      .where((c) => c.requestId == requestId)
      .fold(0, (sum, c) => sum + c.count);

  int total(Actor as) =>
      state.where((c) => c.as == as).fold(0, (sum, c) => sum + c.count);

  void markRead(String requestId) {
    if (countFor(requestId) == 0) return;
    emit(state.where((c) => c.requestId != requestId).toList());
  }

  void reset() {
    _user++;
    _reload?.cancel();
    emit(const []);
  }

  @override
  Future<void> close() {
    _reload?.cancel();
    _events.cancel();
    return super.close();
  }
}
