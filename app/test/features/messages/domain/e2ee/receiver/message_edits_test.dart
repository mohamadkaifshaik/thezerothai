import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:dzeroth/core/vault/db/vault_database.dart';
import 'package:dzeroth/core/vault/secure_vault.dart';
import 'package:dzeroth/features/messages/domain/e2ee/receiver/message_edits.dart';
import 'package:dzeroth/features/messages/domain/e2ee/receiver/mls_control_processor.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sender/mls_envelope.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../support/fakes/fake_vault_cipher.dart';

// Edits, deletes and timers of a one-to-one chat as they arrive, in any order,
// through the one way every message is stored.

const _second = 1000000;
final _key = List<int>.filled(32, 7);

pb.MessageContent _text(String text, {int ttl = 0}) =>
    MlsEnvelopeBuilder.text(text: text, reportKey: _key, ttlSeconds: ttl);
pb.MessageContent _edit(String target, String text) => MlsEnvelopeBuilder.edit(
  targetMessageId: target,
  newText: text,
  reportKey: _key,
);
pb.MessageContent _delete(String target) =>
    MlsEnvelopeBuilder.deleteForEveryone(
      targetMessageId: target,
      reportKey: _key,
    );
pb.MessageContent _timer(int seconds) =>
    MlsEnvelopeBuilder.ttlUpdate(ttlSeconds: seconds, reportKey: _key);

