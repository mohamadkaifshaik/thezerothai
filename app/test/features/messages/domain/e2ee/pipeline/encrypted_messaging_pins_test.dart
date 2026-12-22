import 'dart:typed_data';

import 'package:dzeroth/core/crypto/mls_derivations.dart';
import 'package:dzeroth/core/vault/secure_vault.dart';
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging.dart';
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging_impl.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sender/message_content_codec.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sender/mls_envelope.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as ts;

import '../../../../../support/rigs/e2ee_pipeline_harness.dart';
import '../../../../../support/rigs/e2ee_pipeline_rig.dart';

// Pinned and forwarded messages of a one-to-one chat (messages plan P2.5).

const _c = '11111111111111111111111111111111';
const _ref = ThreadRef.conversation(_c);

String _id(int n) => n.toRadixString(16).padLeft(32, '0');

void main() {
  late PipelineHarness h;
  late EncryptedMessagingImpl port;
  late RigOffer offer;
  late List<EncryptedThread> seen;

  setUp(() async {
    h = await PipelineHarness.create();
    final bob = await RigPeer.create('bob');
    h.rig.keys.peers['ref-bob'] = [rigKeyDevice(bob.idString, bob.key)];
    port = EncryptedMessagingImpl(h.pipeline);
    offer = await h.offer(_c, bob);
    await h.ready();
    seen = [];
  });
  tearDown(() => h.dispose());

  int micros(int n) =>
      h.rig.clock.now().microsecondsSinceEpoch - 10000000000 + n * 1000000;

  /// [count] older messages of this chat, straight into the vault: "text n".
  Future<void> history(int count, {int? expiresAtMicros}) =>
      h.rig.device.vault.transaction((tx) async {
        for (var n = 1; n <= count; n++) {
          await tx.putMessage(
            StoredMessage(
              conversationId: _c,
              messageId: _id(n),
              createdAtMicros: micros(n),
              mine: n.isOdd,
              state: StoredMessageState.visible,
              generation: 1,
              epoch: 1,
              expiresAtMicros: expiresAtMicros,
              content: encodeMessageContent(
                text: 'text $n',
                reportKey: Uint8List(kReportKeyBytes),
              ),
            ),
          );
        }
      });

  Future<void> until(bool Function() done, String what) async {
    for (var i = 0; i < 1000; i++) {
      if (done()) return;
      await Future<void>.delayed(Duration.zero);
    }
    fail('never: $what');
  }

  Future<void> open() async {
    final sub = port.watchThread(_ref).listen(seen.add);
    addTearDown(sub.cancel);
    await until(() => seen.isNotEmpty, 'the first thread');
    await h.settle();
  }

  /// [content] arrives from bob as message [n].
  Future<void> fromBob(int n, pb.MessageContent content) async {
    content.reportKey = Uint8List(kReportKeyBytes);
    final bytes = content.writeToBuffer();
    final g = offer.add.group;
    final r = await g.owner.engine.encrypt(g.owner.state, g.state, bytes);
    g.state = r.groupState;
    h.rig.server.addMessage(
      pb.Message(
        id: _id(n),
        conversationId: _c,
        state: MessageState.MESSAGE_STATE_VISIBLE,
        createdAt: ts.Timestamp.fromDateTime(h.rig.clock.now()),
        ciphertext: r.ciphertext,
        mlsGeneration: Int64(1),
        mlsEpoch: Int64(r.epoch),
        reportCommitment: reportCommitment(bytes),
      ),
    );
    await h.pipeline.receiver.pullLive(_c);
    await h.settle();
  }

  DecryptedMessage message(String id) => seen.last.entries
      .whereType<DecryptedMessage>()
      .firstWhere((m) => m.id == id, orElse: () => fail('no message $id'));

  Future<void> pin(int n, String target, {bool pinned = true}) => fromBob(
    n,
    MlsEnvelopeBuilder.pin(
      targetMessageId: target,
      pinned: pinned,
      reportKey: const [],
    ),
  );

  List<(String, String)> pinned() => [
    for (final p in seen.last.pinned) (p.messageId, p.line),
  ];

  test("the peer's pins show, the last pinned first, at most three; none is a "
      'message of the thread', () async {
    await history(5);
    await open();
    final entries = seen.last.entries.length;
    for (var n = 1; n <= 4; n++) {
      h.rig.clock.advance(const Duration(seconds: 1));
      await pin(500 + n, _id(n));
    }
    expect(pinned(), [
      (_id(4), 'text 4'),
      (_id(3), 'text 3'),
      (_id(2), 'text 2'),
    ]);
    expect(seen.last.entries, hasLength(entries));
    h.rig.clock.advance(const Duration(seconds: 1));
    await pin(505, _id(4), pinned: false);
    expect(pinned().map((p) => p.$1), [_id(3), _id(2), _id(1)]);
  });

  test('a message that is not here, or no longer, is not pinned', () async {
    await history(2);
    await open();
    await pin(500, _id(99));
    await pin(501, _id(1));
    expect(pinned(), [(_id(1), 'text 1')]);
    await port.deleteForMe(_c, _id(1));
    await h.settle();
    expect(pinned(), isEmpty);
  });

  test('pinning sends a control for both sides', () async {
    await history(1);
    await open();
    expect(await port.pin(_c, _id(1), pinned: true), MessageControlResult.done);
    await until(() => seen.last.pinned.isNotEmpty, 'my own pin');
    expect(pinned(), [(_id(1), 'text 1')]);
    expect(
      await port.pin(_c, _id(77), pinned: true),
      MessageControlResult.unavailable,
      reason: 'it is not here',
    );
  });

  test('a forwarded message says so, sent and received', () async {
    await open();
    await fromBob(500, pb.MessageContent(text: 'news', forwarded: true));
    await fromBob(501, pb.MessageContent(text: 'mine'));
    expect(message(_id(500)).forwarded, isTrue);
    expect(message(_id(501)).forwarded, isFalse);
    final outcome = await port.send(
      to: _ref,
      localId: 'l1',
      text: 'passed on',
      forwarded: true,
    );
    expect(outcome.kind, SendOutcomeKind.queued);
    await h.settle();
    final sent = seen.last.entries.whereType<DecryptedMessage>().singleWhere(
      (m) => m.text == 'passed on',
    );
    expect(sent.forwarded, isTrue);
  });
}
