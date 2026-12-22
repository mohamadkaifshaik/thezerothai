import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:dzeroth/core/vault/db/vault_database.dart';
import 'package:dzeroth/core/vault/secure_vault.dart';
import 'package:dzeroth/core/vault/vault_session.dart';
import 'package:dzeroth/features/messages/data/draft_keeper.dart';
import 'package:dzeroth/features/messages/data/message_outbox.dart';
import 'package:dzeroth/features/messages/domain/e2ee/drafts/vault_drafts.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/rigs/vault_session_rig.dart';

void main() {
  late Directory dir;
  const chat = '0123456789abcdef0123456789abcdef';
  const groupChat = '$kVaultGroupChatPrefix$chat';
  final person = MessageOutbox.draftScope('ada-id');

  setUp(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    dir = await Directory.systemTemp.createTemp('drafts');
  });
  tearDown(() => dir.delete(recursive: true));

  /// One launch of the app over the same vault file.
  Future<(MessageOutbox, DraftKeeper, VaultSession, VaultDatabase)> launch({
    bool ready = true,
  }) async {
    final (session, db) = await openVaultSession(
      db: VaultDatabase.forTesting(
        NativeDatabase(File('${dir.path}/v.sqlite')),
      ),
    );
    final outbox = MessageOutbox();
    final store = DraftKeeper(
      drafts: VaultDrafts(session, isPerson: MessageOutbox.isDraftScope),
      outbox: outbox,
      delay: const Duration(milliseconds: 1),
      onUnexpectedError: (e, _) => fail('$e'),
    );
    if (ready) await store.load();
    return (outbox, store, session, db);
  }

  void type(MessageOutbox o, String scope, String text) =>
      o.save(scope, draft: text, rows: const []);

  Future<List<String>> keys(VaultDatabase db) async => [
    for (final r
        in await db
            .customSelect(
              'SELECT setting_key FROM vault_settings ORDER BY setting_key',
            )
            .get())
      r.read<String>('setting_key'),
  ];

  test('drafts of a chat, a group and a person come back; nothing of them is '
      'readable in the file, and no person is named', () async {
    var (outbox, store, session, db) = await launch();
    type(outbox, chat, 'half a sentence');
    type(outbox, groupChat, 'to all of you');
    type(outbox, person, 'hi Ada');
    await store.flush();
    expect(await keys(db), [
      '$kVaultDraftPrefix$chat',
      '$kVaultDraftPrefix$groupChat',
      kVaultNewDraftsKey,
    ]);
    await session.close();
    final bytes = String.fromCharCodes(
      await File('${dir.path}/v.sqlite').readAsBytes(),
    );
    for (final secret in ['half a sentence', 'to all', 'hi Ada', 'ada-id']) {
      expect(bytes.contains(secret), isFalse, reason: secret);
    }

    (outbox, store, session, db) = await launch();
    expect(outbox.restored.value, 1);
    expect(outbox.draftOf(chat), 'half a sentence');
    expect(outbox.draftOf(groupChat), 'to all of you');
    expect(outbox.draftOf(person), 'hi Ada');

    // Sent, or deleted by hand: nothing is left behind, at once.
    type(outbox, chat, '');
    type(outbox, groupChat, '');
    outbox.drop(person);
    await pumpEventQueue();
    await store.flush();
    expect(await keys(db), isEmpty);
    await session.close();
  });

  test('a "Not sent" row comes back with its key; a send that was on its way '
      'comes back as the draft it was, under the same key', () async {
    var (outbox, store, session, _) = await launch();
    final key = outbox.keyFor(chat, 'was it sent?', create: () => 'key-1');
    outbox.save(
      chat,
      draft: '',
      rows: [
        const OutgoingMessage(
          localId: 'key-0',
          text: 'refused',
          status: OutgoingStatus.failed,
        ),
        OutgoingMessage(
          localId: key,
          text: 'was it sent?',
          status: OutgoingStatus.sending,
        ),
      ],
    );
    await store.flush();
    await session.close();

    (outbox, store, session, _) = await launch();
    final row = outbox.rowsOf(chat).single;
    expect(
      (row.localId, row.text, row.status),
      ('key-0', 'refused', OutgoingStatus.failed),
    );
    expect(outbox.draftOf(chat), 'was it sent?');
    expect(
      outbox.keyFor(chat, 'was it sent?', create: () => 'another'),
      'key-1',
      reason: 'the server answers a repeated key with the message it has',
    );
    await session.close();
  });

  test('text typed before the vault opened wins, and is stored', () async {
    var (outbox, store, session, _) = await launch();
    type(outbox, chat, 'old');
    await store.flush();
    await session.close();

    (outbox, store, session, _) = await launch(ready: false);
    type(outbox, chat, 'new');
    await store.flush();
    expect(
      (await session.vault!.settings(kVaultDraftPrefix)).length,
      1,
      reason: 'not written before the stored ones are read',
    );
    await store.load();
    expect(outbox.draftOf(chat), 'new');
    await session.close();
    (outbox, _, session, _) = await launch();
    expect(outbox.draftOf(chat), 'new');
    await session.close();
  });

  test(
    'sign-out empties the memory and writes nothing over the vault',
    () async {
      var (outbox, store, session, _) = await launch();
      type(outbox, chat, 'mine');
      await store.flush();
      type(outbox, chat, 'mine, and not written yet');
      outbox.clear();
      await store.flush();
      expect(outbox.draftOf(chat), '');
      await session.close();
      (outbox, store, session, _) = await launch();
      expect(outbox.draftOf(chat), 'mine');
      await session.close();
    },
  );

  test('people whose id changed kind are forgotten, chats are kept', () async {
    var (outbox, store, session, db) = await launch();
    type(outbox, chat, 'kept');
    type(outbox, person, 'gone');
    await store.flush();
    await session.close();
    // The change is seen before the vault is open.
    (outbox, store, session, db) = await launch(ready: false);
    outbox.dropDraftThreads();
    await store.load();
    expect(outbox.draftOf(chat), 'kept');
    expect(outbox.draftOf(person), '');
    expect(await keys(db), ['$kVaultDraftPrefix$chat']);
    await session.close();
  });

  test('people without a chat: the newest twenty', () async {
    var (outbox, store, session, _) = await launch();
    for (var i = 0; i < kNewDraftsKept + 3; i++) {
      type(outbox, MessageOutbox.draftScope('p$i'), 'draft $i');
      await store.flush();
    }
    await session.close();
    (outbox, store, session, _) = await launch();
    expect(outbox.draftOf(MessageOutbox.draftScope('p2')), '');
    expect(outbox.draftOf(MessageOutbox.draftScope('p3')), 'draft 3');
    expect(
      outbox.draftOf(MessageOutbox.draftScope('p${kNewDraftsKept + 2}')),
      isNotEmpty,
    );
    await session.close();
  });

  test('a damaged draft is skipped; the others come back', () async {
    var (outbox, store, session, db) = await launch();
    type(outbox, chat, 'one');
    type(outbox, groupChat, 'two');
    await store.flush();
    await db.customStatement(
      "UPDATE vault_settings SET value = x'00' WHERE setting_key = ?",
      ['$kVaultDraftPrefix$chat'],
    );
    await session.close();
    (outbox, _, session, _) = await launch();
    expect(outbox.draftOf(chat), '');
    expect(outbox.draftOf(groupChat), 'two');
    await session.close();
  });
}
