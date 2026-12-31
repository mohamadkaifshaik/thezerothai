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

// The sealed search blocks (messages plan P2.4): a copy of the text that goes
// in the same write as any message in it changes.

Uint8List _b(String s) => Uint8List.fromList(s.codeUnits);

StoredMessage _message(String id, String text, {int at = 1, String c = 'c1'}) =>
    StoredMessage(
      conversationId: c,
      messageId: id,
      createdAtMicros: at,
      mine: false,
      state: StoredMessageState.visible,
      generation: 1,
      epoch: 1,
      content: _b(text),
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
    dir = Directory.systemTemp.createTempSync('vault_search');
    file = File('${dir.path}/vault.sqlite');
    vault = await open();
  });
  tearDown(() async {
    await vault.close();
    dir.deleteSync(recursive: true);
  });

  Future<T> tx<T>(Future<T> Function(VaultTx tx) body) =>
      vault.transaction(body);
  Future<int> index(String c, {int limit = 200}) => tx(
    (tx) => tx.indexMessages(
      c,
      limit: limit,
      textOf: (m, _) => String.fromCharCodes(m.content!),
    ),
  );

  /// Message ids per block.
  Future<List<Set<String>>> blocks(String c) async => [
    for (final b in await vault.searchBlocks(c))
      {for (final e in await vault.searchBlock(c, b)) e.messageId},
  ];

  test('new messages go into blocks, newest first, lower-cased; what has no '
      'text is looked at once', () async {
    await tx((tx) async {
      for (var i = 1; i <= 5; i++) {
        await tx.putMessage(_message('m$i', i == 3 ? ' ' : 'Text $i', at: i));
      }
      await tx.putMessage(_message('x', 'other', c: 'c2'));
      await tx.putMessage(
        StoredMessage(
          conversationId: 'c1',
          messageId: 'reaction',
          createdAtMicros: 9,
          mine: false,
          state: StoredMessageState.visible,
          generation: 1,
          epoch: 1,
          content: _b('like'),
          controlKind: StoredMessageControlKind.reaction,
        ),
      );
    });
    expect((await vault.conversationsToIndex()).toSet(), {'c1', 'c2'});
    expect(await index('c1', limit: 3), 3);
    expect(await blocks('c1'), [
      {'m5', 'm4'},
    ]);
    expect(await index('c1'), 2);
    expect(await index('c1'), 0);
    expect(await blocks('c1'), [
      {'m5', 'm4'},
      {'m2', 'm1'},
    ]);
    expect(await vault.conversationsToIndex(), ['c2']);
    final first = (await vault.searchBlocks('c1')).first;
    final entry = (await vault.searchBlock('c1', first)).first;
    expect((entry.text, entry.createdAtMicros), ('text 5', 5));
    // Not through another conversation.
    expect(await vault.searchBlock('c2', first), isEmpty);
  });

  test('an edit, a delete, an expiry and a cleared chat take the block in the '
      'same write; the others come back in a new one', () async {
    final ways = <String, Future<void> Function(VaultTx tx)>{
      'edited': (tx) => tx.putMessage(_message('m2', 'new words', at: 2)),
      'expired': (tx) => tx.expireMessage('c1', 'm2'),
      'deleted for me': (tx) => tx.deleteMessageForMe('c1', 'm2'),
      'deleted for everyone': (tx) =>
          tx.setMessageState('c1', 'm2', StoredMessageState.removed),
      'history cleared': (tx) =>
          tx.deleteConversation('c1', upToCreatedAtMicros: 2),
    };
    for (final MapEntry(key: name, value: change) in ways.entries) {
      await tx((tx) async {
        await tx.deleteConversation('c1');
        for (var i = 1; i <= 3; i++) {
          await tx.putMessage(_message('m$i', 'secret $i', at: i));
        }
        await tx.putMessage(_message('y', 'other', c: 'c2'));
      });
      await index('c1');
      await index('c2');
      final before = (await vault.searchBlocks('c1')).single;
      // Half a write is no write.
      await expectLater(
        tx((tx) async {
          await change(tx);
          throw StateError('no');
        }),
        throwsStateError,
      );
      expect(await vault.searchBlocks('c1'), [before], reason: name);
      await tx(change);
      expect(await vault.searchBlocks('c1'), isEmpty, reason: name);
      expect(await blocks('c2'), hasLength(1), reason: name);
      await index('c1');
      final after = await vault.searchBlocks('c1');
      expect(after.single, greaterThan(before), reason: name);
      final texts = [
        for (final e in await vault.searchBlock('c1', after.single)) e.text,
      ];
      expect(texts, isNot(contains('secret 2')), reason: name);
      expect(texts, contains('secret 3'), reason: name);
      expect(texts.contains('new words'), name == 'edited', reason: name);
    }
  });

  test('a delivery mark changes nothing', () async {
    await tx((tx) => tx.putMessage(_message('m1', 'a')));
    await index('c1');
    final before = await vault.searchBlocks('c1');
    await tx((tx) => tx.advanceDeliveryState('c1', 'm1', deliveryState: 2));
    expect(await vault.searchBlocks('c1'), before);
  });

  test('the file holds no word, and shows no length: blocks are whole '
      'KiB', () async {
    await tx((tx) => tx.putMessage(_message('m1', 'Rendezvous')));
    await index('c1');
    await vault.close();
    final bytes = String.fromCharCodes(file.readAsBytesSync());
    expect(bytes, isNot(contains('endezvous')));
    final db = raw.sqlite3.open(file.path);
    final one = db.select('SELECT length(entries) AS n FROM vault_search');
    db.close();
    vault = await open();
    await tx((tx) => tx.putMessage(_message('m2', 'x' * 300, at: 2)));
    await index('c1');
    await vault.close();
    final again = raw.sqlite3.open(file.path);
    final both = again.select('SELECT length(entries) AS n FROM vault_search');
    again.close();
    expect(both.map((r) => r['n']).toSet(), {one.single['n']});
    vault = await open();
  });

  test('long messages are split over blocks', () async {
    await tx((tx) async {
      for (var i = 0; i < 40; i++) {
        await tx.putMessage(_message('m$i', 'word ' * 800, at: i));
      }
    });
    var seen = 0;
    while (true) {
      final n = await index('c1');
      if (n == 0) break;
      seen += n;
    }
    expect(seen, 40);
    expect((await blocks('c1')).map((b) => b.length), [17, 17, 6]);
  });

  test('an older app that opens the file and deletes a message takes the '
      'block too', () async {
    await tx((tx) async {
      await tx.putMessage(_message('m1', 'a'));
      await tx.putMessage(_message('m2', 'b', at: 2));
    });
    await index('c1');
    await vault.close();
    final old = raw.sqlite3.open(file.path)
      ..execute('PRAGMA user_version = 4')
      ..execute(
        "UPDATE vault_messages SET content = NULL, state = 'removed' "
        "WHERE message_id = 'm1'",
      );
    expect(old.select('SELECT * FROM vault_search'), isEmpty);
    old.close();
    vault = await open();
    expect(await vault.conversationsToIndex(), ['c1']);
    expect(await index('c1'), 1);
  });
}
