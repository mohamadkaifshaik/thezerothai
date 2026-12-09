import 'dart:io';

import 'package:dzeroth/core/vault/cipher/vault_cipher.dart' show vaultKeyAlias;
import 'package:dzeroth/core/vault/owner/vault_owner_io.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('VaultFileLock & IoVaultOwner cross-handle locking', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('vault_lock_test_');
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('IoVaultOwner acquires exclusive OS lock and blocks concurrent owner until released', () async {
      final alias = vaultKeyAlias('alice-uid');
      final owner1 = IoVaultOwner(
        lockDirectory: tempDir,
        acquireTimeout: const Duration(milliseconds: 200),
      );
      final owner2 = IoVaultOwner(
        lockDirectory: tempDir,
        acquireTimeout: const Duration(milliseconds: 150),
      );

      expect(await owner1.acquireForAlias(alias), isTrue);
      // Second owner times out cleanly while first holds the OS lock.
      expect(await owner2.acquireForAlias(alias), isFalse);

      // Releasing owner1 allows owner2 to acquire cleanly.
      await owner1.release();
      expect(await owner2.acquireForAlias(alias), isTrue);
      await owner2.release();
    });
  });
}
