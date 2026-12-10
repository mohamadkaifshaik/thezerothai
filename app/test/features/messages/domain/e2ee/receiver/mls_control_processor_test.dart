import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:dzeroth/core/vault/secure_vault.dart';
import 'package:dzeroth/core/vault/db/vault_database.dart';
import 'package:dzeroth/features/messages/domain/e2ee/receiver/mls_control_processor.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sender/mls_envelope.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:flutter_test/flutter_test.dart';

import '../../../../../support/fakes/fake_vault_cipher.dart';

void main() {
  final reportKey = List<int>.filled(32, 0x11);

  Future<SecureVault> openTestVault() async {
    final db = VaultDatabase.forTesting(NativeDatabase.memory());
    return openVaultOnDatabase(
      db,
      uid: 'alice-uid',
      cipher: FakeVaultCipher(freshlyCreated: true),
    );
  }

  group('MlsControlProcessor', () {
    test('DELETE for everyone verifies author and wipes content', () async {
      final vault = await openTestVault();
      addTearDown(vault.close);

      final textBytes = Uint8List.fromList(
        MlsEnvelopeBuilder.text(
          text: 'sensitive',
          reportKey: reportKey,
        ).writeToBuffer(),
      );
      await vault.transaction((tx) async {
        await tx.putMessage(
          StoredMessage(
            conversationId: 'c1',
            messageId: 'm1',
            createdAtMicros: 1000,
            mine: true,
            state: StoredMessageState.visible,
            generation: 1,
            epoch: 1,
            content: textBytes,
          ),
        );
      });

      // Spoofed delete from peer (senderMine: false) MUST be rejected.
      final spoofed = await vault.transaction(
        (tx) => MlsControlProcessor.apply(
          vault: vault,
          tx: tx,
          conversationId: 'c1',
          messageId: 'ctrl-spoof',
          createdAtMicros: 2000,
          senderMine: false,
          content: MlsEnvelopeBuilder.deleteForEveryone(
            targetMessageId: 'm1',
            reportKey: reportKey,
          ),
        ),
      );
      expect(spoofed.applied, isFalse);
      expect(spoofed.rejectedReason, 'author_mismatch');
      expect(
        (await vault.message('c1', 'm1'))!.state,
        StoredMessageState.visible,
      );

      // Authentic delete from original author (senderMine: true) wipes content.
      final legit = await vault.transaction(
        (tx) => MlsControlProcessor.apply(
          vault: vault,
          tx: tx,
          conversationId: 'c1',
          messageId: 'ctrl-del',
          createdAtMicros: 3000,
          senderMine: true,
          content: MlsEnvelopeBuilder.deleteForEveryone(
            targetMessageId: 'm1',
            reportKey: reportKey,
          ),
        ),
      );
      expect(legit.applied, isTrue);
      final after = (await vault.message('c1', 'm1'))!;
      expect(after.state, StoredMessageState.removed);
      expect(after.content, isNull);
    });

    test(
      'out-of-order DELETE records pending tombstone bound to author side',
      () async {
        final vault = await openTestVault();
        addTearDown(vault.close);

        final res = await vault.transaction(
          (tx) => MlsControlProcessor.apply(
            vault: vault,
            tx: tx,
            conversationId: 'c1',
            messageId: 'ctrl-early',
            createdAtMicros: 1000,
            senderMine: false,
            content: MlsEnvelopeBuilder.deleteForEveryone(
              targetMessageId: 'm-future',
              reportKey: reportKey,
            ),
          ),
        );
        expect(res.applied, isTrue);
        expect(
          await MlsControlProcessor.consumePendingDeleteIfAuthorized(
            vault: vault,
            conversationId: 'c1',
            messageId: 'm-future',
            messageMine: false,
          ),
          isTrue,
        );
        expect(
          await MlsControlProcessor.consumePendingDeleteIfAuthorized(
            vault: vault,
            conversationId: 'c1',
            messageId: 'm-future',
            messageMine: true,
          ),
          isFalse,
        );
      },
    );

    test(
      'Delete for Me hides message from pagination and wipes content',
      () async {
        final vault = await openTestVault();
        addTearDown(vault.close);

        final bytes = Uint8List.fromList(
          MlsEnvelopeBuilder.text(
            text: 'hi',
            reportKey: reportKey,
          ).writeToBuffer(),
        );
        await vault.transaction((tx) async {
          await tx.putMessage(
            StoredMessage(
              conversationId: 'c1',
              messageId: 'm1',
              createdAtMicros: 1000,
              mine: false,
              state: StoredMessageState.visible,
              generation: 1,
              epoch: 1,
              content: bytes,
            ),
          );
          await tx.deleteMessageForMe('c1', 'm1');
        });

        expect(await vault.messages('c1'), isEmpty);
        // Tombstone still exists for dedup so re-sync never resurrects it.
        expect(await vault.hasMessage('c1', 'm1'), isTrue);
        final raw = await vault.message('c1', 'm1');
        expect(raw!.deletedForMe, isTrue);
        expect(raw.content, isNull);
      },
    );

    test(
      'RECEIPT advances delivery state monotonically and ignores self',
      () async {
        final vault = await openTestVault();
        addTearDown(vault.close);

        final bytes = Uint8List.fromList(
          MlsEnvelopeBuilder.text(
            text: 'ping',
            reportKey: reportKey,
          ).writeToBuffer(),
        );
        await vault.transaction((tx) async {
          await tx.putMessage(
            StoredMessage(
              conversationId: 'c1',
              messageId: 'm1',
              createdAtMicros: 1000000,
              mine: true,
              state: StoredMessageState.visible,
              generation: 1,
              epoch: 1,
              content: bytes,
            ),
          );
        });

        // Peer READ advances directly to seen.
        await vault.transaction(
          (tx) => MlsControlProcessor.apply(
            vault: vault,
            tx: tx,
            conversationId: 'c1',
            messageId: 'r-read',
            createdAtMicros: 2000000,
            senderMine: false,
            content: MlsEnvelopeBuilder.receipt(
              kind: pb.MessageReceiptKind.MESSAGE_RECEIPT_KIND_READ,
              reportKey: reportKey,
              watermarkUnixMs: 1000,
            ),
          ),
        );
        final seen = (await vault.message('c1', 'm1'))!;
        expect(seen.deliveryState, StoredMessageDeliveryState.seen);
        expect(seen.seenAtMicros, 2000000);

        // Late DELIVERED must NOT regress seen -> delivered.
        await vault.transaction(
          (tx) => MlsControlProcessor.apply(
            vault: vault,
            tx: tx,
            conversationId: 'c1',
            messageId: 'r-deliv',
            createdAtMicros: 3000000,
            senderMine: false,
            content: MlsEnvelopeBuilder.receipt(
              kind: pb.MessageReceiptKind.MESSAGE_RECEIPT_KIND_DELIVERED,
              reportKey: reportKey,
              messageIds: const ['m1'],
            ),
          ),
        );
        expect(
          (await vault.message('c1', 'm1'))!.deliveryState,
          StoredMessageDeliveryState.seen,
        );
      },
    );

    test(
      'TTL_UPDATE updates sealed conversation sync and writes system line',
      () async {
        final vault = await openTestVault();
        addTearDown(vault.close);

        await vault.transaction(
          (tx) => MlsControlProcessor.apply(
            vault: vault,
            tx: tx,
            conversationId: 'c1',
            messageId: 'ttl-1',
            createdAtMicros: 5000,
            senderMine: false,
            content: MlsEnvelopeBuilder.ttlUpdate(
              ttlSeconds: 3600,
              reportKey: reportKey,
            ),
          ),
        );

        final conv = (await vault.conversation('c1'))!;
        expect(conv.sync.disappearingTtlSeconds, 3600);
        final msgs = await vault.messages('c1');
        expect(msgs, hasLength(1));
        expect(msgs.single.kind, StoredMessageKind.system);
      },
    );

    test(
      'an EDIT later than the edit window (plus slack) is not applied',
      () async {
        final vault = await openTestVault();
        addTearDown(vault.close);
        final textBytes = Uint8List.fromList(
          MlsEnvelopeBuilder.text(
            text: 'v1',
            reportKey: reportKey,
          ).writeToBuffer(),
        );
        await vault.transaction(
          (tx) => tx.putMessage(
            StoredMessage(
              conversationId: 'c1',
              messageId: 'm1',
              createdAtMicros: 1000,
              mine: false,
              state: StoredMessageState.visible,
              generation: 1,
              epoch: 1,
              content: textBytes,
            ),
          ),
        );
        Future<ControlApplyResult> editAt(int micros, String text) =>
            vault.transaction(
              (tx) => MlsControlProcessor.apply(
                vault: vault,
                tx: tx,
                conversationId: 'c1',
                messageId: 'e$micros',
                createdAtMicros: micros,
                senderMine: false,
                content: MlsEnvelopeBuilder.edit(
                  targetMessageId: 'm1',
                  newText: text,
                  reportKey: reportKey,
                ),
              ),
            );

        final late = await editAt(1000 + kMaxEditAgeMicros + 1, 'late');
        expect(late.applied, isFalse);
        expect(late.rejectedReason, 'edit_window');

        final inTime = await editAt(1000 + kMaxEditAgeMicros, 'v2');
        expect(inTime.applied, isTrue);
        final row = (await vault.message('c1', 'm1'))!;
        expect(pb.MessageContent.fromBuffer(row.content!).text, 'v2');
      },
    );
  });
}
