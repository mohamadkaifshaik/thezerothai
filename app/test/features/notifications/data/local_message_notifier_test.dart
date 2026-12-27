import 'package:dzeroth/features/notifications/data/local_message_notifier.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// The Dart half of `dzeroth/local_notifications`; the native half is
/// MessageNotificationChannelTest.kt.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dzeroth/local_notifications');
  const notifier = MethodChannelLocalMessageNotifier();
  final calls = <MethodCall>[];
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  void native(Object? Function(MethodCall call) answer) =>
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return answer(call);
      });

  Future<void> callAll() async {
    await notifier.showMessage(
      conversationId: 'c1',
      senderName: 'Asha',
      preview: 'hi',
    );
    await notifier.cancelConversation('c1');
    await notifier.cancelSocial();
    expect(await notifier.takeOpenedConversation(), isNull);
    expect(await notifier.takePendingActions(), isEmpty);
  }

  setUp(() {
    calls.clear();
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
  });
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    messenger.setMockMethodCallHandler(channel, null);
  });

  test('a message goes over with the names the native side reads', () async {
    native((_) => null);
    await notifier.showMessage(
      conversationId: 'c1',
      senderName: 'Asha',
      preview: 'hi',
      timestampMs: 5,
    );
    await notifier.cancelConversation('c1');
    expect(calls.first.method, 'showMessageNotification');
    expect(calls.first.arguments, {
      'conversationId': 'c1',
      'senderName': 'Asha',
      'preview': 'hi',
      'timestampMs': 5,
    });
    expect(calls.last.method, 'cancelConversation');
    expect(calls.last.arguments, 'c1');
  });

  test('only well-formed actions come back', () async {
    native(
      (_) => [
        {'action': 'mark_read', 'conversationId': 'c1', 'atMs': 9},
        {'action': 'reply', 'conversationId': 'c1'},
        {'action': 'mark_read', 'conversationId': ''},
        {'action': 'mark_read'},
        'text',
      ],
    );
    final action = (await notifier.takePendingActions()).single;
    expect(action.kind, NotificationActionKind.markRead);
    expect(action.conversationId, 'c1');
    expect(action.atMs, 9);
  });

  test('the opened conversation comes back', () async {
    native((_) => 'c1');
    expect(await notifier.takeOpenedConversation(), 'c1');
  });

  test('a native failure or a missing channel never throws', () async {
    native((_) => throw PlatformException(code: 'x'));
    await callAll();
    expect(calls, hasLength(5));
    messenger.setMockMethodCallHandler(channel, null);
    await callAll();
  });

  test('other platforms are not asked', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    native((_) => fail('called'));
    await callAll();
    expect(calls, isEmpty);
  });
}
