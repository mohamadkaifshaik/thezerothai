import 'package:dzeroth/core/speech/speech_languages.dart';
import 'package:dzeroth/core/vault/secure_vault.dart';
import 'package:dzeroth/core/vault/vault_session.dart';
import 'package:dzeroth/features/messages/data/vault_transcript_store.dart';
import 'package:dzeroth/features/messages/domain/chat_images.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sender/message_content_codec.dart';
import 'package:dzeroth/features/messages/domain/voice_transcript.dart';
import 'package:dzeroth/features/messages/groups/data/vault_group_state_store.dart'
    show groupVaultId;
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/rigs/vault_session_rig.dart';

/// Fails inside the write, as a full disk does.
class _Full extends VoiceTranscript {
  const _Full() : super(languageCode: 'pa', words: const []);

  @override
  Uint8List encode() => throw StateError('full');
}

void main() {
  late VaultSession session;
  late VaultTranscriptStore store;
  const chat = ChatScope.conversation('c1');
  const group = ChatScope.group('g1');
  const said = VoiceTranscript(
    languageCode: 'pa',
    words: [(text: 'ਸਤ', startMs: 0, endMs: 200, join: false)],
  );

  setUp(() async {
    (session, _) = await openVaultSession();
    store = VaultTranscriptStore(session);
  });
  tearDown(() => session.close());

  Future<void> message(String vaultId, String id) => session.runWrite(
    (v) => v.transaction(
      (tx) => tx.putMessage(
        StoredMessage(
          conversationId: vaultId,
          messageId: id,
          createdAtMicros: 1,
          mine: false,
          state: StoredMessageState.visible,
          generation: 1,
          epoch: 1,
          content: encodeMessageContent(text: '', reportKey: Uint8List(32)),
        ),
      ),
    ),
  );

  test('kept per message, in chats of two and in groups', () async {
    await message('c1', 'm1');
    await message(groupVaultId('g1'), 'm1');
    expect(await store.read(chat, 'm1'), isNull);
    expect(await store.keep(chat, 'm1', said), isTrue);
    expect((await store.read(chat, 'm1'))!.text, 'ਸਤ');
    expect(await store.read(group, 'm1'), isNull);
    expect(await store.keep(group, 'm1', said), isTrue);
    expect((await store.read(group, 'm1'))!.languageCode, 'pa');
  });

  test('a message that is gone keeps nothing', () async {
    expect(await store.keep(chat, 'gone', said), isFalse);
    expect(await store.read(chat, 'gone'), isNull);
  });

  test('a write that fails is an error, not a message that is gone', () async {
    await message('c1', 'm1');
    await expectLater(store.keep(chat, 'm1', const _Full()), throwsStateError);
  });

  test('a chat remembers its language, each its own', () async {
    expect(await store.chatLanguage(chat), isNull);
    await store.setChatLanguage(chat, speechLanguageOf('pa')!);
    await store.setChatLanguage(group, speechLanguageOf('or')!);
    expect((await store.chatLanguage(chat))!.code, 'pa');
    expect((await store.chatLanguage(group))!.code, 'or');
  });

  test('with the vault closed there is nothing, and no error', () async {
    await session.close();
    expect(await store.read(chat, 'm1'), isNull);
    expect(await store.keep(chat, 'm1', said), isFalse);
    expect(await store.chatLanguage(chat), isNull);
    await store.setChatLanguage(chat, speechLanguageOf('pa')!);
  });

  Future<void> translated(VoiceTranscript of, [String text = 'Hello']) =>
      store.keepTranslation(chat, 'm1', of: of, target: 'en', texts: [text]);

  test('a translation is kept with the words it was made of', () async {
    await message('c1', 'm1');
    await store.keep(chat, 'm1', said);
    await translated(said);
    final back = (await store.read(chat, 'm1'))!;
    expect(back.translations['en'], ['Hello']);
    expect(back.text, 'ਸਤ');
  });

  test('a translation of other words, or of none, is not', () async {
    await message('c1', 'm1');
    await translated(said);
    expect(await store.read(chat, 'm1'), isNull);
    await store.keep(
      chat,
      'm1',
      const VoiceTranscript(
        languageCode: 'hi',
        words: [(text: 'सत', startMs: 0, endMs: 200, join: false)],
      ),
    );
    await translated(said);
    expect((await store.read(chat, 'm1'))!.translations, isEmpty);
  });

  test('a translation goes when the message is written down again', () async {
    await message('c1', 'm1');
    await store.keep(chat, 'm1', said);
    await translated(said);
    await store.keep(chat, 'm1', said);
    expect((await store.read(chat, 'm1'))!.translations, isEmpty);
  });

  test(
    'a translation that cannot be kept is no error: it is made again',
    () async {
      await session.close();
      await translated(said);
    },
  );
}
