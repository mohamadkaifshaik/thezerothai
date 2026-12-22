import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:dzeroth/core/vault/db/vault_database.dart';
import 'package:dzeroth/core/vault/owner/vault_owner.dart';
import 'package:dzeroth/core/vault/secure_vault.dart';
import 'package:dzeroth/core/vault/vault_session.dart';
import 'package:dzeroth/core/vault/vault_status.dart';
import 'package:flutter_test/flutter_test.dart';
// The file as plain SQLite sees it, not through the code under test; the
// package is drift's own.
// ignore: depend_on_referenced_packages
import 'package:sqlite3/sqlite3.dart' as raw;

import '../../../support/fakes/fake_vault_cipher.dart';
import '../../../support/fakes/fake_vault_world.dart';

// Version 4 of the vault: columns and indexes only, added to a file whose app
// stamp stays at 3, so a version 3 app still opens it. That app sets SQLite's
// `user_version` back to 3, so the step to 4 runs again and must change
// nothing the second time. `fixtures/vault_schema_v3.sql` is the version 3
// DDL, captured by running the unmodified version 3 database class.

const _uid = 'user-1';
const _columns = [
  'target_message_id',
  'control_sender',
  'control_state',
  'pending_until',
  'edit_slot',
  'original_content',
];
const _indexes = [
  'vault_messages_by_target',
  'vault_messages_edit_slot',
  'vault_messages_pending',
  'vault_messages_pending_until',
];

Uint8List _b(String s) => Uint8List.fromList(s.codeUnits);

StoredMessage _message(
  String id,
  int at, {
  String conversation = 'c1',
  String text = 'text',
  int kind = StoredMessageControlKind.none,
  int? expires,
  Uint8List? original,
  bool mine = false,
}) => StoredMessage(
  conversationId: conversation,
  messageId: id,
  createdAtMicros: at,
  mine: mine,
  state: StoredMessageState.visible,
  generation: 1,
  epoch: 1,
  content: _b(text),
  controlKind: kind,
  expiresAtMicros: expires,
  originalContent: original,
);

