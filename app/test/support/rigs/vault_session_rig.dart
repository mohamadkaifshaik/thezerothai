import 'package:drift/native.dart';
import 'package:dzeroth/core/vault/db/vault_database.dart';
import 'package:dzeroth/core/vault/owner/vault_owner.dart';
import 'package:dzeroth/core/vault/secure_vault.dart';
import 'package:dzeroth/core/vault/vault_session.dart';
import 'package:dzeroth/core/vault/vault_status.dart';

import '../fakes/fake_vault_cipher.dart';
import '../fakes/fake_vault_world.dart';

/// A signed-in [VaultSession] over a real vault database ([db], in memory by
/// default) with a fake cipher.
Future<(VaultSession, VaultDatabase)> openVaultSession({
  String uid = 'alice-uid',
  VaultDatabase? db,
  String launchId = 'launch',
  DateTime Function() now = DateTime.now,
  FakeVaultCipher? cipher,
}) async {
  final database = db ?? VaultDatabase.forTesting(NativeDatabase.memory());
  final session = VaultSession(
    openCipher: (uid, {required create}) async => cipher ?? FakeVaultCipher(),
    openVault:
        ({required uid, required cipher, expectedStorage, required create}) =>
            openVaultOnDatabase(
              database,
              uid: uid,
              cipher: cipher,
              create: create,
            ),
    wipeVaultFile: ({required alias, expectedStorage}) async {},
    deleteVaultKey: ({required alias}) async {},
    createOwner: createVaultOwner,
    markers: FakeVaultWorld().markers,
    supported: true,
    launchId: launchId,
    now: now,
  );
  await session.onSignedIn(uid, flag: E2eeFlag.on);
  if (session.vault == null) throw StateError('${session.status.value}');
  return (session, database);
}
