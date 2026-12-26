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

// Message controls against a server that keeps the real one's rules.

const _c = '11111111111111111111111111111111';
const _ref = ThreadRef.conversation(_c);

void main() {
  late PipelineHarness h;
  late EncryptedMessagingImpl port;
  late RigOffer offer;

  setUp(() async {
    h = await PipelineHarness.create();
    final bob = await RigPeer.create('bob');
    h.rig.keys.peers['ref-bob'] = [rigKeyDevice(bob.idString, bob.key)];
    port = EncryptedMessagingImpl(h.pipeline, receiptDebounce: Duration.zero);
    offer = await h.offer(_c, bob);
    await h.ready();
  });
  tearDown(() => h.dispose());

  test('delete for everyone removes the ciphertext the server holds', () async {
    final seen = <EncryptedThread>[];
    final sub = port.watchThread(_ref).listen(seen.add);
    addTearDown(sub.cancel);
    await port.send(to: _ref, localId: 'l1', text: 'a mistake');

    DecryptedMessage? sent() => seen.lastOrNull?.entries
        .whereType<DecryptedMessage>()
        .where(
          (m) => m.text == 'a mistake' && m.progress == SendProgress.delivered,
        )
        .firstOrNull;
    for (var i = 0; i < 1000 && sent() == null; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    final id = sent()!.id;
    expect(h.rig.server.holdsCiphertext(_c, id), isTrue);

    expect(await port.deleteForEveryone(_c, id), MessageControlResult.done);
    await h.settle();
    expect(h.rig.server.holdsCiphertext(_c, id), isFalse);
  });

  /// [content] arrives from bob as message [id].
  Future<void> fromBob(String id, pb.MessageContent content) async {
    content.reportKey = Uint8List(kReportKeyBytes);
    final bytes = content.writeToBuffer();
    final g = offer.add.group;
    final r = await g.owner.engine.encrypt(g.owner.state, g.state, bytes);
    g.state = r.groupState;
    h.rig.server.addMessage(
      pb.Message(
        id: id,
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
    // The receipt's own timer, then its send.
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await h.settle();
  }

  test('a message is answered with one delivered receipt', () async {
    await fromBob('a' * 32, pb.MessageContent(text: 'hello'));
    expect(h.rig.server.sends, hasLength(1));
  });

  test('a receipt is not answered: two devices would never stop', () async {
    await fromBob(
      'b' * 32,
      MlsEnvelopeBuilder.receipt(
        kind: pb.MessageReceiptKind.MESSAGE_RECEIPT_KIND_DELIVERED,
        messageIds: ['c' * 32],
        watermarkUnixMs: 1,
        reportKey: const [],
      ),
    );
    expect(h.rig.server.sends, isEmpty);
  });

  /// A text written with no connection: a row nothing has encrypted yet.
  Future<void> writtenOffline(PipelineHarness h, String id) =>
      h.rig.device.vault.transaction(
        (tx) => tx.putOutbox(
          OutboxItem(
            idempotencyKey: id * 32,
            localId: 'offline-$id',
            expectedMessageId: 'd' * 32,
            conversationId: _c,
            generation: 0,
            epoch: 0,
            ciphertext: Uint8List(0),
            reportCommitment: Uint8List(0),
            content: encodeMessageContent(
              text: 'written offline',
              reportKey: Uint8List(kReportKeyBytes),
            ),
            createdAtMicros: h.rig.clock.now().microsecondsSinceEpoch,
            stage: OutboxStage.plain,
          ),
        ),
      );

  test('a text written offline goes out at the next start', () async {
    final again = await PipelineHarness.create();
    addTearDown(again.dispose);
    final bob = await RigPeer.create('bob');
    again.rig.keys.peers['ref-bob'] = [rigKeyDevice(bob.idString, bob.key)];
    await again.offer(_c, bob);
    await again.ready();
    // The group is there; the app is opened again, with nothing on screen.
    again.pipeline.dispose();
    await writtenOffline(again, 'e');
    again.pipeline = again.build();
    await again.ready();
    expect(again.rig.server.sends, hasLength(1));
  });

  test('a connection that came back in the background sends on the return '
      'to the app', () async {
    h.pipeline.onAppPaused();
    await writtenOffline(h, 'f');
    h.pipeline.onReconnect();
    await h.settle();
    expect(h.rig.server.sends, isEmpty);
    h.pipeline.onAppResumed();
    await h.settle();
    expect(h.rig.server.sends, hasLength(1));
  });
}
