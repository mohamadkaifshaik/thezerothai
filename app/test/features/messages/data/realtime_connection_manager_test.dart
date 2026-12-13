import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:dzeroth/features/messages/data/realtime_connection_manager.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeSocket implements RealtimeSocket {
  final StreamController<String> _incoming = StreamController<String>();
  final List<String> sent = [];
  bool closed = false;

  @override
  Stream<String> get messages => _incoming.stream;

  @override
  void send(String data) => sent.add(data);

  void emit(Map<String, Object?> json) => _incoming.add(jsonEncode(json));

  void drop() => _incoming.close();

  @override
  Future<void> close() async {
    closed = true;
    if (!_incoming.isClosed) await _incoming.close();
  }
}

void main() {
  test('RealtimeConnectionManager dispatches sync/typing and reconnects with backoff', () {
    fakeAsync((async) {
      final sockets = <_FakeSocket>[];
      final hints = <RealtimeEvent>[];
      final typings = <RealtimeEvent>[];

      final mgr = RealtimeConnectionManager(
        fetchTicket: () async => 'ticket-${sockets.length + 1}',
        connectSocket: (uri) async {
          expect(uri.scheme, 'wss');
          expect(uri.path, '/ws/messaging');
          expect(uri.queryParameters['ticket'], isNotEmpty);
          final s = _FakeSocket();
          sockets.add(s);
          return s;
        },
        baseHttpUri: Uri.parse('https://api.dzeroth.test'),
        onSyncHint: hints.add,
        onTyping: typings.add,
        initialBackoff: const Duration(seconds: 1),
        random: Random(0),
      );

      mgr.start();
      async.flushMicrotasks();

      expect(mgr.isConnected.value, isTrue);
      expect(sockets, hasLength(1));

      // Incoming opaque message hint triggers sync callback.
      sockets.first.emit({
        'type': 'message',
        'conversation_id': 'c1',
        'mls_gen': 1,
        'mls_epoch': 3,
      });
      // Incoming typing indicator triggers typing callback.
      sockets.first.emit({
        'type': 'typing',
        'conversation_id': 'c1',
        'peer_uid': 'bob',
        'typing': true,
      });
      async.flushMicrotasks();

      expect(hints, hasLength(1));
      expect(hints.single.conversationId, 'c1');
      expect(hints.single.mlsEpoch, 3);
      expect(typings, hasLength(1));
      expect(typings.single.typing, isTrue);

      // Outgoing typing frame is sent over WS.
      mgr.sendTyping(conversationId: 'c1', peerUid: 'bob', typing: true);
      expect(sockets.first.sent, hasLength(1));

      // Drop socket -> disconnects and reconnects after backoff.
      sockets.first.drop();
      async.flushMicrotasks();
      expect(mgr.isConnected.value, isFalse);

      async.elapse(const Duration(seconds: 2));
      async.flushMicrotasks();
      expect(sockets, hasLength(2));
      expect(mgr.isConnected.value, isTrue);

      unawaited(mgr.dispose());
      async.flushMicrotasks();
    });
  });

  test('rapid stop/start during connect closes stale socket without tearing down live socket', () {
    fakeAsync((async) {
      final firstCompleter = Completer<_FakeSocket>();
      final secondCompleter = Completer<_FakeSocket>();
      var calls = 0;

      final mgr = RealtimeConnectionManager(
        fetchTicket: () async => 'ticket-${++calls}',
        connectSocket: (_) =>
            calls == 1 ? firstCompleter.future : secondCompleter.future,
        baseHttpUri: Uri.parse('https://api.dzeroth.test'),
        onSyncHint: (_) {},
        random: Random(0),
      );

      mgr.start();
      async.flushMicrotasks();
      expect(calls, 1);

      // Rapid stop -> start while connect #1 is still awaiting connectSocket.
      unawaited(mgr.stop());
      mgr.start();
      async.flushMicrotasks();
      expect(calls, 2);

      // Connect #2 finishes and becomes the live socket.
      final sock2 = _FakeSocket();
      secondCompleter.complete(sock2);
      async.flushMicrotasks();
      expect(mgr.isConnected.value, isTrue);

      // Connect #1 finishes late: must be closed immediately and must not
      // disconnect the live socket #2.
      final sock1 = _FakeSocket();
      firstCompleter.complete(sock1);
      async.flushMicrotasks();
      expect(sock1.closed, isTrue);
      expect(sock2.closed, isFalse);
      expect(mgr.isConnected.value, isTrue);

      unawaited(mgr.dispose());
      async.flushMicrotasks();
    });
  });
}
