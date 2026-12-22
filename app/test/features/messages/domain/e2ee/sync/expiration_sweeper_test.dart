import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:dzeroth/core/vault/secure_vault.dart';
import 'package:dzeroth/core/vault/db/vault_database.dart';
import 'package:dzeroth/features/messages/domain/e2ee/conversation/conversation_locks.dart';
import 'package:dzeroth/features/messages/domain/e2ee/receiver/mls_control_processor.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sync/expiration_sweeper.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sender/mls_envelope.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../support/fakes/fake_vault_cipher.dart';

void main() {
  final reportKey = List<int>.filled(32, 0x22);

  test(
    'ExpirationSweeper purges expired messages and schedules next timer',
    () {
      fakeAsync((async) {
        late VaultDatabase db;
        late SecureVault vault;
        var currentTime = DateTime.now().toUtc();
        final changed = <String>[];

        async.run((_) async {
          db = VaultDatabase.forTesting(NativeDatabase.memory());
          vault = await openVaultOnDatabase(
            db,
            uid: 'alice-uid',
            cipher: FakeVaultCipher(freshlyCreated: true),
          );

          final payload = Uint8List.fromList(
            MlsEnvelopeBuilder.text(
              text: 'self-destruct',
              reportKey: reportKey,
            ).writeToBuffer(),
          );
          final t0 = currentTime.microsecondsSinceEpoch;
          await vault.transaction((tx) async {
            // Already expired 10s ago
            await tx.putMessage(
              StoredMessage(
                conversationId: 'c1',
                messageId: 'm-expired',
                createdAtMicros: t0 - 60000000,
                mine: true,
                state: StoredMessageState.visible,
                generation: 1,
                epoch: 1,
                content: payload,
                expiresAtMicros: t0 - 10000000,
              ),
            );
            // Expires in 5 seconds
            await tx.putMessage(
              StoredMessage(
                conversationId: 'c1',
                messageId: 'm-soon',
                createdAtMicros: t0,
                mine: true,
                state: StoredMessageState.visible,
                generation: 1,
                epoch: 1,
                content: payload,
                expiresAtMicros: t0 + 5000000,
              ),
            );
            // Non-expiring message
            await tx.putMessage(
              StoredMessage(
                conversationId: 'c1',
                messageId: 'm-forever',
                createdAtMicros: t0 + 1000,
                mine: true,
                state: StoredMessageState.visible,
                generation: 1,
                epoch: 1,
                content: payload,
              ),
            );
          });

          final sweeper = ExpirationSweeper(
            vault: () => vault,
            runWrite: (body) => body(vault),
            locks: ConversationLocks(),
            now: () => currentTime,
            onChanged: changed.add,
          );

          final firstCount = await sweeper.sweepNow();
          expect(firstCount, 1);
          expect(changed, ['c1']);

          // m-expired is wiped and hidden; m-soon and m-forever remain visible.
          var visible = await vault.messages('c1');
          expect(
            visible.map((m) => m.messageId),
            containsAll(['m-soon', 'm-forever']),
          );
          expect(visible.map((m) => m.messageId), isNot(contains('m-expired')));
          expect((await vault.message('c1', 'm-expired'))!.content, isNull);

          // Advance clock by 6 seconds so the scheduled timer fires.
          currentTime = currentTime.add(const Duration(seconds: 6));
          async.elapse(const Duration(seconds: 6));
          async.flushMicrotasks();

          visible = await vault.messages('c1');
          expect(visible.map((m) => m.messageId), ['m-forever']);
          expect((await vault.message('c1', 'm-soon'))!.content, isNull);

          sweeper.dispose();
          await vault.close();
        });

        async.flushMicrotasks();
      });
    },
  );

  test('ExpirationSweeper gives up an edit whose message never came', () async {
    final vault = await openVaultOnDatabase(
      VaultDatabase.forTesting(NativeDatabase.memory()),
      uid: 'alice-uid',
      cipher: FakeVaultCipher(freshlyCreated: true),
    );
    addTearDown(vault.close);
    var now = DateTime.now().toUtc();
    final row = StoredMessage(
      conversationId: 'c1',
      messageId: 'e',
      createdAtMicros: now.microsecondsSinceEpoch,
      mine: false,
      state: StoredMessageState.visible,
      generation: 1,
      epoch: 1,
      content: MlsEnvelopeBuilder.edit(
        targetMessageId: 'm',
        newText: 'x',
        reportKey: reportKey,
      ).writeToBuffer(),
    );
    await vault.transaction(
      (tx) => putMessageApplyingControls(vault, tx, 'c1', row),
    );
    final changed = <String>[];
    final sweeper = ExpirationSweeper(
      vault: () => vault,
      runWrite: (body) => body(vault),
      locks: ConversationLocks(),
      now: () => now,
      onChanged: changed.add,
    );
    addTearDown(sweeper.dispose);
    now = now.add(const Duration(days: 29));
    await sweeper.sweepNow();
    expect((await vault.message('c1', 'e'))!.content, isNotNull);
    now = now.add(const Duration(days: 1));
    await sweeper.sweepNow();
    final after = (await vault.message('c1', 'e'))!;
    expect(
      (after.content, after.controlState),
      (null, StoredControlState.dropped),
    );
    expect(changed, isEmpty, reason: 'nothing on screen changed');
  });
}
