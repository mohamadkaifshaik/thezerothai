import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:dzeroth/features/notifications/data/background_message_handler.dart';
import 'package:dzeroth/features/notifications/data/local_message_notifier.dart';

class _RecordingNotifier implements LocalMessageNotifier {
  final List<({String conversationId, String senderName, String preview, int? timestampMs})>
      shown = [];

  @override
  Future<void> showMessage({
    required String conversationId,
    required String senderName,
    required String preview,
    int? timestampMs,
  }) async {
    shown.add((
      conversationId: conversationId,
      senderName: senderName,
      preview: preview,
      timestampMs: timestampMs,
    ));
  }

  @override
  Future<void> cancelConversation(String conversationId) async {}

  @override
  Future<List<PendingNotificationAction>> takePendingActions() async => const [];
}

void main() {
  const convId = '0123456789abcdef0123456789abcdef';

  test('posts decrypted sender and preview for a valid message push', () async {
    final notifier = _RecordingNotifier();
    await handleBackgroundMessageData(
      {'type': 'message', 'conversationId': convId},
      notifier: notifier,
      decryptPreview: (_) async => const DecryptedPushPreview(
        senderName: 'Alice',
        preview: 'Hey, are you free?',
        timestampMs: 1700000000000,
      ),
    );

    expect(notifier.shown, hasLength(1));
    expect(notifier.shown.single.conversationId, convId);
    expect(notifier.shown.single.senderName, 'Alice');
    expect(notifier.shown.single.preview, 'Hey, are you free?');
    expect(notifier.shown.single.timestampMs, 1700000000000);
  });

  test('falls back to generic notification when decryption fails or times out', () async {
    final notifier = _RecordingNotifier();
    await handleBackgroundMessageData(
      {'type': 'message', 'conversationId': convId},
      notifier: notifier,
      decryptPreview: (_) => Future<DecryptedPushPreview?>.error(StateError('locked')),
    );
    expect(notifier.shown, hasLength(1));
    expect(notifier.shown.single.senderName, '');
    expect(notifier.shown.single.preview, '');

    final timedOutNotifier = _RecordingNotifier();
    await handleBackgroundMessageData(
      {'type': 'message', 'conversationId': convId},
      notifier: timedOutNotifier,
      timeout: const Duration(milliseconds: 10),
      decryptPreview: (_) => Completer<DecryptedPushPreview?>().future,
    );
    expect(timedOutNotifier.shown, hasLength(1));
    expect(timedOutNotifier.shown.single.preview, '');
  });

  test('ignores silent nudges, non-message pushes, and malformed ids', () async {
    final notifier = _RecordingNotifier();
    for (final data in [
      {'type': 'message_sync', 'conversationId': convId},
      {'type': 'message_read', 'conversationId': convId},
      {'type': 'follow', 'actorId': 'u1'},
      {'type': 'message', 'conversationId': 'not-a-conv-id'},
    ]) {
      await handleBackgroundMessageData(data, notifier: notifier);
    }
    expect(notifier.shown, isEmpty);
  });

  test('PendingNotificationAction.fromMap parses mark_read and inline_reply', () {
    final read = PendingNotificationAction.fromMap({
      'action': 'mark_read',
      'conversationId': convId,
      'atMs': 123,
    });
    expect(read?.kind, NotificationActionKind.markRead);
    expect(read?.conversationId, convId);

    final reply = PendingNotificationAction.fromMap({
      'action': 'inline_reply',
      'conversationId': convId,
      'text': 'On my way!',
      'atMs': 456,
    });
    expect(reply?.kind, NotificationActionKind.inlineReply);
    expect(reply?.text, 'On my way!');
  });
}