void main() {
  late SecureVault vault;

  setUp(
    () async => vault = await openVaultOnDatabase(
      VaultDatabase.forTesting(NativeDatabase.memory()),
      uid: 'alice-uid',
      cipher: FakeVaultCipher(),
    ),
  );
  tearDown(() => vault.close());

  /// [content] arrives as [id], sent [at] seconds in by [device].
  Future<void> arrive(
    String id,
    int at,
    pb.MessageContent content, {
    bool mine = false,
    int device = 1,
    String conversation = 'c1',
    String check = StoredMessageCheck.ok,
  }) => vault.transaction(
    (tx) => putMessageApplyingControls(
      vault,
      tx,
      conversation,
      StoredMessage(
        conversationId: conversation,
        messageId: id,
        createdAtMicros: at * _second,
        mine: mine,
        state: StoredMessageState.visible,
        generation: 1,
        epoch: 1,
        content: content.writeToBuffer(),
        check: check,
        senderDeviceId: Uint8List.fromList(List.filled(16, device)),
      ),
    ),
  );

  Future<StoredMessage> row(String id, [String conversation = 'c1']) async =>
      (await vault.message(conversation, id))!;
  Future<String> shown(String id) async =>
      pb.MessageContent.fromBuffer((await row(id)).content!).text;
  Future<List<String>> applied(String id) async => [
    for (final e in await MessageEdits.applied(vault, 'c1', id)) e.messageId,
  ];

  test('an edit changes what is shown and keeps the exact bytes of the message '
      'and of every edit', () async {
    final original = _text('first')..sharedPostId = '1' * 19;
    final e1 = _edit('m', 'second'), e2 = _edit('m', 'third');
    await arrive('m', 1, original);
    await arrive('e1', 2, e1);
    await arrive('e2', 3, e2);

    final m = await row('m');
    expect(await shown('m'), 'third');
    expect(pb.MessageContent.fromBuffer(m.content!).sharedPostId, '1' * 19);
    expect(m.editedAtMicros, 3 * _second);
    expect(m.originalContent, original.writeToBuffer());
    expect(await applied('m'), ['e1', 'e2']);
    expect((await row('e1')).content, e1.writeToBuffer());
    expect((await row('e2')).content, e2.writeToBuffer());
    expect((await row('e1')).targetMessageId, 'm');
  });

  test('the same five edits apply and the same text shows, whatever the order '
      'seven arrive in', () async {
    final orders = [
      [1, 2, 3, 4, 5, 6, 7],
      [7, 6, 5, 4, 3, 2, 1],
      [4, 7, 1, 6, 2, 5, 3],
    ];
    for (final (n, order) in orders.indexed) {
      for (final early in [false, true]) {
        final m = 'm$n$early';
        if (!early) await arrive(m, 1, _text('first'));
        for (final i in order) {
          await arrive('$m-e$i', 1 + i, _edit(m, 'edit $i'));
        }
        if (early) await arrive(m, 1, _text('first'));
        final reason = '$order, message ${early ? 'last' : 'first'}';
        expect(await shown(m), 'edit 5', reason: reason);
        expect(await applied(m), [
          for (var i = 1; i <= 5; i++) '$m-e$i',
        ], reason: reason);
        for (final i in [6, 7]) {
          expect((await row('$m-e$i')).content, isNull, reason: reason);
        }
        expect(
          pb.MessageContent.fromBuffer((await row(m)).originalContent!).text,
          'first',
        );
      }
    }
  });

  test('two edits with the same time are ordered by their id', () async {
    await arrive('m', 1, _text('first'));
    await arrive('eb', 2, _edit('m', 'b'));
    await arrive('ea', 2, _edit('m', 'a'));
    expect(await shown('m'), 'b');
  });

  test('a refused edit changes nothing and leaves no text', () async {
    await arrive('m', 1, _text('first'));
    await arrive('own', 1, _text('mine'), mine: true);
    await arrive('gone', 1, _text('gone'));
    await arrive('d', 2, _delete('gone'));
    await arrive('not-author', 2, _edit('own', 'x'));
    await arrive('late', 1 + 21 * 60, _edit('m', 'x'));
    await arrive('of-deleted', 3, _edit('gone', 'x'));
    // Its text could not be reported: it does not match its commitment.
    await arrive(
      'unverified',
      2,
      _edit('m', 'x'),
      check: StoredMessageCheck.unverified,
    );
    for (final id in ['not-author', 'late', 'of-deleted', 'unverified']) {
      expect((await row(id)).content, isNull, reason: id);
      expect((await row(id)).editSlot, isNull, reason: id);
    }
    expect(await shown('m'), 'first');
    expect(await shown('own'), 'mine');
    expect((await row('m')).originalContent, isNull);
  });

  test('controls that come first wait for their message; only its author\'s '
      'apply, and a delete beats edits', () async {
    await arrive('e', 2, _edit('m', 'edited'));
    await arrive('spoof', 2, _delete('m'), mine: true, device: 2);
    expect((await row('e')).controlState, StoredControlState.waiting);
    await arrive('m', 1, _text('first'));
    expect(await shown('m'), 'edited');
    expect((await row('e')).controlState, StoredControlState.done);
    expect((await row('spoof')).controlState, StoredControlState.done);

    await arrive('e2', 3, _edit('n', 'SECRET'));
    await arrive('d2', 4, _delete('n'));
    await arrive('n', 1, _text('never shown'));
    expect((await row('n')).state, StoredMessageState.removed);
    expect((await row('e2')).content, isNull);
  });

  test('one device cannot keep more than 64 waiting nor push out another '
      'person\'s or another chat\'s', () async {
    await arrive('other', 1, _delete('x'), conversation: 'c2');
    await arrive('quiet', 1, _delete('y'), mine: true, device: 9);
    for (var i = 0; i < 80; i++) {
      await arrive('s$i', 10 + i, _edit('none$i', 'x'));
    }
    final states = [
      for (var i = 0; i < 80; i++) (await row('s$i')).controlState,
    ];
    expect(states.take(16), everyElement(StoredControlState.dropped));
    expect(states.skip(16), everyElement(StoredControlState.waiting));
    expect((await row('quiet')).controlState, StoredControlState.waiting);
    expect((await row('other', 'c2')).controlState, StoredControlState.waiting);

    // Five devices fill the chat: 256 in all, the quiet one untouched.
    for (var d = 2; d <= 5; d++) {
      for (var i = 0; i < 64; i++) {
        await arrive('d$d-$i', 1000 * d + i, _edit('n$d$i', 'x'), device: d);
      }
    }
    final all = await vault.messages('c1', limit: 1000, includeControl: true);
    expect(
      all.where((r) => r.controlState == StoredControlState.waiting),
      hasLength(kMaxWaitingControlsPerConversation),
    );
    expect((await row('quiet')).controlState, StoredControlState.waiting);
  });

  test('a waiting control ends 30 days after it was sent', () async {
    await arrive('e', 5, _edit('m', 'x'));
    expect(
      (await row('e')).pendingUntilMicros,
      5 * _second + const Duration(days: 30).inMicroseconds,
    );
  });

  test('the text of an edit goes when its message does: the timer, delete for '
      'everyone, delete for me', () async {
    for (final way in ['timer', 'everyone', 'me']) {
      await arrive('$way-m', 1, _text('first', ttl: 60));
      await arrive('$way-e', 2, _edit('$way-m', 'SECRET'));
      expect((await row('$way-e')).expiresAtMicros, 61 * _second);
      switch (way) {
        case 'timer':
          final due = await vault.expiredMessages(61 * _second);
          expect(
            due.map((d) => d.messageId),
            unorderedEquals(['timer-m', 'timer-e']),
          );
          await vault.transaction((tx) async {
            for (final d in due) {
              await tx.expireMessage(d.conversationId, d.messageId);
            }
          });
        case 'everyone':
          await arrive('$way-d', 3, _delete('$way-m'));
        case 'me':
          await vault.transaction(
            (tx) => tx.deleteMessageForMe('c1', '$way-m'),
          );
      }
      for (final id in ['$way-m', '$way-e']) {
        expect((await row(id)).content, isNull, reason: id);
        expect((await row(id)).originalContent, isNull, reason: id);
      }
    }
  });

  test('the newest timer change wins, whatever order they arrive in', () async {
    Future<int> timer(String c) async =>
        (await vault.conversation(c))!.sync.disappearingTtlSeconds;
    await arrive('t1', 10, _timer(3600));
    await arrive('t3', 30, _timer(60), mine: true);
    await arrive('t2', 20, _timer(0));
    expect(await timer('c1'), 60);
    await arrive('t4', 40, _timer(0));
    expect(await timer('c1'), 0);
    // Same time: the larger id.
    await arrive('b', 10, _timer(60), conversation: 'c2');
    await arrive('a', 10, _timer(3600), conversation: 'c2');
    expect(await timer('c2'), 60);
    // Every change keeps its line in the thread.
    expect(await vault.messages('c1'), hasLength(4));
  });

  test('a control of a type this build does not know is remembered without '
      'content; unknown content is kept to be shown later', () async {
    pb.MessageContent typed(int type) => pb.MessageContent.fromBuffer([
      ...pb.MessageContent(
        text: 'new',
        reportKey: _key,
        ttlSeconds: Int64(60),
      ).writeToBuffer(),
      0x48,
      type,
    ]);
    await arrive('control', 1, typed(120));
    await arrive('content', 2, typed(63));
    expect((await row('control')).content, isNull);
    expect(
      (await row('control')).controlKind,
      StoredMessageControlKind.unknown,
    );
    expect((await row('content')).content, typed(63).writeToBuffer());
    expect((await row('content')).expiresAtMicros, 62 * _second);
    expect((await vault.messages('c1')).map((m) => m.messageId), ['content']);
  });

  test('a timer or media of the message survives an edit', () async {
    final original = _text('first', ttl: 60)
      ..schemaVersion = 2
      ..expiresAtUnixMs = Int64(99000);
    await arrive('m', 1, original);
    await arrive('e', 2, _edit('m', 'second'));
    final now = pb.MessageContent.fromBuffer((await row('m')).content!);
    expect(now, original.deepCopy()..text = 'second');
    expect((await row('m')).expiresAtMicros, 99 * _second);
    // A photo's caption can be taken away.
    await arrive('e2', 3, _edit('m', ''));
    expect(await shown('m'), '');
  });
}
