import 'dart:convert';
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

// What was said in a voice message, written down on this device: sealed like
// the message, found by the search, and never here longer than the message.

Uint8List _b(String s) => Uint8List.fromList(utf8.encode(s));

StoredMessage _message(String id, {String text = '', int at = 1000}) =>
    StoredMessage(
      conversationId: 'c1',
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
    dir = Directory.systemTemp.createTempSync('vault_transcripts');
    file = File('${dir.path}/vault.sqlite');
    vault = await open();
  });
  tearDown(() async {
    await vault.close();
    dir.deleteSync(recursive: true);
  });

  Future<T> tx<T>(Future<T> Function(VaultTx tx) body) =>
      vault.transaction(body);
  Future<bool> put(String id, String said) => tx(
    (tx) => tx.putTranscript('c1', id, payload: _b(said), storedAtMicros: 7),
  );
  Future<String?> said(String id) async =>
      switch ((await vault.transcripts('c1', [id]))[id]) {
        final bytes? => utf8.decode(bytes),
        null => null,
      };
  Future<void> plain(String sql) async {
    final db = raw.sqlite3.open(file.path);
    try {
      db.execute(sql);
    } finally {
      db.close();
    }
  }

  List<raw.Row> rows(String sql) {
    final db = raw.sqlite3.open(file.path);
    try {
      return db.select(sql).toList();
    } finally {
      db.close();
    }
  }

  /// Texts as the search finds them.
  Future<Map<String, String>> index() async {
    while (await tx(
          (tx) => tx.indexMessages(
            'c1',
            textOf: (m, transcript) => [
              utf8.decode(m.content!),
              if (transcript != null) utf8.decode(transcript),
            ].where((t) => t.isNotEmpty).join('\n'),
          ),
        ) >
        0) {}
    return {
      for (final b in await vault.searchBlocks('c1'))
        for (final e in await vault.searchBlock('c1', b)) e.messageId: e.text,
    };
  }

  test('it is kept sealed, and read back', () async {
    await tx((tx) => tx.putMessage(_message('m1')));
    expect(await put('m1', 'PLAIN namaste'), isTrue);
    expect(await said('m1'), 'PLAIN namaste');
    expect(await vault.transcripts('c1', ['m1', 'other']), hasLength(1));
    expect(await vault.transcripts('c2', ['m1']), isEmpty);
    final sealed = rows('SELECT payload FROM vault_transcripts').single;
    expect(
      latin1.decode(sealed['payload'] as List<int>),
      isNot(contains('namaste')),
    );
  });

  test('a second one takes the place of the first', () async {
    await tx((tx) => tx.putMessage(_message('m1')));
    await put('m1', 'first');
    await put('m1', 'second');
    expect(await said('m1'), 'second');
    expect(rows('SELECT 1 FROM vault_transcripts'), hasLength(1));
  });

  test('one that arrives after its message is gone is not kept', () async {
    expect(await put('never', 'x'), isFalse);
    await tx((tx) => tx.putMessage(_message('m1')));
    // It expired while the engine was still at work.
    await plain("UPDATE vault_messages SET content = NULL");
    expect(await put('m1', 'x'), isFalse);
    expect(rows('SELECT 1 FROM vault_transcripts'), isEmpty);
  });

  test('it goes with its message, whoever takes that away', () async {
    for (final sql in [
      "UPDATE vault_messages SET content = NULL WHERE message_id = 'm1'",
      "DELETE FROM vault_messages WHERE message_id = 'm1'",
    ]) {
      await tx((tx) async {
        await tx.putMessage(_message('m1'));
        await tx.putMessage(_message('m2', at: 2000));
      });
      await put('m1', 'one');
      await put('m2', 'two');
      await plain(sql); // an older app knows nothing of transcripts
      expect(await said('m1'), isNull, reason: sql);
      expect(await said('m2'), 'two', reason: sql);
      await tx((tx) => tx.deleteConversation('c1'));
      expect(await said('m2'), isNull);
    }
  });

  test(
    'a voice message the search passed over is found by what is said',
    () async {
      await tx((tx) async {
        await tx.putMessage(_message('voice'));
        await tx.putMessage(_message('text', text: 'Hello', at: 2000));
      });
      expect(await index(), {'text': 'hello'});
      await put('voice', 'Namaste Asha');
      expect(await index(), {'text': 'hello', 'voice': 'namaste asha'});
    },
  );

  test('written again in another language, the old words are gone, and no '
      'message of the block is lost', () async {
    await tx((tx) async {
      for (var i = 0; i < 3; i++) {
        await tx.putMessage(_message('t$i', text: 'Text $i', at: 1000 + i));
      }
      await tx.putMessage(_message('voice', at: 2000));
    });
    await put('voice', 'wrong words');
    expect(await index(), hasLength(4));
    final before = await vault.searchBlocks('c1');
    await put('voice', 'right words');
    expect(await vault.searchBlocks('c1'), isEmpty, reason: 'was $before');
    expect(await index(), {
      't0': 'text 0',
      't1': 'text 1',
      't2': 'text 2',
      'voice': 'right words',
    });
  });

  test('with the same words, the search needs not look at it again', () async {
    await tx((tx) => tx.putMessage(_message('voice')));
    await put('voice', 'namaste');
    await index();
    final before = await vault.searchBlocks('c1');
    final kept = await tx(
      (tx) => tx.putTranscript(
        'c1',
        'voice',
        payload: _b('namaste and its translation'),
        storedAtMicros: 8,
        sameWords: true,
      ),
    );
    expect(kept, isTrue);
    expect(await said('voice'), 'namaste and its translation');
    expect(before, isNotEmpty);
    expect(await vault.searchBlocks('c1'), before);
  });

  test(
    'the longest transcript fits into a block that is almost full',
    () async {
      final long = 'न' * 40000;
      await tx((tx) async {
        for (var i = 0; i < 16; i++) {
          await tx.putMessage(_message('t$i', text: 'x' * 4095, at: 9000 - i));
        }
        await tx.putMessage(_message('voice', at: 1));
      });
      await put('voice', long);
      expect((await index())['voice'], long);
    },
  );

  test('an older app that wrote into the file since is put right', () async {
    await tx((tx) => tx.putMessage(_message('voice')));
    await put('voice', 'namaste');
    await vault.close();
    // A version 6 app looked at the message, found no text, and set the
    // version back to its own.
    await plain('UPDATE vault_messages SET search_block = 0');
    await plain('PRAGMA user_version = 6');
    vault = await open();
    expect(await index(), {'voice': 'namaste'});
    expect(await said('voice'), 'namaste');
  });

  test('a vault from before has room for them, and loses nothing', () async {
    await tx((tx) => tx.putMessage(_message('m1', text: 'kept')));
    await vault.close();
    await plain('DROP TABLE vault_transcripts');
    await plain('PRAGMA user_version = 6');
    vault = await open();
    expect(await put('m1', 'said'), isTrue);
    expect(utf8.decode((await vault.message('c1', 'm1'))!.content!), 'kept');
    await plain('DELETE FROM vault_messages');
    expect(await said('m1'), isNull, reason: 'the triggers are there too');
  });

  test('a wipe takes them', () async {
    await tx((tx) => tx.putMessage(_message('m1')));
    await put('m1', 'said');
    await vault.close();
    final db = VaultDatabase(NativeDatabase(file));
    await db.deleteAllRows();
    await db.close();
    expect(rows('SELECT 1 FROM vault_transcripts'), isEmpty);
    vault = await open();
  });
}
