import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/vault/secure_vault.dart';
import 'package:dzeroth/core/vault/vault_session.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sender/message_content_codec.dart';
import 'package:dzeroth/features/messages/domain/history/message_archive.dart';
import 'package:dzeroth/features/messages/domain/history/message_backup.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/fakes/fake_crypto_engine.dart';
import '../../../../support/rigs/vault_session_rig.dart';

// The encrypted backup (messages plan P3.2), with real vaults and a server
// that keeps one backup for each device.

const _conv = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
String _id(int n) => n.toRadixString(16).padLeft(32, '0');

class _Server implements BackupApi {
  final files = <String, Uint8List>{};
  final backups = <pb.Backup>[];
  bool offline = false;
  Completer<void>? held;
  int uploads = 0;

  void _online() {
    if (offline) throw const NetworkException('offline');
  }

  @override
  Future<void> upload(String id, int file, Uint8List sealed) async {
    _online();
    uploads++;
    await held?.future;
    files['$id/$file'] = sealed;
  }

  @override
  Future<void> put(pb.PutBackupRequest r) async {
    _online();
    for (final old in [...backups]) {
      if (old.deviceId == r.deviceId) await delete(old.archiveId);
    }
    backups.insert(
      0,
      pb.Backup(
        archiveId: r.archiveId,
        deviceId: r.deviceId,
        header: r.header,
        files: r.files,
      ),
    );
  }

  @override
  Future<List<pb.Backup>> list() async {
    _online();
    return [...backups];
  }

  @override
  Future<Uint8List> download(
    String id,
    String deviceId,
    int file, {
    required int maxBytes,
  }) async {
    _online();
    return files['$id/$file']!;
  }

  @override
  Future<void> delete(String id) async {
    _online();
    backups.removeWhere((b) => b.archiveId == id);
    files.removeWhere((k, _) => k.startsWith(id));
  }
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late _Server server;
  late DateTime now;
  setUp(() {
    server = _Server();
    now = DateTime.now();
  });

  Future<(MessageBackup, VaultSession)> device(String name) async {
    final engine = FakeCryptoEngine();
    final created = await engine.createDevice(
      utf8.encode('device-$name-0000000000'),
    );
    final (session, _) = await openVaultSession(uid: 'uid-1');
    addTearDown(session.close);
    await session.runWrite(
      (v) => v.transaction(
        (tx) => tx.putDevice(
          utf8.encode('device-$name-0000000000'),
          created.deviceState,
        ),
      ),
    );
    return (
      MessageBackup(
        session: session,
        engine: () => engine,
        api: server,
        now: () => now,
      ),
      session,
    );
  }

  Future<void> say(VaultSession s, int n, String text) => s.runWrite(
    (v) => v.transaction(
      (tx) => tx.putMessage(
        StoredMessage(
          conversationId: _conv,
          messageId: _id(n),
          createdAtMicros: 1000000 * n,
          mine: true,
          state: StoredMessageState.visible,
          generation: 1,
          epoch: 1,
          content: encodeMessageContent(text: text, reportKey: Uint8List(32)),
        ),
      ),
    ),
  );

  Future<List<String>> texts(VaultSession s) async => [
    for (final m in (await s.vault!.messages(_conv)).reversed)
      decodeMessageContentLenient(m.content!).text,
  ];

  test('a lost phone: the code brings the messages back, and the new one goes '
      'on with it beside the old backup', () async {
    final (old, oldVault) = await device('old');
    await say(oldVault, 1, 'hello');
    await say(oldVault, 2, 'again');
    final code = await old.newCode();
    await old.turnOn(code);
    await old.backUp();
    expect((await old.state())!.madeAt, now);

    final (fresh, freshVault) = await device('new');
    expect(await fresh.state(), isNull);
    final found = (await fresh.stored()).single;
    await expectLater(
      fresh.restore(found, await fresh.newCode()),
      throwsA(isA<WrongBackupCode>()),
    );
    expect(await texts(freshVault), isEmpty);
    expect(await fresh.state(), isNull);
    final back = await fresh.restore(found, code);
    expect((back.added, back.madeAt), (2, now));
    expect(await texts(freshVault), ['hello', 'again']);
    expect((await fresh.state())!.code, code);
    expect(
      (await fresh.restore(found, code)).added,
      0,
      reason: 'nothing twice',
    );

    await fresh.backUp();
    expect(server.backups, hasLength(2), reason: 'the old one stays');
  });