void main() {
  late Directory dir;
  late File file;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('vault_v4');
    file = File('${dir.path}/vault.sqlite');
  });
  tearDown(() => dir.deleteSync(recursive: true));

  Future<SecureVault> open([File? at]) => openVaultOnDatabase(
    VaultDatabase(NativeDatabase(at ?? file)),
    uid: _uid,
    cipher: FakeVaultCipher(),
  );

  T readRaw<T>(T Function(raw.Database db) read) {
    final db = raw.sqlite3.open(file.path);
    try {
      return read(db);
    } finally {
      db.close();
    }
  }

  int userVersion() => readRaw(
    (db) => db.select('PRAGMA user_version').first.values.first! as int,
  );
  int stamp() => readRaw(
    (db) =>
        db.select('SELECT schema_version FROM vault_meta').first.values.first!
            as int,
  );

  /// Every table, column, index and trigger, as SQLite describes them.
  List<String> schema() => readRaw(
    (db) => [
      for (final t in db.select(
        "SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name",
      ))
        for (final c in db.select("PRAGMA table_info('${t['name']}')"))
          '${t['name']}.${c['name']} ${c['type']} ${c['notnull']} '
              '${c['dflt_value']}',
      for (final i in db.select(
        "SELECT name, sql FROM sqlite_master WHERE type IN ('index', 'trigger') "
        'AND sql IS NOT NULL ORDER BY name',
      ))
        '${i['name']}: ${i['sql']}',
    ],
  );

  /// Every row of every table, sealed bytes included.
  List<String> rows() => readRaw(
    (db) => [
      for (final t in db.select(
        "SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name",
      ))
        for (final r in db.select('SELECT * FROM ${t['name']} ORDER BY rowid'))
          '${t['name']} ${r.values}',
    ],
  );

  /// A file as the version 3 app leaves it, with a message in it.
  Future<void> version3File() async {
    final cipher = FakeVaultCipher();
    Future<Uint8List> seal(String table, String column, List<String> key) =>
        cipher.seal(
          vaultSealLabel(table, column),
          vaultRowKey(key),
          column == 'sentinel'
              ? _b(kVaultSentinel)
              : column == 'from_self'
              ? Uint8List.fromList([0])
              : _b('from version 3'),
        );
    final sentinel = await seal('vault_meta', 'sentinel', [kVaultMetaKey]);
    final content = await seal('vault_messages', 'content', ['c1', 'm1']);
    final fromSelf = await seal('vault_messages', 'from_self', ['c1', 'm1']);
    readRaw((db) {
      db.execute(
        File('test/core/vault/fixtures/vault_schema_v3.sql').readAsStringSync(),
      );
      db.execute('INSERT INTO vault_meta VALUES (?, ?, 3, ?)', [
        kVaultMetaKey,
        _uid,
        sentinel,
      ]);
      db.execute(
        'INSERT INTO vault_messages (conversation_id, message_id, sort_key, '
        'state, generation, epoch, from_self, content, mine) '
        "VALUES ('c1', 'm1', ?, 'visible', 1, 1, ?, ?, 0)",
        [vaultSortKey(1000, 'm1'), fromSelf, content],
      );
    });
  }

  group('the step from 3 to 4', () {
    test('keeps every message, leaves the app stamp at 3 and ends in the '
        'schema of a new vault', () async {
      await version3File();
      expect((userVersion(), stamp()), (3, 3));
      final vault = await open();
      expect(vault.createdThisOpen, isFalse);
      expect(
        String.fromCharCodes((await vault.message('c1', 'm1'))!.content!),
        'from version 3',
      );
      await vault.close();
      expect((userVersion(), stamp()), (5, 3));

      final upgraded = schema();
      file.deleteSync();
      await (await open()).close();
      expect((userVersion(), stamp()), (5, 3), reason: 'a new vault');
      expect(upgraded, schema());
      for (final name in [..._columns, ..._indexes]) {
        expect(upgraded.where((s) => s.contains(name)), isNotEmpty);
      }
    });

    test('runs twice back to back after user_version went back to 3: nothing '
        'changes', () async {
      await version3File();
      var vault = await open();
      // Rows that use every version 4 column.
      await vault.transaction((tx) async {
        await tx.putMessage(_message('m2', 2000, original: _b('first')));
        await tx.putMessage(
          _message('e1', 3000, kind: StoredMessageControlKind.edit),
        );
        await tx.markControl(
          'c1',
          'e1',
          targetMessageId: 'm2',
          controlSender: 'aa',
          editSlot: 1,
          expiresAtMicros: 9000,
        );
        await tx.putMessage(
          _message('d1', 4000, kind: StoredMessageControlKind.delete),
        );
        await tx.markControl(
          'c1',
          'd1',
          targetMessageId: 'later',
          controlSender: 'aa',
          controlState: StoredControlState.waiting,
          pendingUntilMicros: 99000,
        );
      });
      await vault.close();
      final before = (schema(), rows());

      for (var time = 1; time <= 2; time++) {
        readRaw((db) => db.execute('PRAGMA user_version = 3'));
        expect(userVersion(), 3);
        vault = await open();
        expect(vault.createdThisOpen, isFalse, reason: 'time $time');
        final m2 = (await vault.message('c1', 'm2'))!;
        expect(String.fromCharCodes(m2.originalContent!), 'first');
        await vault.close();
        expect(userVersion(), 5, reason: 'time $time');
        expect(schema(), before.$1, reason: 'time $time');
        expect(rows(), before.$2, reason: 'time $time');
      }
    });

    test('completes a file where it stopped after any of its parts', () async {
      await version3File();
      final start = file.readAsBytesSync();
      final whole = await () async {
        await (await open()).close();
        return schema();
      }();
      const steps = [
        'ALTER TABLE vault_messages ADD COLUMN target_message_id TEXT NULL',
        'ALTER TABLE vault_messages ADD COLUMN control_sender TEXT NULL',
        'ALTER TABLE vault_messages ADD COLUMN control_state INTEGER NOT NULL '
            'DEFAULT 0 CHECK (control_state BETWEEN 0 AND 2)',
        'ALTER TABLE vault_messages ADD COLUMN pending_until INTEGER NULL',
        'ALTER TABLE vault_messages ADD COLUMN edit_slot INTEGER NULL '
            'CHECK (edit_slot BETWEEN 1 AND 5)',
        'ALTER TABLE vault_messages ADD COLUMN original_content BLOB NULL',
        kVaultMessagesByTargetSql,
        kVaultMessagesEditSlotSql,
        kVaultMessagesPendingSql,
      ];
      for (var done = 1; done <= steps.length; done++) {
        file.writeAsBytesSync(start);
        readRaw((db) => steps.take(done).forEach(db.execute));
        await (await open()).close();
        expect(schema(), whole, reason: 'stopped after $done');
        expect(userVersion(), 5);
      }
    });
  });

  // Why the app stamp stays at 3: an app refuses a file stamped above its own.
  // Raising it would lock everyone out of their messages after a rollback.
  test('a file stamped above this app is refused on every launch, and never '
      'wiped', () async {
    await (await open()).close();
    readRaw(
      (db) => db.execute(
        'UPDATE vault_meta SET schema_version = ${kVaultSchemaVersion + 1}',
      ),
    );
    final before = rows();
    final world = FakeVaultWorld();
    final destroyed = <String>[];
    var opens = 0;
    for (var launch = 0; launch < 3; launch++) {
      final session = VaultSession(
        openCipher: (uid, {required create}) async => FakeVaultCipher(),
        openVault:
            ({
              required uid,
              required cipher,
              expectedStorage,
              required create,
            }) {
              opens++;
              return open();
            },
        wipeVaultFile: ({required alias, expectedStorage}) async =>
            destroyed.add('wipe'),
        deleteVaultKey: ({required alias}) async => destroyed.add('key'),
        createOwner: createVaultOwner,
        markers: world.markers,
        supported: true,
        launchId: 'launch $launch',
        now: () => DateTime.now().add(Duration(hours: 5 * launch)),
      );
      await session.onSignedIn(_uid, flag: E2eeFlag.on);
      expect(session.status.value, VaultStatus.unavailable);
      await session.retry();
      expect(session.status.value, VaultStatus.unavailable);
      await session.close();
    }
    expect(opens, 6);
    expect(destroyed, isEmpty);
    expect(rows(), before);

    readRaw(
      (db) => db.execute(
        'UPDATE vault_meta SET schema_version = $kVaultSchemaVersion',
      ),
    );
    await (await open()).close();
  });

  group('rows', () {
    late SecureVault vault;
    setUp(() async => vault = await open());
    tearDown(() => vault.close());

    Future<void> hold(
      VaultTx tx,
      String id,
      int at,
      String sender, {
      String conversation = 'c1',
    }) async {
      await tx.putMessage(
        _message(
          id,
          at,
          conversation: conversation,
          kind: StoredMessageControlKind.edit,
        ),
      );
      await tx.markControl(
        conversation,
        id,
        targetMessageId: 'none-$id',
        controlSender: sender,
        controlState: StoredControlState.waiting,
        pendingUntilMicros: 1000000,
      );
      await tx.capWaiting(
        conversation,
        sender,
        perSender: 3,
        perConversation: 5,
      );
    }

    Future<int> stateOf(String id, {String conversation = 'c1'}) async =>
        (await vault.message(conversation, id))!.controlState;

    test('the database refuses a sixth edit, two edits in one slot and a '
        'state it does not know', () async {
      await vault.transaction((tx) async {
        await tx.putMessage(
          _message('e1', 1, kind: StoredMessageControlKind.edit),
        );
        await tx.markControl('c1', 'e1', targetMessageId: 'm', editSlot: 5);
        await tx.putMessage(
          _message('e2', 2, kind: StoredMessageControlKind.edit),
        );
      });
      for (final (slot, state) in [(6, 0), (0, 0), (5, 0), (1, 3)]) {
        await expectLater(
          vault.transaction(
            (tx) => tx.markControl(
              'c1',
              'e2',
              targetMessageId: 'm',
              editSlot: slot,
              controlState: state,
            ),
          ),
          throwsA(anything),
          reason: 'slot $slot, state $state',
        );
      }
    });

    test('a sender over its limit loses its own oldest; a full conversation '
        'takes from whoever has the most; nobody else loses one', () async {
      await vault.transaction((tx) async {
        await hold(tx, 'other', 1, 'aa', conversation: 'c2');
        await hold(tx, 'quiet', 5, 'cc');
        for (var i = 0; i < 4; i++) {
          await hold(tx, 'a$i', 10 + i, 'aa');
        }
      });
      expect(await stateOf('a0'), StoredControlState.dropped);
      expect((await vault.message('c1', 'a0'))!.content, isNull);
      expect(await stateOf('a1'), StoredControlState.waiting);

      // aa 3, cc 1; bb fills the conversation (5) and goes over it.
      await vault.transaction((tx) async {
        await hold(tx, 'b0', 20, 'bb');
        await hold(tx, 'b1', 21, 'bb');
      });
      expect(await stateOf('a1'), StoredControlState.dropped);
      for (final id in ['a2', 'a3', 'b0', 'b1', 'quiet']) {
        expect(await stateOf(id), StoredControlState.waiting, reason: id);
      }
      expect(
        await stateOf('other', conversation: 'c2'),
        StoredControlState.waiting,
      );
    });

    test('every way a message loses its text takes its original and its '
        'edits with it', () async {
      final ways = <String, Future<void> Function(VaultTx tx, String c)>{
        'expiry': (tx, c) => tx.expireMessage(c, 'm'),
        'delete for me': (tx, c) => tx.deleteMessageForMe(c, 'm'),
        'removed': (tx, c) =>
            tx.setMessageState(c, 'm', StoredMessageState.removed),
        'replaced by a tombstone': (tx, c) => tx.putMessage(
          StoredMessage(
            conversationId: c,
            messageId: 'm',
            createdAtMicros: 1000,
            mine: false,
            state: StoredMessageState.removed,
            generation: 1,
            epoch: 1,
            content: null,
          ),
        ),
      };
      for (final MapEntry(key: c, value: lose) in ways.entries) {
        await vault.transaction((tx) async {
          await tx.putMessage(
            _message('m', 1000, conversation: c, original: _b('first')),
          );
          await tx.putMessage(
            _message('n', 1100, conversation: c, original: _b('other')),
          );
          for (final (id, target) in [('e', 'm'), ('f', 'n')]) {
            await tx.putMessage(
              _message(
                id,
                2000,
                conversation: c,
                kind: StoredMessageControlKind.edit,
              ),
            );
            await tx.markControl(c, id, targetMessageId: target, editSlot: 1);
          }
          await lose(tx, c);
        });
        final texts = readRaw(
          (db) => [
            for (final r in db.select(
              'SELECT message_id FROM vault_messages WHERE conversation_id = ? '
              'AND (content IS NOT NULL OR original_content IS NOT NULL) '
              'ORDER BY message_id',
              [c],
            ))
              r.values.single,
          ],
        );
        expect(texts, ['f', 'n'], reason: c);
      }
    });

    test('putMessage without an original keeps the stored one', () async {
      await vault.transaction((tx) async {
        await tx.putMessage(_message('m', 1000, original: _b('first')));
        await tx.putMessage(_message('m', 1000, text: 'copied row'));
      });
      final m = (await vault.message('c1', 'm'))!;
      expect(String.fromCharCodes(m.originalContent!), 'first');
      expect(String.fromCharCodes(m.content!), 'copied row');
    });

    test(
      'clearing a chat up to a time also wipes later edits of what went',
      () async {
        await vault.transaction((tx) async {
          await tx.putMessage(_message('m', 1000));
          await tx.putMessage(_message('kept', 3000));
          for (final (id, at, target) in [
            ('e', 2000, 'm'),
            ('f', 4000, 'kept'),
          ]) {
            await tx.putMessage(
              _message(id, at, kind: StoredMessageControlKind.edit),
            );
            await tx.markControl(
              'c1',
              id,
              targetMessageId: target,
              editSlot: 1,
            );
          }
          await tx.deleteConversation('c1', upToCreatedAtMicros: 1500);
        });
        expect((await vault.message('c1', 'e'))!.content, isNull);
        expect((await vault.message('c1', 'f'))!.content, isNotNull);
      },
    );

    test(
      'the sweep looks again at the soonest expiry or end of a wait',
      () async {
        expect(await vault.nextExpirationMicros(), isNull);
        await vault.transaction((tx) async {
          await tx.putMessage(_message('m', 1000, expires: 7000));
          await hold(tx, 'w', 2000, 'aa');
        });
        expect(await vault.nextExpirationMicros(), 7000);
        await vault.transaction((tx) => tx.expireMessage('c1', 'm'));
        expect(await vault.nextExpirationMicros(), 1000000);
        expect(await vault.expiredWaiting(999999), isEmpty);
        expect((await vault.expiredWaiting(1000000)).single.messageId, 'w');
      },
    );

    test('settings go by prefix, matched as text', () async {
      await vault.transaction((tx) async {
        for (final k in ['a_b.1', 'a_b.2', 'axb.1', 'other']) {
          await tx.putSetting(k, _b('v'));
        }
        await tx.deleteSettings('a_b.');
      });
      expect(await vault.setting('a_b.1'), isNull);
      expect(await vault.setting('a_b.2'), isNull);
      expect(await vault.setting('axb.1'), isNotNull);
      expect(await vault.setting('other'), isNotNull);
    });
  });
}
