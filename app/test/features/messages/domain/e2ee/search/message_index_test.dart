import 'dart:typed_data';

import 'package:dzeroth/core/vault/secure_vault.dart';
import 'package:dzeroth/core/vault/vault_session.dart';
import 'package:dzeroth/features/messages/domain/e2ee/search/message_index.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sender/message_content_codec.dart';
import 'package:dzeroth/features/messages/domain/voice_transcript.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../support/fakes/fake_vault_cipher.dart';
import '../../../../../support/rigs/vault_session_rig.dart';

/// Counts what is opens.
class _CountingCipher extends FakeVaultCipher {
  int opens = 0;

  @override
  Future<Uint8List> open(String table, String rowKey, Uint8List sealed) {
    opens++;
    return super.open(table, rowKey, sealed);
  }
}

void main() {
  late VaultSession session;
  late _CountingCipher cipher;
  late MessageIndex index;
  final key = Uint8List(32);

  setUp(() async {
    cipher = _CountingCipher();
    (session, _) = await openVaultSession(cipher: cipher);
    index = MessageIndex(session);
  });
  tearDown(() async {
    index.release();
    await session.close();
  });

  Future<void> write(Future<void> Function(VaultTx tx) body) =>
      session.runWrite((v) => v.transaction(body));
  StoredMessage message(String c, int n, String text) => StoredMessage(
    conversationId: c,
    messageId: 'm$n',
    createdAtMicros: n,
    mine: false,
    state: StoredMessageState.visible,
    generation: 1,
    epoch: 1,
    content: encodeMessageContent(text: text, reportKey: key),
  );
  Future<List<String>> find(
    String query, {
    List<String> inChats = const ['a', 'b'],
    int limit = 100,
  }) => index.find(
    inChats,
    query,
    limit: limit,
    hitOf: (m, said) => MessageIndex.textOf(m, said) == null
        ? null
        : '${m.conversationId}/${m.messageId}',
  );

  test(
    'any part of a word, in any script, newest first over all chats',
    () async {
      await write((tx) async {
        await tx.putMessage(message('a', 1, 'Unbelievable'));
        await tx.putMessage(message('b', 2, 'BELIEVE me'));
        await tx.putMessage(message('a', 3, 'พรุ่งนี้เจอกันนะ'));
        await tx.putMessage(message('b', 4, '明天在河边见'));
        await tx.putMessage(message('c', 5, 'believe'));
      });
      expect(await find('believ'), ['b/m2', 'a/m1']);
      expect(await find('เจอกัน'), ['a/m3']);
      expect(await find('河边'), ['b/m4']);
      expect(await find('believ', limit: 1), ['b/m2']);
      expect(await find('believ', inChats: ['a']), ['a/m1']);
      expect(await find('  '), isEmpty);
      expect(await find('nowhere'), isEmpty);
    },
  );

  test('what came, changed or went since the last search', () async {
    await write((tx) async {
      for (var i = 0; i < 10; i++) {
        await tx.putMessage(message('a', i, 'river $i'));
      }
    });
    expect(await find('river'), hasLength(10));
    await write((tx) async {
      await tx.putMessage(message('a', 11, 'river 11'));
      await tx.putMessage(message('a', 3, 'mountain'));
      await tx.expireMessage('a', 'm4');
      await tx.deleteMessageForMe('a', 'm5');
    });
    expect(await find('river'), [
      for (final n in [11, 9, 8, 7, 6, 2, 1, 0]) 'a/m$n',
    ]);
    expect(await find('mountain'), ['a/m3']);
    await write((tx) => tx.deleteConversation('a'));
    expect(await find('river'), isEmpty);
  });

  test('a message that no longer counts makes room for an older one', () async {
    await write((tx) async {
      for (var i = 0; i < 6; i++) {
        await tx.putMessage(message('a', i, 'river'));
      }
    });
    final hits = await index.find(
      ['a'],
      'river',
      limit: 2,
      hitOf: (m, _) => m.createdAtMicros > 2 ? null : m.messageId,
    );
    expect(hits, ['m2', 'm1']);
  });

  test('a voice message is found by what is said in it', () async {
    Uint8List said(String text) => VoiceTranscript(
      languageCode: 'hi',
      words: [
        for (final (i, word) in text.split(' ').indexed)
          (text: word, startMs: i * 300, endMs: i * 300 + 200, join: false),
      ],
    ).encode();
    Future<void> keep(int n, String text) => write(
      (tx) =>
          tx.putTranscript('a', 'm$n', payload: said(text), storedAtMicros: 1),
    );
    await write((tx) async {
      await tx.putMessage(message('a', 1, ''));
      await tx.putMessage(message('a', 2, 'typed'));
    });
    expect(await find('नदी'), isEmpty);
    await keep(1, 'कल नदी पर');
    expect(await find('नदी'), ['a/m1']);
    expect(await find('नदी पर'), ['a/m1']);
    await keep(1, 'kal nadi par');
    expect(await find('नदी'), isEmpty, reason: 'written again in another way');
    expect(await find('NADI'), ['a/m1']);
    await write((tx) => tx.expireMessage('a', 'm1'));
    expect(await find('nadi'), isEmpty);
    expect(await find('typed'), ['a/m2']);
  });

  test('without a vault it fails, for the caller to say', () async {
    await session.close();
    await expectLater(find('river'), throwsStateError);
  });

  test('20,000 messages: the second search opens each block at most once, a '
      'handful of messages, and is quick', () async {
    const all = 20000;
    const words = ['see', 'you', 'at', 'the', 'river', 'tomorrow', 'evening'];
    for (var from = 0; from < all; from += 1000) {
      await write((tx) async {
        for (var i = from; i < from + 1000; i++) {
          final text = [
            for (var w = 0; w < 9; w++) words[(i * 7 + w * w) % words.length],
            if (i % 4000 == 17) 'rendezvous',
          ].join(' ');
          await tx.putMessage(message('chat${i % 40}', i, text));
        }
      });
    }
    final chats = [for (var c = 0; c < 40; c++) 'chat$c'];
    await index.catchUp(hurry: true);
    cipher.opens = 0;
    final watch = Stopwatch()..start();
    expect(await find('ndezvo', inChats: chats), hasLength(5));
    watch.stop();
    // 40 chats of 500 messages are 120 blocks; reading them all would open
    // 20,000 rows of two or three sealed values.
    expect(cipher.opens, lessThan(150));
    cipher.opens = 0;
    expect(await find('rendez', inChats: chats), hasLength(5));
    expect(cipher.opens, lessThan(20));
    // Seconds on the slowest machine would still pass; what it took is printed.
    expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
    // ignore: avoid_print
    print(
      'a search over 20,000 messages, blocks not yet open: ${watch.elapsedMilliseconds} ms',
    );
  });
}
