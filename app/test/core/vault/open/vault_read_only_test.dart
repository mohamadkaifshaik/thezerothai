import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift_flutter/drift_flutter.dart';
import 'package:dzeroth/core/vault/db/vault_database.dart';
import 'package:dzeroth/core/vault/open/vault_open_io.dart';
import 'package:dzeroth/core/vault/secure_vault.dart';
import 'package:dzeroth/core/vault/vault_status.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fakes/fake_vault_cipher.dart';

/// `openVaultReadOnly`'s connection (messages plan P1.4): a push read in the
/// background beside the app, on real files.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('vault_read_only'));
  tearDown(() => dir.deleteSync(recursive: true));

  const name = 'dzeroth_vault_ro';
  File file() => File('${dir.path}${Platform.pathSeparator}$name.sqlite');

  Future<SecureVault> open({bool readOnly = false}) => openVaultOnDatabase(
    VaultDatabase(
      driftDatabase(
        name: name,
        native: vaultNativeOptions(
          directory: () async => dir.path,
          tempDirectory: () async => null,
          create: !readOnly,
          readOnly: readOnly,
        ),
      ),
    ),
    uid: 'u1',
    cipher: FakeVaultCipher(),
    create: !readOnly,
  );

  Uint8List bytes(int n) => Uint8List.fromList([n, n >> 8, n >> 16]);

  test('it reads what the app stored and can write nothing', () async {
    final app = await open();
    await app.transaction((tx) => tx.putSetting('k', bytes(1)));
    final reader = await open(readOnly: true);
    expect(await reader.setting('k'), bytes(1));
    await expectLater(
      reader.transaction((tx) => tx.putSetting('k', bytes(2))),
      throwsA(anything),
    );
    await expectLater(reader.wipe(), throwsA(anything));
    expect(await app.setting('k'), bytes(1));
    await reader.close();
    await app.close();
  });

  test('no vault: refused, and nothing is made', () async {
    await expectLater(
      open(readOnly: true),
      throwsA(
        isA<VaultOpenException>().having(
          (e) => e.status,
          'status',
          VaultStatus.unavailable,
        ),
      ),
    );
    expect(file().lengthSync(), 0);
  });

  test('a vault an older app left: refused and left as it is, until the app '
      'has opened it', () async {
    final app = await open();
    await app.close();
    final db = VaultDatabase(
      driftDatabase(
        name: name,
        native: DriftNativeOptions(
          databaseDirectory: () async => dir.path,
          tempDirectoryPath: () async => null,
        ),
      ),
    );
    await db.customStatement('PRAGMA user_version = 3');
    await db.close();
    final before = file().readAsBytesSync();
    await expectLater(open(readOnly: true), throwsA(isA<VaultOpenException>()));
    expect(file().readAsBytesSync(), before);
  });

  // A reader that waits out its time under a writer that never pauses gives up:
  // the notification then stays "New message" (`PushPreviewResolver`).
  test('the app writes on while others read: no write fails, and a read is a '
      'stored value or refused as busy, never anything else', () async {
    final app = await open();
    await app.transaction((tx) => tx.putSetting('k', bytes(0)));
    const writes = 300;
    var done = false;
    Future<int> readAll() async {
      var last = 0;
      var reads = 0;
      while (!done) {
        final SecureVault reader;
        try {
          reader = await open(readOnly: true);
        } on VaultOpenException catch (e) {
          // Busy is never taken for a lost key.
          expect(e.status, VaultStatus.unavailable);
          continue;
        }
        for (var i = 0; i < 20; i++) {
          final Uint8List v;
          try {
            v = (await reader.setting('k'))!;
          } on Exception catch (e) {
            expect('$e', contains('database is locked'));
            continue;
          }
          final n = v[0] | v[1] << 8;
          expect(n, greaterThanOrEqualTo(last));
          last = n;
          reads++;
        }
        await reader.close();
      }
      return reads;
    }

    final readers = [readAll(), readAll()];
    for (var n = 1; n <= writes; n++) {
      await app.transaction((tx) async {
        await tx.putSetting('k', bytes(n));
        await tx.putSetting('other', Uint8List(4096));
      });
    }
    done = true;
    expect((await Future.wait(readers)).every((n) => n > 0), isTrue);
    expect(await app.setting('k'), bytes(writes));
    await app.close();
  });
}
