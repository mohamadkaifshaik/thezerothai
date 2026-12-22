import 'dart:io';

import 'package:drift/drift.dart' show Uint8List;
import 'package:drift/native.dart';
import 'package:dzeroth/core/vault/db/vault_database.dart';
import 'package:dzeroth/core/vault/secure_vault.dart';
import 'package:flutter_test/flutter_test.dart';
// The file as plain SQLite sees it, not through the code under test; the
// package is drift's own.
// ignore: depend_on_referenced_packages
import 'package:sqlite3/sqlite3.dart' as raw;

import '../../../support/fakes/fake_vault_cipher.dart';

// The encrypted files of messages (messages plan P2.1): a file is here only as
// long as the content of its message, whatever takes that content away.

Uint8List _b(String s) => Uint8List.fromList(s.codeUnits);

StoredMessage _message(String id, {int at = 1000, String c = 'c1'}) =>
    StoredMessage(
      conversationId: c,
      messageId: id,
      createdAtMicros: at,
      mine: false,
      state: StoredMessageState.visible,
      generation: 1,
      epoch: 1,
      content: _b('content of $id'),
      expiresAtMicros: 5000,
    );

StoredMediaSend _send(String id, {int at = 1000, String c = 'c1'}) =>
    StoredMediaSend(
      localId: id,
      conversationId: c,
      createdAtMicros: at,
      content: _b('caption of $id'),
    );

OutboxItem _outbox(String key, String localId, {String? expected}) =>
    OutboxItem(
      idempotencyKey: key,
      localId: localId,
      expectedMessageId: expected ?? 'message-$key',
      conversationId: 'c1',
      generation: 0,
      epoch: 0,
      ciphertext: Uint8List(0),
      reportCommitment: Uint8List(0),
      content: _b('content'),
      createdAtMicros: 2000,
      stage: OutboxStage.plain,
    );

