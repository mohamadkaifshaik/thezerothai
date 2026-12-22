import 'dart:async';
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

// What a one-to-one message replies to (messages plan P1.1a): built from this
// device's vault each time the thread is read, whatever the sender claims.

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

  Future<void> reply(int n, String to, [String text = 'a reply']) =>
      fromBob(n, pb.MessageContent(text: text, replyToMessageId: to));

  DecryptedMessage message(String id) => seen.last.entries
      .whereType<DecryptedMessage>()
      .firstWhere((m) => m.id == id, orElse: () => fail('no message $id'));
  ReplyQuote? quote(int n) => message(_id(n)).quote;
  ReplyQuote text(int n, String text, {required bool mine}) => ReplyQuote(
    messageId: _id(n),
    kind: ReplyQuoteKind.text,
    mine: mine,
    text: text,
  );
  ReplyQuote gone(String id) =>
      ReplyQuote(messageId: id, kind: ReplyQuoteKind.gone);

  test('a reply shows the original this device has, and any other message has '
      'no quote', () async {
    await history(3);
    await open();
    await reply(500, _id(1));
    await reply(501, _id(2));
    expect(quote(500), text(1, 'text 1', mine: true));
    expect(quote(501), text(2, 'text 2', mine: false));
    expect(message(_id(1)).quote, isNull);
    expect(message(_id(1)).replyToMessageId, '');
  });

  test('a reply to a message far above the window shows it without loading '
      'more', () async {
    await history(400);
    await open();
    await reply(500, _id(2));
    expect(quote(500), text(2, 'text 2', mine: false));
    expect(seen.last.entries.length, lessThanOrEqualTo(kThreadPage + 1));
    expect(seen.last.hasMore, isTrue);
  });

  test('fifty replies to one old message open it once, and the next message '
      'opens one row', () async {
    await history(200);
    await h.rig.device.vault.transaction((tx) async {
      for (var n = 300; n < 350; n++) {
        await tx.putMessage(
          StoredMessage(
            conversationId: _c,
            messageId: _id(n),
            createdAtMicros: micros(n),
            mine: true,
            state: StoredMessageState.visible,
            generation: 1,
            epoch: 1,
            content: encodeMessageContent(
              text: 'reply $n',
              replyToMessageId: _id(1),
              reportKey: Uint8List(kReportKeyBytes),
            ),
          ),
        );
      }
    });
    final cipher = h.rig.device.cipher;
    final before = cipher.messagesOpened;
    await open();
    expect(cipher.messagesOpened - before, kThreadPage + 1 + 1);
    expect(quote(349), text(1, 'text 1', mine: true));

    final again = cipher.messagesOpened;
    await port.send(to: _ref, localId: 'l1', text: 'one more');
    await until(
      () => seen.last.entries.whereType<DecryptedMessage>().any(
        (m) => m.text == 'one more' && m.progress == SendProgress.delivered,
      ),
      'delivered',
    );
    await h.settle();
    expect(cipher.messagesOpened - again, lessThanOrEqualTo(1));
  });

  test('an edit of the original changes the quote', () async {
    await fromBob(400, pb.MessageContent(text: 'first words'));
    await open();
    await reply(500, _id(400));
    expect(quote(500)!.text, 'first words');
    await fromBob(
      501,
      MlsEnvelopeBuilder.edit(
        targetMessageId: _id(400),
        newText: 'second words',
        reportKey: Uint8List(kReportKeyBytes),
      ),
    );
    expect(quote(500), text(400, 'second words', mine: false));
  });

  test('an edit of a reply leaves it a reply', () async {
    await history(1);
    await open();
    await reply(500, _id(1), 'yse');
    await fromBob(
      501,
      MlsEnvelopeBuilder.edit(
        targetMessageId: _id(500),
        newText: 'yes',
        reportKey: Uint8List(kReportKeyBytes),
      ),
    );
    expect(message(_id(500)).text, 'yes');
    expect(quote(500), text(1, 'text 1', mine: true));
  });

  test('deleted for me: the quote keeps nothing of it, near or far', () async {
    await history(200);
    await open();
    await reply(500, _id(199));
    await reply(501, _id(2));
    expect(quote(500)!.text, 'text 199');
    expect(quote(501)!.text, 'text 2');
    await port.deleteForMe(_c, _id(199));
    await port.deleteForMe(_c, _id(2));
    await until(
      () => quote(501)!.kind == ReplyQuoteKind.gone,
      'the far one is gone',
    );
    expect(quote(500), gone(_id(199)));
    expect(quote(501), gone(_id(2)));
  });

  test('deleted for everyone: the quote keeps nothing of it', () async {
    await fromBob(400, pb.MessageContent(text: 'a secret'));
    await open();
    await reply(500, _id(400));
    expect(quote(500)!.text, 'a secret');
    await fromBob(
      501,
      MlsEnvelopeBuilder.deleteForEveryone(
        targetMessageId: _id(400),
        reportKey: Uint8List(kReportKeyBytes),
      ),
    );
    expect(quote(500), gone(_id(400)));
  });

  test('an original that disappeared is gone at the next read, also before it '
      'is wiped', () async {
    await history(
      2,
      expiresAtMicros: h.rig.clock.now().microsecondsSinceEpoch + 60000000,
    );
    await open();
    await reply(500, _id(1));
    expect(quote(500)!.text, 'text 1');
    h.rig.clock.advance(const Duration(minutes: 2));
    await reply(501, _id(2));
    expect(quote(500), gone(_id(1)));
    expect(quote(501), gone(_id(2)));
  });

  test('what a hostile app may name: no id, a reaction, an unknown message, '
      'one of another chat', () async {
    const other = '22222222222222222222222222222222';
    await history(1);
    await h.rig.device.vault.transaction(
      (tx) => tx.putMessage(
        StoredMessage(
          conversationId: other,
          messageId: _id(77),
          createdAtMicros: micros(1),
          mine: false,
          state: StoredMessageState.visible,
          generation: 1,
          epoch: 1,
          content: encodeMessageContent(
            text: 'from another chat',
            reportKey: Uint8List(kReportKeyBytes),
          ),
        ),
      ),
    );
    await open();
    await fromBob(
      450,
      pb.MessageContent(
        reaction: pb.MessageReaction(targetMessageId: _id(1), emoji: '👍'),
      ),
    );
    for (final (n, id) in [(500, 'not-an-id'), (501, '../${_id(1)}')]) {
      await reply(n, id);
      expect(message(_id(n)).replyToMessageId, '');
      expect(quote(n), isNull);
      expect(message(_id(n)).text, 'a reply');
    }
    for (final (n, id) in [(502, 450), (503, 999), (504, 77), (505, 505)]) {
      await reply(n, _id(id));
      if (n == id) continue; // Itself: harmless, and shown as it is.
      expect(quote(n), gone(_id(id)), reason: '$id');
    }
  });

  test('an own reply shows its quote while it waits and once it is '
      'sent', () async {
    await history(2);
    await open();
    final held = Completer<void>();
    h.rig.server.beforeSend = (_) => held.future;
    await port.send(
      to: _ref,
      localId: 'local-1',
      text: 'on my way',
      replyToMessageId: _id(2),
    );
    await until(
      () => seen.last.entries.any((e) => e.id == 'local-1'),
      'the waiting row',
    );
    expect(message('local-1').quote, text(2, 'text 2', mine: false));
    held.complete();
    await until(
      () => !seen.last.entries.any((e) => e.id == 'local-1'),
      'the sent row',
    );
    final sent = seen.last.entries.whereType<DecryptedMessage>().firstWhere(
      (m) => m.text == 'on my way',
    );
    expect(sent.quote, text(2, 'text 2', mine: false));
    h.rig.server.beforeSend = null;
  });

  test('the port refuses a reply to something that is not a message '
      'id', () async {
    await expectLater(
      port.send(
        to: _ref,
        localId: 'l1',
        text: 'hi',
        replyToMessageId: 'local-1',
      ),
      throwsArgumentError,
    );
    expect((await h.rig.device.vault.outbox()).items, isEmpty);
  });
}
