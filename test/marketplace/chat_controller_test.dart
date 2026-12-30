import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rapid_app/features/marketplace/data/models/social.dart';
import 'package:rapid_app/features/marketplace/data/services/realtime_service.dart';
import 'package:rapid_app/features/marketplace/data/services/request_service.dart';
import 'package:rapid_app/features/marketplace/presentation/chat/chat_controller.dart';

import 'marketplace_test_helpers.dart';

class _Realtime implements RealtimeService {
  final events$ = StreamController<RealtimeEvent>.broadcast();
  final List<String> calls = [];

  @override
  Stream<RealtimeEvent> get events => events$.stream;
  @override
  final ValueListenable<bool> connected = ValueNotifier(true);
  @override
  Future<void> joinChat(String requestId) async => calls.add('join');
  @override
  Future<void> leaveChat(String requestId) async => calls.add('leave');
  @override
  Future<void> typing() async => calls.add('typing');
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Json message(int number, {int sender = 1, String? clientId}) => {
  'requestId': 'job-1',
  'number': number,
  'sender': sender,
  'type': sender == 3 ? 2 : 0,
  'text': 'message $number',
  'clientMessageId': clientId,
  'sentAt': '2026-12-29T10:15:00Z',
};

/// A backend chat with numbers that have no gaps.
class _Chat implements ChatService {
  final List<Json> stored = [];
  bool isOpen = true;
  Object? sendError;
  final List<String> sentIds = [];
  final List<int> read = [];

  @override
  Future<ChatPage> messages(String requestId, {int? before, int? after}) async {
    var found = stored.where(
      (m) =>
          (before == null || (m['number'] as int) < before) &&
          (after == null || (m['number'] as int) > after),
    );
    if (after != null) {
      found = found.take(50);
    } else if (found.length > 50) {
      found = found.skip(found.length - 50);
    }
    return ChatPage.fromJson({
      'isOpen': isOpen,
      'readUpTo': 0,
      'otherReadUpTo': 0,
      'messages': found.toList(),
    });
  }

  @override
  Future<ChatMessage> send(
    String requestId, {
    required String clientMessageId,
    String? text,
    String? fileId,
  }) async {
    sentIds.add(clientMessageId);
    if (sendError != null) throw sendError!;
    final known = stored.where((m) => m['clientMessageId'] == clientMessageId);
    if (known.isEmpty) {
      stored.add(
        message(stored.length + 1, sender: 0, clientId: clientMessageId),
      );
    }
    return ChatMessage.fromJson(
      stored.firstWhere((m) => m['clientMessageId'] == clientMessageId),
    );
  }

  @override
  Future<void> markRead(String requestId, int number) async => read.add(number);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Realtime realtime;
  late _Chat chat;
  late ChatController controller;

  Future<void> flush() => Future<void>.delayed(const Duration(milliseconds: 5));
  List<int> numbers() => controller.messages.map((m) => m.number).toList();

  Future<void> open(int count) async {
    realtime = _Realtime();
    chat = _Chat()
      ..stored.addAll([for (var i = 1; i <= count; i++) message(i)]);
    controller = ChatController(
      requestId: 'job-1',
      chat: chat,
      realtime: realtime,
      describeError: (_) => 'Failed.',
      onRead: () {},
    );
    await flush();
  }

  tearDown(() => controller.dispose());

  test('joins, shows the newest and marks them as read', () async {
    await open(3);
    expect(numbers(), [1, 2, 3]);
    expect(chat.read, [3]);
    expect(realtime.calls, ['join']);
  });

  test('loads older messages page by page', () async {
    await open(120);
    expect(numbers().first, 71);
    expect(controller.hasOlder, isTrue);
    await controller.loadOlder();
    await controller.loadOlder();
    expect(numbers(), List.generate(120, (i) => i + 1));
    expect(controller.hasOlder, isFalse);
  });

  test('fills the gap when a message was missed', () async {
    await open(2);
    chat.stored.addAll([message(3), message(4), message(5)]);
    realtime.events$.add(MessageReceived(ChatMessage.fromJson(message(5))));
    await flush();
    expect(numbers(), [1, 2, 3, 4, 5]);
  });

  test('catches up after a reconnect, over more than one page', () async {
    await open(1);
    chat.stored.addAll([for (var i = 2; i <= 130; i++) message(i)]);
    realtime.events$.add(const Reconnected());
    await flush();
    expect(numbers(), hasLength(130));
  });

  test('ignores messages of another job', () async {
    await open(1);
    realtime.events$.add(
      MessageReceived(
        ChatMessage.fromJson({...message(2), 'requestId': 'job-2'}),
      ),
    );
    await flush();
    expect(numbers(), [1]);
  });

  test('a retry uses the same ID, so nothing is sent twice', () async {
    await open(0);
    chat.sendError = Exception('offline');
    await controller.sendText('Hello');
    expect(controller.outgoing.single.error, isNotNull);

    chat.sendError = null;
    await controller.retry(controller.outgoing.single);
    expect(chat.sentIds.toSet(), hasLength(1));
    expect(chat.sentIds.first.length, lessThanOrEqualTo(64));
    expect(controller.outgoing, isEmpty);
    expect(numbers(), [1]);
  });

  test('its own message can arrive as an event first', () async {
    await open(0);
    final sending = controller.sendText('Hello');
    final id = controller.outgoing.single.clientId;
    realtime.events$.add(
      MessageReceived(
        ChatMessage.fromJson(message(1, sender: 0, clientId: id)),
      ),
    );
    await sending;
    await flush();
    expect(controller.outgoing, isEmpty);
    expect(numbers(), [1]);
  });

  test('closes at once when the job ends', () async {
    await open(1);
    expect(controller.isOpen, isTrue);
    chat.isOpen = false;
    realtime.events$.add(const RequestChanged('job-1', 7));
    await flush();
    expect(controller.isOpen, isFalse);
  });

  test('a refused message closes the chat', () async {
    await open(1);
    chat
      ..isOpen = false
      ..sendError = apiError(409, code: 'CHAT_CLOSED');
    await controller.sendText('Too late');
    expect(controller.isOpen, isFalse);
  });

  test('tells about typing at most every 2 seconds', () async {
    await open(1);
    controller
      ..typing()
      ..typing()
      ..typing();
    expect(realtime.calls.where((c) => c == 'typing'), hasLength(1));
  });
}