void main() {
  late Directory dir;
  late File file;
  late SecureVault vault;

  Future<SecureVault> open() => openVaultOnDatabase(
    VaultDatabase(NativeDatabase(file)),
    uid: 'user-1',
    cipher: FakeVaultCipher(),
  );

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('vault_media');
    file = File('${dir.path}/vault.sqlite');
    vault = await open();
  });
  tearDown(() async {
    await vault.close();
    dir.deleteSync(recursive: true);
  });

  Future<T> tx<T>(Future<T> Function(VaultTx tx) body) =>
      vault.transaction(body);
  Future<bool> put(
    String message, {
    String? object,
    int part = 0,
    int at = 1000,
    String c = 'c1',
    int size = 8,
  }) => tx(
    (tx) => tx.putMediaPart(
      c,
      message,
      object ?? 'c/$c/$message',
      part: part,
      bytes: Uint8List(size),
      storedAtMicros: at,
    ),
  );
  Future<bool> has(String object, [int part = 0]) async =>
      await vault.mediaPart(object, part) != null;

  test('every way a message loses its content takes its file, in every part; '
      "another message's stays", () async {
    final ways = <String, Future<void> Function(VaultTx tx)>{
      'expired': (tx) => tx.expireMessage('c1', 'm1'),
      'deleted for me': (tx) => tx.deleteMessageForMe('c1', 'm1'),
      'deleted for everyone': (tx) =>
          tx.setMessageState('c1', 'm1', StoredMessageState.removed),
      'history cleared': (tx) =>
          tx.deleteConversation('c1', upToCreatedAtMicros: 1000),
      'chat deleted': (tx) => tx.deleteConversation('c1'),
    };
    for (final MapEntry(key: name, value: take) in ways.entries) {
      await tx((tx) async {
        await tx.putMessage(_message('m1'));
        await tx.putMessage(_message('m1', c: 'c2'));
      });
      expect(await put('m1'), isTrue);
      expect(await put('m1', part: 1), isTrue);
      expect(await put('m1', c: 'c2'), isTrue);
      await tx(take);
      expect(await has('c/c1/m1'), isFalse, reason: name);
      expect(await has('c/c1/m1', 1), isFalse, reason: name);
      expect(await has('c/c2/m1'), isTrue, reason: name);
      // A download that ends after that keeps nothing.
      expect(await put('m1'), isFalse, reason: name);
      expect(await has('c/c1/m1'), isFalse, reason: name);
      await tx((tx) => tx.deleteConversation('c1'));
    }
  });

  test('an edit and a delivery mark keep the file', () async {
    await tx((tx) => tx.putMessage(_message('m1')));
    await put('m1');
    await tx((tx) async {
      await tx.putMessage(_message('m1'));
      await tx.advanceDeliveryState('c1', 'm1', deliveryState: 2);
    });
    expect(await has('c/c1/m1'), isTrue);
  });

  test('a file to send comes back after a restart, sealed; the write that '
      'queues its message ends the send and gives the file to the message, '
      'under every key it gets', () async {
    await tx((tx) => tx.putMediaSend(_send('l1'), [_b('bytes')]));
    await tx((tx) => tx.putMediaSend(_send('l0', at: 1), [_b('older')]));
    await vault.close();
    expect(
      String.fromCharCodes(file.readAsBytesSync()),
      isNot(contains('caption of l1')),
    );
    vault = await open();
    final sends = await vault.mediaSends();
    expect(sends.map((s) => s.localId), ['l0', 'l1']);
    expect(sends.last.content, _b('caption of l1'));
    expect(await vault.mediaPart('l1', 0), _b('bytes'));

    await tx((tx) => tx.nameMediaSend('l1', 'c/c1/obj', _b('named')));
    expect((await vault.mediaSends()).last.content, _b('named'));
    expect(await has('l1'), isFalse);

    await tx((tx) => tx.putOutbox(_outbox('k1', 'l1')));
    expect((await vault.mediaSends()).map((s) => s.localId), ['l0']);
    expect(await has('c/c1/obj'), isTrue);
    // Encrypted again under another key: another message id.
    await tx((tx) async {
      await tx.deleteOutbox('k1');
      await tx.putOutbox(_outbox('k2', 'l1'));
    });
    await tx((tx) async {
      await tx.putMessage(_message('message-k2'));
      await tx.deleteOutbox('k2');
    });
    await tx((tx) => tx.sweepMedia(maxBytes: 1 << 20));
    expect(await vault.mediaPart('c/c1/obj', 0), _b('bytes'));
    await tx((tx) => tx.expireMessage('c1', 'message-k2'));
    expect(await has('c/c1/obj'), isFalse);
  });

  test('giving a send up takes its file, not one that is a message by now; '
      'so does deleting the chat', () async {
    await tx((tx) async {
      await tx.putMediaSend(_send('l1'), [_b('1')]);
      await tx.putMediaSend(_send('l2'), [_b('2')]);
      await tx.putMediaSend(_send('l3', c: 'c2'), [_b('3')]);
      await tx.putMediaSend(_send('l4', c: 'c2', at: 9000), [_b('4')]);
      await tx.putOutbox(_outbox('k2', 'l2'));
      await tx.deleteMediaSend('l1');
      await tx.deleteMediaSend('l2');
    });
    expect((await has('l1'), await has('l2')), (false, true));
    await tx((tx) => tx.deleteConversation('c2', upToCreatedAtMicros: 8000));
    expect((await has('l3'), await has('l4')), (false, true));
    await tx((tx) => tx.deleteConversation('c2'));
    expect(await has('l4'), isFalse);
    expect(await vault.mediaSends(), isEmpty);
    // A name for a send that is gone changes nothing.
    await tx((tx) => tx.nameMediaSend('l2', 'c/c1/x', _b('')));
    expect(await has('l2'), isTrue);
  });

  test('the sweep drops what belongs to nothing, then the oldest over the '
      'limit, never a file still to be sent', () async {
    await tx((tx) async {
      for (final id in ['m1', 'm2', 'm3']) {
        await tx.putMessage(_message(id));
      }
      await tx.putMediaSend(_send('l1', at: 1), [Uint8List(100)]);
      // Its message was refused and deleted: the file has no owner.
      await tx.putMediaSend(_send('l2'), [Uint8List(100)]);
      await tx.putOutbox(_outbox('k2', 'l2'));
      await tx.deleteOutbox('k2');
    });
    await put('m1', at: 1, size: 100);
    await put('m2', at: 3, size: 60);
    await put('m2', at: 3, size: 40, part: 1);
    await put('m3', at: 2, size: 100);
    await tx((tx) => tx.sweepMedia(maxBytes: 200));
    expect(await has('l2'), isFalse);
    expect(await has('l1'), isTrue);
    expect(await has('c/c1/m1'), isFalse);
    expect(await has('c/c1/m2'), isTrue);
    expect(await has('c/c1/m2', 1), isTrue);
    expect(await has('c/c1/m3'), isTrue);
  });

  test('an older app that opens the file deletes a message: its photo goes '
      'too, and this app opens the file again', () async {
    await tx((tx) => tx.putMessage(_message('m1')));
    await put('m1');
    await vault.close();
    final old = raw.sqlite3.open(file.path);
    old
      ..execute('PRAGMA user_version = 3')
      ..execute("UPDATE vault_messages SET content = NULL, state = 'removed'");
    expect(old.select('SELECT * FROM vault_media'), isEmpty);
    old.close();
    vault = await open();
    expect(await has('c/c1/m1'), isFalse);
  });
}