  test('the server has no word, no code and no key of it', () async {
    final (b, vault) = await device('a');
    await say(vault, 1, 'the secret plan');
    final code = await b.newCode();
    await b.turnOn(code);
    await b.backUp();
    final all = latin1.decode([
      for (final f in server.files.values) ...f,
      for (final o in server.backups) ...o.writeToBuffer(),
    ]);
    expect(all, isNot(contains('secret')));
    expect(all, isNot(contains(code)));
    expect(all, isNot(contains(_conv)));
  });

  test('a backup that was changed, or put in the place of another, is '
      'refused', () async {
    final (b, vault) = await device('a');
    await say(vault, 1, 'hello');
    final code = await b.newCode();
    await b.turnOn(code);
    await b.backUp();
    final good = server.backups.single;
    final (fresh, freshVault) = await device('new');
    await expectLater(
      fresh.restore(good.deepCopy()..archiveId = _id(9), code),
      throwsA(isA<WrongBackupCode>()),
    );
    await expectLater(
      fresh.restore(good.deepCopy()..files = 2, code),
      throwsA(isA<ArchiveException>()),
    );
    final name = server.files.keys.single;
    server.files[name] = Uint8List.fromList(server.files[name]!)..[50] ^= 1;
    await expectLater(
      fresh.restore(good, code),
      throwsA(isA<ArchiveException>()),
    );
    expect(await texts(freshVault), isEmpty);
  });

  test('by itself: once a day, once a week where data costs; not while it is '
      'off', () async {
    final (b, vault) = await device('a');
    await say(vault, 1, 'hello');
    await b.backUpIfDue(metered: false);
    expect(server.uploads, 0);
    await b.turnOn(await b.newCode());
    await b.backUpIfDue(metered: true);
    expect(server.uploads, 1, reason: 'the first does not wait');
    now = now.add(const Duration(hours: 23));
    await b.backUpIfDue(metered: false);
    expect(server.uploads, 1);
    now = now.add(const Duration(hours: 2));
    await b.backUpIfDue(metered: true);
    expect(server.uploads, 1);
    await b.backUpIfDue(metered: false);
    expect(server.uploads, 2);
    now = now.add(const Duration(days: 7));
    await b.backUpIfDue(metered: true);
    expect(server.uploads, 3);
    expect(server.backups, hasLength(1), reason: 'each replaces the last');
  });

  test('one that fails leaves the last one, and is due again', () async {
    final (b, vault) = await device('a');
    await say(vault, 1, 'hello');
    await b.turnOn(await b.newCode());
    await b.backUp();
    final first = server.backups.single.archiveId;
    now = now.add(const Duration(days: 2));
    server.offline = true;
    await expectLater(
      b.backUpIfDue(metered: false),
      throwsA(isA<NetworkException>()),
    );
    server.offline = false;
    expect(server.backups.single.archiveId, first);
    await b.backUpIfDue(metered: false);
    expect(server.backups.single.archiveId, isNot(first));
  });

  test('turned off: nothing of it stays, not even one that is being '
      'made', () async {
    final (b, vault) = await device('a');
    await say(vault, 1, 'hello');
    await b.turnOn(await b.newCode());
    await b.backUp();
    server.offline = true;
    await expectLater(b.turnOff(), throwsA(isA<NetworkException>()));
    expect(await b.state(), isNotNull, reason: 'the backup is still there');
    server.offline = false;
    server.held = Completer();
    final running = b.backUp();
    while (server.uploads < 2) {
      await Future<void>.delayed(Duration.zero);
    }
    await b.turnOff();
    server.held!.complete();
    await running;
    expect(server.backups, isEmpty);
    expect(await b.state(), isNull);
  });

  test('the code: as it is written down, and as people type it', () async {
    final (b, _) = await device('a');
    final code = await b.newCode();
    expect(code, matches(RegExp(r'^[0-9A-HJKMNP-TV-Z]{32}$')));
    final shown = formatBackupCode(code);
    expect(shown.split(' '), hasLength(8));
    expect(parseBackupCode(shown), code);
    expect(
      parseBackupCode(' ${shown.toLowerCase().replaceAll(' ', '-')} '),
      code,
    );
    const like = 'O0I1L1ABCDEFGHJKMNPQRSTVWXYZ0123';
    expect(parseBackupCode(like), '001111ABCDEFGHJKMNPQRSTVWXYZ0123');
    expect(parseBackupCode(code.substring(1)), isNull);
    expect(parseBackupCode('${code.substring(1)}U'), isNull);
    expect(parseBackupCode(''), isNull);
  });
}
