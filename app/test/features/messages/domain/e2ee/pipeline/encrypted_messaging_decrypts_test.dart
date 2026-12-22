import 'dart:typed_data';

import 'package:dzeroth/core/vault/secure_vault.dart';
import 'package:dzeroth/features/keys/domain/device_keys_service.dart'
    show DeviceKeysStatus;
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging.dart';
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging_impl.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sender/message_content_codec.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:flutter_test/flutter_test.dart';

import '../../../../../support/rigs/e2ee_pipeline_harness.dart';
import '../../../../../support/rigs/e2ee_pipeline_rig.dart';

// How many messages the port decrypts from the vault (U5, U6). The numbers
// are the point: reading a thread or the inbox again must not open again what
// was opened. scripts/bench-messages.sh measures the same at scale.

const _c = '11111111111111111111111111111111';

void main() {
  late PipelineHarness h;
  late RigPeer bob;
  late EncryptedMessagingImpl port;
  const ref = ThreadRef.conversation(_c);

  setUp(() async {
    h = await PipelineHarness.create();
    bob = await RigPeer.create('bob');
    h.rig.keys.peers['ref-bob'] = [rigKeyDevice(bob.idString, bob.key)];
    port = EncryptedMessagingImpl(h.pipeline);
  });
  tearDown(() => h.dispose());

  int decrypted() => h.rig.device.cipher.messagesOpened;

  String id(int n) => n.toRadixString(16).padLeft(32, '0');

  StoredMessage row(
    String conversation,
    int n, {
    String? text,
    String? reactsTo,
    int delivery = 0,
  }) => StoredMessage(
    conversationId: conversation,
    messageId: id(n),
    createdAtMicros: 1000000 + n,
    mine: true,
    state: StoredMessageState.visible,
    generation: 1,
    epoch: 1,
    deliveryState: delivery,
    controlKind: reactsTo == null
        ? StoredMessageControlKind.none
        : StoredMessageControlKind.reaction,
    content: encodeMessageContent(
      text: text ?? 'text $n',
      reportKey: Uint8List(32),
      reaction: reactsTo == null
          ? null
          : pb.MessageReaction(targetMessageId: reactsTo, emoji: '👍'),
    ),
  );

  Future<void> store(Iterable<StoredMessage> rows) =>
      h.rig.device.vault.transaction((tx) async {
        for (final r in rows) {
          await tx.putMessage(r);
        }
      });

  Future<void> open(List<EncryptedThread> seen) async {
    final sub = port.watchThread(ref).listen(seen.add);
    addTearDown(sub.cancel);
    while (seen.isEmpty) {
      await Future<void>.delayed(Duration.zero);
    }
    await h.settle();
  }

  /// Has the open thread read the vault again, as every change does.
  Future<int> again(List<EncryptedThread> seen) async {
    final before = decrypted();
    final emitted = seen.length;
    // One build for each status; the second runs once the first is done.
    h.deviceKeys
      ..phase = DeviceKeysStatus.dormant
      ..phase = DeviceKeysStatus.ready;
    while (seen.length == emitted) {
      await Future<void>.delayed(Duration.zero);
    }
    await h.settle();
    return decrypted() - before;
  }

  DecryptedMessage message(List<EncryptedThread> seen, int n) => seen
      .last
      .entries
      .whereType<DecryptedMessage>()
      .firstWhere((m) => m.id == id(n));

  test('a thread read again opens nothing; a new message opens one; loading '
      'older ones opens only those', () async {
    await h.offer(_c, bob);
    await h.ready();
    await store([
      for (var n = 1; n <= 200; n++) row(_c, n),
      for (var n = 1; n <= 200; n++) row(_c, 1000 + n, reactsTo: id(n)),
    ]);
    final before = decrypted();
    final seen = <EncryptedThread>[];
    await open(seen);
    expect(
      decrypted() - before,
      kThreadPage + 1 + 200,
      reason: 'the window, one more to see that there is more, the reactions',
    );
    expect(await again(seen), 0);

    await store([row(_c, 201)]);
    expect(await again(seen), 1);
    expect(message(seen, 201).text, 'text 201');

    final loading = decrypted();
    await port.loadOlder(ref);
    await h.settle();
    expect(decrypted() - loading, lessThanOrEqualTo(kThreadPage));
    await port.loadOlder(ref);
    await h.settle();
    expect(seen.last.entries.length, greaterThan(2 * kThreadPage));
    await store([row(_c, 202)]);
    expect(await again(seen), 1, reason: 'whatever is loaded');
  });

  test('a changed row is opened again and shown as it is now', () async {
    await h.offer(_c, bob);
    await h.ready();
    await store([for (var n = 1; n <= 5; n++) row(_c, n)]);
    final seen = <EncryptedThread>[];
    await open(seen);
    // Its text, its delivery state, a reaction to it, and its end.
    await store([row(_c, 3, text: 'edited')]);
    expect(await again(seen), 1);
    expect(message(seen, 3).text, 'edited');
    await h.rig.device.vault.transaction(
      (tx) => tx.advanceDeliveryState(_c, id(4), deliveryState: 2),
    );
    await again(seen);
    expect(message(seen, 4).deliveryState, 2);
    await store([row(_c, 1001, reactsTo: id(3))]);
    expect(await again(seen), 1);
    expect(message(seen, 3).reactions.single.emoji, '👍');
    expect(message(seen, 2).reactions, isEmpty);
    await h.rig.device.vault.transaction((tx) => tx.deleteConversation(_c));
    expect(await again(seen), 0);
    expect(seen.last.entries, isEmpty);
  });

  test('a thread nobody watches keeps nothing decrypted: opened again it '
      'opens its window again', () async {
    await h.offer(_c, bob);
    await h.ready();
    await store([for (var n = 1; n <= 5; n++) row(_c, n)]);
    await port.watchThread(ref).first;
    await h.settle();
    final before = decrypted();
    await port.watchThread(ref).first;
    await h.settle();
    expect(decrypted() - before, 5);
  });

  test('the inbox opens one row for each chat, past reactions and system '
      'rows', () async {
    final ids = [for (var i = 0; i < 20; i++) id(0xc00 + i)];
    for (final c in ids) {
      await h.offer(c, bob);
    }
    await h.ready();
    for (final c in ids) {
      await store([
        for (var n = 1; n <= 60; n++) row(c, n),
        for (var n = 1; n <= 10; n++) row(c, 1000 + n, reactsTo: id(n)),
      ]);
    }
    final before = decrypted();
    final previews = await port.previews(ids);
    expect(decrypted() - before, ids.length);
    expect(previews, hasLength(ids.length));
    expect({for (final p in previews.values) p.text}, {'text 60'});
  });
}
