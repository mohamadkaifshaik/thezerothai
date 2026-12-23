import 'package:dzeroth/app/message_history_wiring.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/vault/secure_vault.dart';
import 'package:dzeroth/core/vault/vault_session.dart';
import 'package:dzeroth/core/vault/vault_status.dart';
import 'package:dzeroth/features/messages/domain/history/message_backup.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter_test/flutter_test.dart';

class _Backup implements MessageBackup {
  final due = <bool>[];

  @override
  Future<void> backUpIfDue({required bool metered}) async {
    due.add(metered);
    throw const NetworkException('offline');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

class _Session extends Fake implements VaultSession {
  late Future<void> Function(SecureVault vault) opened;

  @override
  final ValueNotifier<VaultStatus> status = ValueNotifier(VaultStatus.ready);

  @override
  void addVaultReadyHook(Future<void> Function(SecureVault vault) hook) =>
      opened = hook;
}

class _Vault extends Fake implements SecureVault {}

void main() {
  test('a due backup is made a while after the vault opened, with the flag; '
      'not once it closed, and a failure is quiet', () async {
    const after = Duration(milliseconds: 30);
    Future<void> wait() => Future<void>.delayed(after * 4);
    for (final (on, closes, runs) in [
      (true, false, 1),
      (false, false, 0),
      (true, true, 0),
    ]) {
      final backup = _Backup();
      final session = _Session();
      keepMessageBackup(
        backup,
        vaultSession: session,
        on: () => on,
        metered: () => true,
        after: after,
      );
      await session.opened(_Vault());
      if (closes) session.status.value = VaultStatus.off;
      await wait();
      expect(backup.due, List.filled(runs, true), reason: '$on $closes');
    }
  });
}
