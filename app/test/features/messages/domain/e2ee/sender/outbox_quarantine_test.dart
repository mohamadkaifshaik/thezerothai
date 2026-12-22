import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:dzeroth/core/vault/db/vault_database.dart';
import 'package:dzeroth/core/vault/secure_vault.dart';
import 'package:dzeroth/core/vault/vault_session.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sender/outbox_quarantine.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../support/rigs/vault_session_rig.dart';

// When an outbox row that does not open may be set aside. The sender's own
// tests show what follows; these pin the rule, launch by launch.

const _c = '0123456789abcdef0123456789abcdef';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late Directory dir;
  late DateTime clock;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('quarantine');
    clock = DateTime.utc(2026, 12, 22);
  });
  tearDown(() => dir.delete(recursive: true));

  Future<(VaultSession, VaultDatabase, OutboxQuarantine)> launch(
    String id,
  ) async {
    final (session, db) = await openVaultSession(
      db: VaultDatabase.forTesting(
        NativeDatabase(File('${dir.path}/v.sqlite')),
      ),
      launchId: id,
      now: () => clock,
    );
    return (session, db, OutboxQuarantine(session: session, now: () => clock));
  }

  OutboxItem row(String key, {Uint8List? init, String conversation = _c}) {
    final group = conversation.startsWith(kVaultGroupChatPrefix);
    return OutboxItem(
      idempotencyKey: key,
      localId: 'local-$key',
      expectedMessageId: 'expected-$key',
      conversationId: conversation,
      generation: 1,
      epoch: 1,
      ciphertext: Uint8List(8),
      reportCommitment: Uint8List(32),
      content: Uint8List(4),
      createdAtMicros: 1,
      stage: group ? OutboxStage.groupEncrypted : OutboxStage.encrypted,
      init: init,
    );
  }

  Future<void> damage(VaultDatabase db) =>
      db.customStatement("UPDATE vault_outbox SET content = x'00'");

  Future<Set<String>> review(
    VaultSession s,
    OutboxQuarantine q, {
    String conversation = _c,
  }) async => q.review(
    s.vault!,
    conversation,
    (await s.vault!.outbox(conversationId: conversation)).unreadable,
  );

  Future<void> seed(List<OutboxItem> rows) async {
    final (s, db, _) = await launch('seed');
    await s.runWrite(
      (v) => v.transaction((tx) async {
        for (final r in rows) {
          await tx.putOutbox(r);
        }
      }),
    );
    await damage(db);
    await s.close();
    clock = clock.add(const Duration(minutes: 1));
  }

  test('two launches, one after the other', () async {
    await seed([row('k1')]);
    var (s, _, q) = await launch('one');
    for (var i = 0; i < 5; i++) {
      clock = clock.add(const Duration(hours: 1));
      expect(await review(s, q), isEmpty, reason: 'the same launch');
    }
    await s.close();
    clock = clock.add(const Duration(seconds: 1));
    (s, _, q) = await launch('two');
    expect(await review(s, q), {'k1'});
    expect(await q.setAside(s.vault!), {'k1'});
    expect((await s.vault!.outbox(conversationId: _c)).unreadableKeys, ['k1']);
    await s.close();
  });

  test('two tabs open at once are not two launches', () async {
    await seed([row('k1')]);
    final (a, _, qa) = await launch('tab-a');
    final (b, _, qb) = await launch('tab-b');
    clock = clock.add(const Duration(seconds: 5));
    expect(await review(a, qa), isEmpty);
    clock = clock.add(const Duration(seconds: 5));
    expect(await review(b, qb), isEmpty, reason: 'it began before the failure');
    await a.close();
    await b.close();
    clock = clock.add(const Duration(seconds: 5));
    final (c, _, qc) = await launch('tab-c');
    expect(await review(c, qc), {'k1'});
    await c.close();
  });

  test('a clock moved back starts the count again', () async {
    await seed([row('k1')]);
    var (s, _, q) = await launch('one');
    expect(await review(s, q), isEmpty);
    await s.close();
    clock = clock.subtract(const Duration(days: 2));
    (s, _, q) = await launch('two');
    expect(await review(s, q), isEmpty);
    await s.close();
    clock = clock.add(const Duration(minutes: 1));
    (s, _, q) = await launch('three');
    expect(await review(s, q), {'k1'});
    await s.close();
  });

  test('never a row with an init, nor one of a newer app', () async {
    await seed([row('init', init: Uint8List(3)), row('newer'), row('plain')]);
    for (final id in ['one', 'two', 'three']) {
      final (s, db, q) = await launch(id);
      await db.customStatement(
        "UPDATE vault_outbox SET stage = 'from-the-future' "
        "WHERE idempotency_key = 'newer'",
      );
      expect(await review(s, q), id == 'one' ? isEmpty : {'plain'});
      await s.close();
      clock = clock.add(const Duration(minutes: 1));
    }
  });

  test('a group chat\'s row by the same rule', () async {
    const chat = '$kVaultGroupChatPrefix$_c';
    await seed([row('g1', conversation: chat)]);
    for (final (id, want) in [
      ('one', <String>{}),
      ('two', {'g1'}),
    ]) {
      final (s, _, q) = await launch(id);
      expect(await review(s, q, conversation: chat), want);
      await s.close();
      clock = clock.add(const Duration(minutes: 1));
    }
  });

  test('a damaged quarantine record starts the count again', () async {
    await seed([row('k1')]);
    var (s, db, q) = await launch('one');
    expect(await review(s, q), isEmpty);
    await db.customStatement("UPDATE vault_settings SET value = x'00'");
    await s.close();
    clock = clock.add(const Duration(minutes: 1));
    (s, db, q) = await launch('two');
    expect(await review(s, q), isEmpty);
    await s.close();
    clock = clock.add(const Duration(minutes: 1));
    (s, db, q) = await launch('three');
    expect(await review(s, q), {'k1'});
    await s.close();
  });
}
