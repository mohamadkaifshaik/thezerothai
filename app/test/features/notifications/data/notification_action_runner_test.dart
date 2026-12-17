import 'package:dzeroth/features/notifications/data/local_message_notifier.dart';
import 'package:dzeroth/features/notifications/data/notification_action_runner.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const a = '0123456789abcdef0123456789abcdef';
  const b = 'fedcba9876543210fedcba9876543210';

  late List<(String, String)> replies;
  late List<String> reads;
  late List<NotificationActionKind> failed;
  late bool acceptReplies;

  NotificationActionRunner runner() => NotificationActionRunner(
    reply: (id, text) async {
      replies.add((id, text));
      return acceptReplies;
    },
    markRead: (id) async => reads.add(id),
    onFailed: (kind, _) => failed.add(kind),
  );

  setUp(() {
    replies = [];
    reads = [];
    failed = [];
    acceptReplies = true;
  });

  PendingNotificationAction reply(String id, String text, int at) =>
      PendingNotificationAction(
        kind: NotificationActionKind.inlineReply,
        conversationId: id,
        text: text,
        atMs: at,
      );
  PendingNotificationAction read(String id, int at) =>
      PendingNotificationAction(
        kind: NotificationActionKind.markRead,
        conversationId: id,
        atMs: at,
      );

  test(
    'replies go out in the order they were typed, then one read each',
    () async {
      await runner().run([
        reply(a, 'second', 2),
        reply(a, ' first ', 1),
        read(b, 3),
        read(b, 4),
      ]);
      expect(replies, [(a, 'first'), (a, 'second')]);
      expect(reads, unorderedEquals([a, b]));
      expect(failed, isEmpty);
    },
  );

  test('a malformed id or an empty reply is dropped', () async {
    await runner().run([
      reply('not-an-id', 'hi', 1),
      reply(a, '   ', 2),
      read('ABC', 3),
    ]);
    expect(replies, isEmpty);
    expect(reads, isEmpty);
  });

  test(
    'a refused or failing reply is reported and the rest still run',
    () async {
      acceptReplies = false;
      final r = NotificationActionRunner(
        reply: (id, text) async {
          replies.add((id, text));
          if (text == 'boom') throw StateError('vault locked');
          return false;
        },
        markRead: (id) async {
          if (id == b) throw StateError('offline');
          reads.add(id);
        },
        onFailed: (kind, _) => failed.add(kind),
      );
      await r.run([reply(a, 'boom', 1), reply(a, 'no', 2), read(b, 3)]);
      expect(replies.length, 2);
      expect(reads, [a]);
      expect(failed, [
        NotificationActionKind.inlineReply,
        NotificationActionKind.inlineReply,
        NotificationActionKind.markRead,
      ]);
    },
  );
}
