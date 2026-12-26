import 'package:dzeroth/features/notifications/data/local_message_notifier.dart';
import 'package:dzeroth/features/notifications/data/notification_action_runner.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const a = '0123456789abcdef0123456789abcdef';
  const b = 'fedcba9876543210fedcba9876543210';

  late List<String> reads;
  late List<NotificationActionKind> failed;

  NotificationActionRunner runner({String? failing}) =>
      NotificationActionRunner(
        markRead: (id) async {
          if (id == failing) throw StateError('offline');
          reads.add(id);
        },
        onFailed: (kind, _) => failed.add(kind),
      );

  setUp(() {
    reads = [];
    failed = [];
  });

  PendingNotificationAction read(String id, int at) =>
      PendingNotificationAction(
        kind: NotificationActionKind.markRead,
        conversationId: id,
        atMs: at,
      );

  test('several taps in one conversation are one read', () async {
    await runner().run([read(a, 1), read(b, 2), read(b, 3)]);
    expect(reads, [a, b]);
    expect(failed, isEmpty);
  });

  test('a malformed id is dropped', () async {
    await runner().run([read('ABC', 1)]);
    expect(reads, isEmpty);
    expect(failed, isEmpty);
  });

  test('a failing read is reported and the rest still run', () async {
    await runner(failing: a).run([read(a, 1), read(b, 2)]);
    expect(reads, [b]);
    expect(failed, [NotificationActionKind.markRead]);
  });
}
