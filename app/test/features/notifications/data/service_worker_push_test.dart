import 'package:dzeroth/features/notifications/data/service_worker_push.dart';
import 'package:flutter_test/flutter_test.dart';

/// What firebase-messaging-sw.js posts to an open tab is a push like the ones
/// Firebase delivers; anything else on that channel is not.
void main() {
  final conv = 'a' * 32;

  test('a silent nudge of the worker is a push', () {
    final m = pushFromServiceWorker({
      'source': 'dzeroth-push',
      'type': 'message_sync',
      'conversationId': conv,
    })!;
    expect(m.isMessageSync, isTrue);
    expect(m.conversationId, conv);
    expect(
      pushFromServiceWorker({
        'source': 'dzeroth-push',
        'type': 'badge_sync',
        'conversationId': '',
      })!.isBadgeSync,
      isTrue,
    );
  });

  test('other messages are not', () {
    for (final other in <Object?>[
      null,
      'x',
      const <String, Object?>{},
      const {'type': 'message_sync'},
      const {'source': 'other', 'type': 'message_sync'},
      const {'source': 'dzeroth-push', 'type': 7},
    ]) {
      expect(pushFromServiceWorker(other), isNull, reason: '$other');
    }
  });
}
