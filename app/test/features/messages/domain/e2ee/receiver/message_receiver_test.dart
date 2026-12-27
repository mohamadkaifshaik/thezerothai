import 'dart:async';
import 'dart:typed_data';

import 'package:dzeroth/core/crypto/crypto_types.dart';
import 'package:dzeroth/core/crypto/mls_derivations.dart';
import 'package:dzeroth/core/crypto/mls_pair.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/vault/secure_vault.dart';
import 'package:dzeroth/features/messages/domain/e2ee/conversation/conversation_crypto.dart';
import 'package:dzeroth/features/messages/domain/e2ee/receiver/deferred_record.dart';
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/e2ee_types.dart';
import 'package:dzeroth/features/messages/domain/e2ee/receiver/message_receiver.dart';
import 'package:dzeroth/features/messages/domain/e2ee/receiver/receive_record.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sender/mls_envelope.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sync/sync_budget.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as ts;

import '../../../../../support/rigs/e2ee_pipeline_rig.dart';

import 'receiver_fixture.dart';

void main() => _MessageCases().register();

class _MessageCases extends ReceiverFixture {
  void register() {
    group('one message', () {
      test('a peer message is stored visible with its exact bytes, check ok '
          'and mine false', () async {
        await setUpJoined();
        final bytes = messageBytes('hi there');
        await say(bobGroup(), 1, bytes: bytes);

        await rig.receiver.pullLive(c1);

        final m = (await row(mid(1)))!;
        expect(m.state, StoredMessageState.visible);
        expect(m.content, bytes);
        expect(m.check, StoredMessageCheck.ok);
        expect(m.mine, isFalse);
        expect(m.kind, StoredMessageKind.message);
        expect(rigEq(m.senderDeviceId!, bob.id), isTrue);
        expect(m.createdAtMicros, t0.microsecondsSinceEpoch);
        expect((m.generation, m.epoch), (1, 1));
        expect(rig.changed, contains(c1));
      });

      test('a message from my other device is mine although it is processed '
          'like any other', () async {
        final sib = await RigPeer.create('sib');
        await setUpJoined(others: [sib]);
        final joined = await sib.engine.joinFromWelcome(
          sib.state,
          offer.add.welcome,
        );
        sib.state = joined.deviceState;
        final sibGroup = RigGroup(
          sib,
          offer.add.group.groupId,
          joined.groupState,
        );
        final m = await say(sibGroup, 1, fromSelf: true);

        await rig.receiver.pullLive(c1);

        final stored = (await row(mid(1)))!;
        expect(stored.mine, isTrue);
        expect(stored.state, StoredMessageState.visible);
        expect(rigEq(stored.senderDeviceId!, sib.id), isTrue);
        expect(processedCount(m.ciphertext), 1);
      });

      test('direction ignores a wrong from_self from the server', () async {
        await setUpJoined();
        await say(bobGroup(), 1, fromSelf: true);

        await rig.receiver.pullLive(c1);

        final m = (await row(mid(1)))!;
        expect(m.mine, isFalse);
        expect(m.state, StoredMessageState.visible);
      });

      test(
        'a commitment mismatch is stored unverified with its content',
        () async {
          await setUpJoined();
          final bytes = messageBytes('tampered');
          await say(
            bobGroup(),
            1,
            bytes: bytes,
            commitment: Uint8List.fromList(List.filled(32, 9)),
          );

          await rig.receiver.pullLive(c1);

          final m = (await row(mid(1)))!;
          expect(m.state, StoredMessageState.visible);
          expect(m.check, StoredMessageCheck.unverified);
          expect(m.content, bytes);
        },
      );

      test('a 31-byte report key is stored as badReportKey', () async {
        await setUpJoined();
        final bytes = pb.MessageContent(
          text: 'short key',
          reportKey: List.filled(31, 7),
        ).writeToBuffer();
        await say(bobGroup(), 1, bytes: bytes);

        await rig.receiver.pullLive(c1);

        final m = (await row(mid(1)))!;
        expect(m.check, StoredMessageCheck.badReportKey);
        expect(m.content, bytes);
      });

      test(
        'a message with a matching commitment and a bad report key is stored '
        'as badReportKey',
        () async {
          await setUpJoined();
          final bytes = pb.MessageContent(
            text: 'long key',
            reportKey: List.filled(33, 7),
          ).writeToBuffer();
          await say(bobGroup(), 1, bytes: bytes);

          await rig.receiver.pullLive(c1);

          final m = (await row(mid(1)))!;
          expect(m.state, StoredMessageState.visible);
          expect(m.check, StoredMessageCheck.badReportKey);
          expect(m.content, bytes);
        },
      );

      test(
        'a message whose commitment does not match is stored as unverified',
        () async {
          await setUpJoined();
          // A bad key length too: the mismatch wins, so it is not badReportKey.
          final bytes = pb.MessageContent(
            text: 'short key, wrong commitment',
            reportKey: List.filled(31, 7),
          ).writeToBuffer();
          await say(
            bobGroup(),
            1,
            bytes: bytes,
            commitment: Uint8List.fromList(List.filled(32, 9)),
          );

          await rig.receiver.pullLive(c1);

          final m = (await row(mid(1)))!;
          expect(m.state, StoredMessageState.visible);
          expect(m.check, StoredMessageCheck.unverified);
          expect(m.content, bytes);
        },
      );

      test('bytes that are not a MessageContent with a matching commitment are '
          'undecodable with content kept', () async {
        await setUpJoined();
        // A lone end-group tag: malformed at the top level.
        final bytes = Uint8List.fromList([0x0c]);
        await say(bobGroup(), 1, bytes: bytes);

        await rig.receiver.pullLive(c1);

        final m = (await row(mid(1)))!;
        expect(m.state, StoredMessageState.visible);
        expect(m.check, StoredMessageCheck.undecodable);
        expect(m.content, bytes);
      });

      test('a message marked as a control that carries a text is never shown, '
          'and is opened once', () async {
        await setUpJoined();
        final peerMessages = <String>[];
        rig.receiver.onPeerMessageStored = (_, id, _) => peerMessages.add(id);
        final before = await groupState();
        final m = await say(bobGroup(), 1, control: true);
        await say(bobGroup(), 2, at: seconds(1));

        await rig.receiver.pullLive(c1);

        final hidden = (await row(mid(1)))!;
        expect(hidden.state, StoredMessageState.removed);
        expect(hidden.content, isNull);
        expect(hidden.controlKind, StoredMessageControlKind.unknown);
        // The encryption moved on with it: the next message opens.
        expect(await groupState(), isNot(before));
        expect((await row(mid(2)))!.state, StoredMessageState.visible);
        expect(peerMessages, [mid(2)]);

        await bobSelfUpdate();
        expect(await rig.crypto.catchUp(c1), CatchUpResult.current);
        expect(processedCount(m.ciphertext), 1);
      });

      test('a message marked as a control that is one still applies', () async {
        await setUpJoined();
        await say(bobGroup(), 1);
        await say(
          bobGroup(),
          2,
          at: seconds(1),
          control: true,
          bytes: MlsEnvelopeBuilder.reaction(
            targetMessageId: mid(1),
            emoji: '👍',
            reportKey: reportKeyBytes,
          ).writeToBuffer(),
        );

        await rig.receiver.pullLive(c1);

        final reaction = (await row(mid(2)))!;
        expect(reaction.state, StoredMessageState.visible);
        expect(reaction.controlKind, StoredMessageControlKind.reaction);
        expect((await row(mid(1)))!.state, StoredMessageState.visible);
      });

      test('a stored id is skipped without an engine call', () async {
        await setUpJoined();
        final m = await say(bobGroup(), 1);
        await rig.receiver.pullLive(c1);
        expect(processedCount(m.ciphertext), 1);

        // The epoch's walk lists it again before bob's commit is applied.
        await bobSelfUpdate();
        expect(await rig.crypto.catchUp(c1), CatchUpResult.current);

        expect(processedCount(m.ciphertext), 1);
        expect((await row(mid(1)))!.state, StoredMessageState.visible);
      });

      test('an echo with the expected id and equal bytes completes its outbox '
          'row', () async {
        await setUpJoined();
        final m = await sayOwn(1, text: 'sent by me');
        await putOutbox(
          expectedId: mid(1),
          ciphertext: Uint8List.fromList(m.ciphertext),
          content: messageBytes('sent by me'),
        );

        await rig.receiver.pullLive(c1);

        final stored = (await row(mid(1)))!;
        expect(stored.mine, isTrue);
        expect(stored.state, StoredMessageState.visible);
        expect(stored.content, messageBytes('sent by me'));
        expect(stored.check, StoredMessageCheck.ok);
        expect(rigEq(stored.senderDeviceId!, rig.device.deviceId), isTrue);
        expect(stored.createdAtMicros, t0.microsecondsSinceEpoch);
        expect((await rig.device.vault.outbox()).items, isEmpty);
        expect(processedCount(m.ciphertext), 0);
      });

      test('the expected id with other bytes is not an echo', () async {
        await setUpJoined();
        await say(bobGroup(), 1, text: 'from bob');
        await putOutbox(
          expectedId: mid(1),
          ciphertext: Uint8List.fromList([1, 2, 3]),
          content: messageBytes('other'),
        );

        await rig.receiver.pullLive(c1);

        final stored = (await row(mid(1)))!;
        expect(stored.mine, isFalse);
        expect(stored.content, messageBytes('from bob'));
        expect((await rig.device.vault.outbox()).items, hasLength(1));
      });
    });

    group('own leaf (C3, R7)', () {
      test(
        'own leaf without from_self is skipped and counted, no row',
        () async {
          await setUpJoined();
          final m = await sayOwn(1, fromSelf: false);

          await rig.receiver.pullLive(c1);

          expect(processedCount(m.ciphertext), 1);
          expect(await row(mid(1)), isNull);
          expect(rig.receiver.forgeriesSkipped, 1);
          expect((await sync()).epochMustAdvance, isFalse);
        },
      );

      test(
        'own leaf with from_self, no stored id, no outbox row and no sent '
        'digest is a lost send: undecryptable row and epoch must advance',
        () async {
          await setUpJoined();
          final before = await groupState();
          await sayOwn(1);

          await rig.receiver.pullLive(c1);

          final m = (await row(mid(1)))!;
          expect(m.state, StoredMessageState.undecryptable);
          expect(m.mine, isTrue);
          expect(m.content, isNull);
          expect((await sync()).epochMustAdvance, isTrue);
          expect(rig.receiver.forgeriesSkipped, 0);
          expect(await groupState(), before);
        },
      );

      test('own leaf with from_self whose digest is in the sent log is '
          'skipped', () async {
        await setUpJoined();
        final m = await sayOwn(1);
        await rig.device.vault.transaction(
          (tx) => tx.addSent(
            c1,
            const MlsPair(1, 1),
            sentDigest(Uint8List.fromList(m.ciphertext)),
          ),
        );

        await rig.receiver.pullLive(c1);

        expect(await row(mid(1)), isNull);
        expect((await sync()).epochMustAdvance, isFalse);
        expect(rig.receiver.forgeriesSkipped, 0);
      });

      test('own leaf not marked from_self is never a lost send', () async {
        await setUpJoined();
        await sayOwn(1, fromSelf: false);

        await rig.receiver.pullLive(c1);

        expect(await row(mid(1)), isNull);
        expect((await sync()).epochMustAdvance, isFalse);
      });

      test(
        'own leaf with from_self whose id is already stored is skipped',
        () async {
          await setUpJoined();
          final m = await sayOwn(1);
          await rig.device.vault.transaction(
            (tx) => tx.putMessage(
              StoredMessage(
                conversationId: c1,
                messageId: mid(1),
                createdAtMicros: t0.microsecondsSinceEpoch,
                mine: true,
                state: StoredMessageState.visible,
                generation: 1,
                epoch: 1,
                content: messageBytes('mine'),
              ),
            ),
          );

          await rig.receiver.pullLive(c1);

          expect(processedCount(m.ciphertext), 0);
          expect((await row(mid(1)))!.state, StoredMessageState.visible);
          expect((await sync()).epochMustAdvance, isFalse);
        },
      );

      test('own leaf with from_self whose id an outbox row expects with other '
          'bytes is skipped', () async {
        await setUpJoined();
        await sayOwn(1);
        await putOutbox(
          expectedId: mid(1),
          ciphertext: Uint8List.fromList([1, 2, 3]),
          content: messageBytes('other'),
        );

        await rig.receiver.pullLive(c1);

        expect(await row(mid(1)), isNull);
        expect((await sync()).epochMustAdvance, isFalse);
        expect((await rig.device.vault.outbox()).items, hasLength(1));
      });

      test('a replayed peer message under a new id is an undecryptable row, '
          'not a lost send', () async {
        await setUpJoined();
        final m = await say(bobGroup(), 1);
        await rig.receiver.pullLive(c1);
        rig.server.addMessage(
          m.deepCopy()
            ..id = mid(2)
            ..fromSelf = true
            ..createdAt = ts.Timestamp.fromDateTime(t0.add(seconds(1))),
        );

        await rig.receiver.pullLive(c1);

        final replay = (await row(mid(2)))!;
        expect(replay.state, StoredMessageState.undecryptable);
        expect(replay.mine, isFalse);
        expect((await sync()).epochMustAdvance, isFalse);
      });
    });

    group('rows without an engine call', () {
      test('a swept message is an undecryptable row', () async {
        await setUpJoined();
        rig.server.addMessage(
          pb.Message(
            id: mid(1),
            conversationId: c1,
            fromSelf: true,
            state: MessageState.MESSAGE_STATE_VISIBLE,
            createdAt: ts.Timestamp.fromDateTime(t0),
            mlsGeneration: Int64(1),
            mlsEpoch: Int64(1),
            ciphertextRemoved: true,
          ),
        );

        await rig.receiver.pullLive(c1);

        final m = (await row(mid(1)))!;
        expect(m.state, StoredMessageState.undecryptable);
        expect(m.mine, isFalse);
        expect(rig.device.engine.processed, isEmpty);
      });

      test('a message of an epoch before the join is skipped', () async {
        await setUpJoined();
        rig.server.addMessage(
          pb.Message(
            id: mid(1),
            conversationId: c1,
            state: MessageState.MESSAGE_STATE_VISIBLE,
            createdAt: ts.Timestamp.fromDateTime(t0),
            ciphertext: [1, 2, 3, 4],
            reportCommitment: List.filled(32, 1),
            mlsGeneration: Int64(1),
            mlsEpoch: Int64(0),
          ),
        );

        await rig.receiver.pullLive(c1);

        expect(await row(mid(1)), isNull);
        expect(rig.device.engine.processed, isEmpty);
      });

      test('a message of an earlier pair is undecryptable without an engine '
          'call, whatever from_self says', () async {
        await setUpJoined();
        await bobSelfUpdate();
        expect(await rig.crypto.catchUp(c1), CatchUpResult.current);
        // The fast path (a saved token, an ended open walk) processes probe
        // pages; walks list the current pair only.
        await prime();
        rig.device.engine.processed.clear();
        // Listed live only after the epoch was closed.
        rig.server.addMessage(
          pb.Message(
            id: mid(1),
            conversationId: c1,
            fromSelf: true,
            state: MessageState.MESSAGE_STATE_VISIBLE,
            createdAt: ts.Timestamp.fromDateTime(t0),
            ciphertext: [1, 2, 3, 4],
            reportCommitment: List.filled(32, 1),
            mlsGeneration: Int64(1),
            mlsEpoch: Int64(1),
          ),
        );

        await rig.receiver.pullLive(c1);

        final m = (await row(mid(1)))!;
        expect(m.state, StoredMessageState.undecryptable);
        expect(m.mine, isFalse);
        expect(rig.device.engine.processed, isEmpty);
      });

      test('REMOVED and DELETED_ACCOUNT clear a stored copy and store nothing '
          'new', () async {
        for (final (state, name) in [
          (MessageState.MESSAGE_STATE_REMOVED, StoredMessageState.removed),
          (
            MessageState.MESSAGE_STATE_DELETED_ACCOUNT,
            StoredMessageState.deletedAccount,
          ),
        ]) {
          await setUpJoined();
          // An older since token stays valid after the takedown (Task 13
          // turned the rig's default on; this test reads the change list).
          rig.server.takedownRetiresSince = false;
          await say(bobGroup(), 1);
          await rig.receiver.pullLive(c1);
          expect((await row(mid(1)))!.state, StoredMessageState.visible);
          final never = await say(bobGroup(), 2, at: seconds(1));
          rig.server
            ..tombstone(c1, mid(1), state)
            ..tombstone(c1, mid(2), state);

          await rig.receiver.pullLive(c1);

          final m = (await row(mid(1)))!;
          expect(m.state, name);
          expect(m.content, isNull);
          expect(await row(mid(2)), isNull);
          expect(processedCount(never.ciphertext), 0);
          final refused = rig.server.refusedAcks.length;
          final unexpected = [...rig.unexpected];
          await rig.dispose();
          expect(refused, 0);
          expect(unexpected, isEmpty);
        }
        // The shared tearDown disposes the last rig again.
        await setUpJoined();
      });
    });

    group('engine answers', () {
      test('a sender that is not a pinned member is an undecryptable row and '
          'the group state is not changed', () async {
        await setUpJoined();
        await rig.device.vault.transaction((tx) => tx.deleteMember(c1, bob.id));
        final before = await groupState();
        await say(bobGroup(), 1);

        await rig.receiver.pullLive(c1);

        final m = (await row(mid(1)))!;
        expect(m.state, StoredMessageState.undecryptable);
        expect(m.mine, isFalse);
        expect(await groupState(), before);
      });

      test('a commit listed as a message is an undecryptable row and changes '
          'no group state', () async {
        await setUpJoined();
        final g = bobGroup();
        final c = await bob.engine.selfUpdate(bob.state, g.state);
        rig.server.addMessage(
          pb.Message(
            id: mid(1),
            conversationId: c1,
            state: MessageState.MESSAGE_STATE_VISIBLE,
            createdAt: ts.Timestamp.fromDateTime(t0),
            ciphertext: c.commit,
            reportCommitment: List.filled(32, 1),
            mlsGeneration: Int64(1),
            mlsEpoch: Int64(1),
          ),
        );
        final before = await groupState();

        await rig.receiver.pullLive(c1);

        expect((await row(mid(1)))!.state, StoredMessageState.undecryptable);
        expect(await groupState(), before);
        expect((await rig.device.vault.group(c1, 1))!.epoch, 1);
      });

      test('bad input is an undecryptable row and the group state is not '
          'changed', () async {
        await setUpJoined();
        final m = await say(bobGroup(), 1);
        final before = await groupState();
        rig.device.engine.failNext['process'] = const MlsException(
          MlsErrorCode.badInput,
          'x',
        );

        await rig.receiver.pullLive(c1);

        expect(processedCount(m.ciphertext), 1);
        expect((await row(mid(1)))!.state, StoredMessageState.undecryptable);
        expect(await groupState(), before);
      });

      test('an unavailable engine stops the batch and the same message is '
          'processed on the next pull', () async {
        await setUpJoined();
        final m1 = await say(bobGroup(), 1);
        await say(bobGroup(), 2, at: seconds(1));
        rig.device.engine.failNext['process'] = const MlsException(
          MlsErrorCode.unavailable,
          'x',
        );

        await rig.receiver.pullLive(c1);

        expect(await row(mid(1)), isNull);
        expect(await row(mid(2)), isNull);
        expect((await sync()).sinceToken, '');

        rig.clock.advance(kEngineBackoff);
        await rig.receiver.pullLive(c1);

        expect(processedCount(m1.ciphertext), 2);
        expect((await row(mid(1)))!.state, StoredMessageState.visible);
        expect((await row(mid(2)))!.state, StoredMessageState.visible);
        expect((await sync()).sinceToken, isNotEmpty);
      });

      test('the group state and the message row are written in one '
          'transaction', () async {
        await setUpJoined();
        await say(bobGroup(), 1);
        final before = await groupState();
        // The group state is written first in the transaction, then the row.
        rig.device.cipher.failSeal = (label) =>
            label.startsWith('vault_messages.');

        await rig.receiver.pullLive(c1);

        expect(await groupState(), before);
        rig.device.cipher.failSeal = null;
        expect(await row(mid(1)), isNull);
        expect((await sync()).sinceToken, '');

        await rig.receiver.pullLive(c1);

        expect((await row(mid(1)))!.state, StoredMessageState.visible);
        expect(await groupState(), isNot(before));
      });
    });

    group('order and epochs', () {
      test("an epoch's messages are decrypted in the ordered listing's "
          'created_at then id order', () async {
        await setUpJoined();
        final g = bobGroup();
        final a = await say(g, 3, at: seconds(0));
        final b = await say(g, 1, at: seconds(5));
        final c = await say(g, 2, at: seconds(5));
        // (A page out of that order is discarded: see the order check tests.)
        await bobSelfUpdate();
        rig.device.engine.processed.clear();

        expect(await rig.crypto.catchUp(c1), CatchUpResult.current);

        final order = [
          for (final w in rig.device.engine.processed)
            for (final m in [a, b, c])
              if (rigEq(w, m.ciphertext)) m.id,
        ];
        expect(order, [mid(3), mid(1), mid(2)]);
        for (final id in [mid(1), mid(2), mid(3)]) {
          expect((await row(id))!.state, StoredMessageState.visible);
        }
      });

      test('a message of a later pair triggers catch-up first', () async {
        await setUpJoined();
        // The fast path needs a saved token and an ended open walk.
        await prime();
        final before = await say(bobGroup(), 1);
        await bobSelfUpdate();
        final after = await say(bobGroup(), 2, at: seconds(1));
        rig.server.calls.clear();
        rig.device.engine.processed.clear();

        await rig.receiver.pullLive(c1);

        expect((await rig.device.vault.group(c1, 1))!.epoch, 2);
        expect((await row(mid(1)))!.state, StoredMessageState.visible);
        expect((await row(mid(2)))!.state, StoredMessageState.visible);
        final commitAt = rig.server.calls.indexOf('listConversationCommits');
        expect(
          commitAt,
          greaterThan(rig.server.calls.indexOf('listMlsMessages')),
        );
        // The epoch-1 message once, then the commit, then the epoch-2 message
        // (by the new pair's open walk).
        expect(processedCount(before.ciphertext), 1);
        expect(
          rigEq(rig.device.engine.processed.last, after.ciphertext),
          isTrue,
        );
        // The batch stopped without saving; the next fast path saves it.
        await rig.receiver.pullLive(c1);
        expect(rig.contexts.of(c1).livePulledAt, const MlsPair(1, 2));
      });

      test(
        'messages at or before cleared_at are processed and not stored',
        () async {
          await setUpJoined();
          final g = bobGroup();
          final m1 = await say(g, 1, at: seconds(0));
          final m2 = await say(g, 2, at: seconds(10));
          await say(g, 3, at: seconds(20));
          rig.server.clearedAt[c1] = t0.add(seconds(10));
          // cleared_at is in the past now (a future value is ignored).
          rig.clock.advance(seconds(30));
          await bobSelfUpdate();

          expect(await rig.crypto.catchUp(c1), CatchUpResult.current);

          expect(processedCount(m1.ciphertext), 1);
          expect(processedCount(m2.ciphertext), 1);
          expect(await row(mid(1)), isNull);
          expect(await row(mid(2)), isNull);
          expect((await row(mid(3)))!.state, StoredMessageState.visible);
          expect(
            (await sync()).clearedAtMicros,
            t0.add(seconds(10)).microsecondsSinceEpoch,
          );
        },
      );

      test(
        'a refused epoch page token starts the listing again once',
        () async {
          await setUpJoined();
          final g = bobGroup();
          for (var i = 1; i <= 60; i++) {
            await say(g, i, at: seconds(i));
          }
          rig.server.refuseEpochPageTokens = 1;
          await bobSelfUpdate();

          // The sink lists 2 pages a hold: page 1, then the refused token; the
          // walk restarts from the start (its stored cursor) and the next pass
          // finishes it.
          expect(await rig.crypto.catchUp(c1), CatchUpResult.interrupted);
          expect((await receiveRecord()).close!.t, '');
          await rig.receiver.pullLive(c1);
          expect(await rig.crypto.catchUp(c1), CatchUpResult.current);

          for (var i = 1; i <= 60; i++) {
            expect((await row(mid(i)))!.state, StoredMessageState.visible);
          }
        },
      );

      test('a third refused page token in a run stops the walk and the commit '
          'waits', () async {
        await setUpJoined();
        final g = bobGroup();
        for (var i = 1; i <= 60; i++) {
          await say(g, i, at: seconds(i));
        }
        rig.server.refuseEpochPageTokens = 3;
        await bobSelfUpdate();

        expect(await rig.crypto.catchUp(c1), CatchUpResult.interrupted);
        final out = await rig.receiver.pullLive(c1);
        expect(out.kind, ReceiveOutcomeKind.stopped);
        expect(rig.contexts.of(c1).walkRestarts, 3);
        expect(await rig.crypto.catchUp(c1), CatchUpResult.interrupted);

        expect((await rig.device.vault.group(c1, 1))!.epoch, 1);
        expect(
          await rig.receiver.epochWalkDone(c1, const MlsPair(1, 1)),
          false,
        );
      });

      test('the restart count of a walk is reset once a listing reaches its '
          'end', () async {
        await setUpJoined();
        await sayMany(1, 120, start: const Duration(minutes: -10));
        rig.server.refuseEpochPageTokens = 2;

        await rig.receiver.pullLive(c1, priority: BudgetPriority.user);

        expect((await row(mid(120)))!.state, StoredMessageState.visible);
        expect(rig.contexts.of(c1).walkRestarts, 0);

        // Later in the same (long) run: one more refused token restarts the
        // walk again instead of backing off.
        await sayMany(121, 2, start: seconds(1));
        rig.server.livePageSize = 1;
        rig.server.refuseEpochPageTokens = 1;
        final out = await rig.receiver.pullLive(
          c1,
          priority: BudgetPriority.user,
        );

        expect(out.kind, isNot(ReceiveOutcomeKind.stopped));
        expect((await row(mid(122)))!.state, StoredMessageState.visible);
      });

      test(
        'a server that refuses every continuation token still backs off',
        () async {
          await setUpJoined();
          await sayMany(1, 120, start: const Duration(minutes: -10));
          rig.server.refuseEpochPageTokens = 1000;

          final out = await rig.receiver.pullLive(
            c1,
            priority: BudgetPriority.user,
          );

          // Page 1, then refused, twice restarted, then the backoff.
          expect(out.kind, ReceiveOutcomeKind.stopped);
          expect(epochCalls(), 6);
          expect(rig.contexts.of(c1).walkRestarts, 3);
          rig.server.calls.clear();
          expect(
            (await rig.receiver.pullLive(c1)).kind,
            ReceiveOutcomeKind.stopped,
          );
          expect(epochCalls(), 0);
        },
      );

      test(
        'past the restart cap the next attempt lists from the start',
        () async {
          await setUpJoined();
          await sayMany(1, 120, start: const Duration(minutes: -10));
          rig.server.refuseEpochPageTokens = 1000;

          final out = await rig.receiver.pullLive(
            c1,
            priority: BudgetPriority.user,
          );

          expect(out.kind, ReceiveOutcomeKind.stopped);
          expect(rig.contexts.of(c1).walkRestarts, 3);
          // The refused token is not kept past the cap.
          expect((await receiveRecord()).open!.t, '');

          // The server accepts tokens again: after the backoff the walk lists
          // from the start, never the refused token again.
          rig.server.refuseEpochPageTokens = 0;
          rig.server.epochRequests.clear();
          rig.clock.advance(const Duration(hours: 1));
          await rig.receiver.pullLive(c1, priority: BudgetPriority.user);

          expect(orderedTokens(const MlsPair(1, 1)).first, '');
          for (var i = 1; i <= 120; i++) {
            expect((await row(mid(i)))!.state, StoredMessageState.visible);
          }
        },
      );

      test(
        'a page whose record went stale under its last message is discarded, '
        'not counted as applied',
        () async {
          await setUpJoined();
          await sayMany(1, 2, start: const Duration(minutes: -10));
          // While the page's first message is decrypted, another writer moves
          // the open walk's cursor: the last message's record update is stale.
          final engine = rig.device.engine;
          engine.onProcessCall[engine.processed.length + 1] = () async {
            final r = await receiveRecord();
            await putReceiveRecord(
              r.copyWith(open: r.open!.copyWith(t: 'moved')),
            );
          };
          final serial = rig.contexts.of(c1).serial;

          await rig.receiver.pullLive(c1);

          expect(rig.contexts.of(c1).discardedPages, 1);
          // The stale page was listed again from the moved cursor (refused, so
          // from the start), never treated as finished.
          expect(orderedTokens(const MlsPair(1, 1)), contains('moved'));
          expect(rig.contexts.of(c1).serial, greaterThan(serial));
          for (var i = 1; i <= 2; i++) {
            expect((await row(mid(i)))!.state, StoredMessageState.visible);
          }
        },
      );

      test('completing an epoch twice stores the same rows and decrypts '
          'nothing again', () async {
        await setUpJoined();
        final g = bobGroup();
        await say(g, 1);
        await sayOwn(2, fromSelf: false, at: seconds(1));
        await say(g, 3, at: seconds(2));
        Future<void> complete() => rig.locks.run(
          c1,
          () => rig.receiver.completeEpoch(
            c1,
            const MlsPair(1, 1),
            priority: BudgetPriority.user,
          ),
        );

        await complete();
        final dump = await rig.dump();
        final processed = rig.device.engine.processed.length;
        await complete();

        expect(await rig.dump(), dump);
        // Stored ids are skipped, and the forgery met this run is not given
        // to the engine again (nor counted again).
        expect(rig.device.engine.processed.length, processed);
        expect(rig.receiver.forgeriesSkipped, 1);
      });

      test('an epoch marked undecryptable stores an undecryptable row for each '
          'message not stored, with no engine call', () async {
        await setUpJoined();
        final g = bobGroup();
        await say(g, 1);
        await rig.receiver.pullLive(c1);
        await say(g, 2, at: seconds(1));
        rig.device.engine.processed.clear();

        await rig.locks.run(
          c1,
          () => rig.receiver.markEpochUndecryptable(
            c1,
            const MlsPair(1, 1),
            priority: BudgetPriority.user,
          ),
        );

        expect((await row(mid(1)))!.state, StoredMessageState.visible);
        final m = (await row(mid(2)))!;
        expect(m.state, StoredMessageState.undecryptable);
        expect(m.mine, isFalse);
        expect(rig.device.engine.processed, isEmpty);
      });
    });

    group('live pull', () {
      test('a since answer with nothing new and no since token keeps the '
          'stored token and completes', () async {
        await setUpJoined();
        await say(bobGroup(), 1);
        await rig.receiver.pullLive(c1);
        final token = (await sync()).sinceToken;
        expect(token, isNotEmpty);
        rig.contexts.of(c1).livePulledAt = null;
        // An all-default answer: no messages, no token, no gap.
        rig.server.rewriteLive = (_) => pb.ListMessagesResponse();
        rig.server.calls.clear();

        await rig.receiver.pullLive(c1);

        expect((await sync()).sinceToken, token);
        // Not taken for a retired token: no walk from the first page.
        expect(
          rig.server.calls.where((c) => c == 'listMlsMessages'),
          hasLength(1),
        );
        expect(rig.contexts.of(c1).livePulledAt, const MlsPair(1, 1));
        expect((await row(mid(1)))!.state, StoredMessageState.visible);
      });

      test('a server time out of range is stored at time 0 and a cleared_at '
          'out of range is ignored, never an error', () async {
        await setUpJoined();
        await prime();
        await say(bobGroup(), 2);
        // Out of range, not a date: 2^53 microseconds is about 9.0e9 s.
        final far = ts.Timestamp()..seconds = Int64(10) * Int64(1000000000000);
        // The live batch (it records no listing position) gets the message at
        // a time beyond what the client holds. An epoch page with such a time
        // is refused instead (the order check): see the order check group.
        rig.server.rewriteLive = (real) {
          final out = real.deepCopy();
          for (final m in out.messages) {
            m.createdAt = far;
          }
          return out;
        };
        // Every epoch page carries a cleared_at beyond it too.
        rig.server.rewriteEpoch = (real) => real.deepCopy()..clearedAt = far;

        await rig.receiver.pullLive(c1);

        final m = (await row(mid(2)))!;
        expect(m.state, StoredMessageState.visible);
        expect(m.createdAtMicros, 0);

        await bobSelfUpdate();
        rig.server.epochRequests.clear();
        expect(await rig.crypto.catchUp(c1), CatchUpResult.current);
        // The catch-up's sink listed at least one page with that cleared_at.
        expect(rig.server.epochRequests, isNotEmpty);
        expect((await sync()).clearedAtMicros, isNull);
      });

      test('a later generation with no welcome stops the batch, and an unheld '
          'welcome poll runs after the lock is released', () async {
        await setUpJoined();
        // The fast path needs a saved token and an ended open walk.
        final token = await prime();
        rig.contexts.of(c1).livePulledAt = null;
        rig.server.addCommit(
          c1,
          const MlsPair(2, 0),
          rigBytes('a commit of generation 2'),
          fromUser: 'user-b',
        );
        rig.server.addMessage(
          pb.Message(
            id: mid(1),
            conversationId: c1,
            state: MessageState.MESSAGE_STATE_VISIBLE,
            createdAt: ts.Timestamp.fromDateTime(t0),
            ciphertext: [1, 2, 3, 4],
            reportCommitment: List.filled(32, 1),
            mlsGeneration: Int64(2),
            mlsEpoch: Int64(1),
          ),
        );
        rig.server.calls.clear();

        await rig.receiver.pullLive(c1);

        // Catch-up's held poll, then the unheld one after the pull.
        expect(
          rig.server.calls.where((c) => c == 'listWelcomes'),
          hasLength(2),
        );
        expect(rig.server.calls.last, 'listWelcomes');
        expect(await row(mid(1)), isNull);
        expect((await sync()).sinceToken, token);
        expect(rig.contexts.of(c1).livePulledAt, isNull);
        expect(rig.device.engine.processed, isEmpty);
      });

      test('the since token is saved with the batch and nothing reaches '
          'MessagingStore', () async {
        await setUpJoined();
        rig.messaging.noted.clear();
        await say(bobGroup(), 1);

        await rig.receiver.pullLive(c1);

        final token = (await sync()).sinceToken;
        expect(token, isNotEmpty);
        expect((await row(mid(1))), isNotNull);
        // The rig's repository throws for every MessagingStore method; the
        // pull used only listMlsMessages (and nothing was noted).
        expect(rig.messaging.noted, isEmpty);
        expect(
          rig.server.calls.where((c) => c == 'listMlsMessages'),
          isNotEmpty,
        );

        // The next pull sends the stored token: only the new message comes.
        await say(bobGroup(), 2, at: seconds(1));
        rig.device.engine.processed.clear();
        await rig.receiver.pullLive(c1);
        expect(rig.device.engine.processed, hasLength(1));
        expect((await sync()).sinceToken, isNot(token));
      });

      test('a completed live pull records its pair and an interrupted one does '
          'not', () async {
        await setUpJoined();
        final context = rig.contexts.of(c1);
        expect(context.livePulledAt, isNull);
        expect(context.syncedSinceStart, isFalse);
        await say(bobGroup(), 1);
        rig.device.engine.failNext['process'] = const MlsException(
          MlsErrorCode.unavailable,
          'x',
        );

        await rig.receiver.pullLive(c1);

        expect(context.livePulledAt, isNull);
        expect(context.syncedSinceStart, isFalse);

        rig.clock.advance(kEngineBackoff);
        await rig.receiver.pullLive(c1);

        expect(context.livePulledAt, const MlsPair(1, 1));
        expect(context.syncedSinceStart, isTrue);

        // A gapped probe page: recorded only once the open walk ended and its
        // token was saved (rule 2).
        context
          ..livePulledAt = null
          ..syncedSinceStart = false;
        await sayMany(2, 3, start: seconds(1));
        rig.server.livePageSize = 1;
        rig.device.engine.failProcessCall[rig.device.engine.processed.length +
            1] = const MlsException(
          MlsErrorCode.unavailable,
          'x',
        );
        await rig.receiver.pullLive(c1);
        expect(context.livePulledAt, isNull);
        rig.clock.advance(kEngineBackoff);
        await rig.receiver.pullLive(c1);
        expect(context.livePulledAt, const MlsPair(1, 1));

        // The open walk for an older pair (a commit applied meanwhile, by
        // catch-up, which records nothing of the live pull): not recorded
        // until the new pair's walk ended.
        context
          ..livePulledAt = null
          ..syncedSinceStart = false;
        await bobSelfUpdate();
        expect(await rig.crypto.catchUp(c1), CatchUpResult.current);
        expect(context.livePulledAt, isNull);
        await say(bobGroup(), 9, at: seconds(9));
        rig.device.engine.failProcessCall[rig.device.engine.processed.length +
            1] = const MlsException(
          MlsErrorCode.unavailable,
          'x',
        );
        await rig.receiver.pullLive(c1);
        expect(context.livePulledAt, isNull);
        rig.clock.advance(kEngineBackoff);
        await rig.receiver.pullLive(c1);
        expect(context.livePulledAt, const MlsPair(1, 2));
        expect(context.syncedSinceStart, isTrue);
      });
    });

    group('cleared_at (R8)', () {
      test('applyClearedAtOnce deletes local copies up to cleared_at, once per '
          'run, and ignores a future value', () async {
        await setUpJoined();
        final g = bobGroup();
        await say(g, 1, at: seconds(0));
        await say(g, 2, at: seconds(10));
        await rig.receiver.pullLive(c1);
        rig.server.clearedAt[c1] = t0;
        rig.server.calls.clear();

        await rig.receiver.applyClearedAtOnce(c1);

        expect(await row(mid(1)), isNull);
        expect((await row(mid(2))), isNotNull);
        expect((await sync()).clearedAtMicros, t0.microsecondsSinceEpoch);
        expect(rig.server.calls, ['listEpochMessages']);

        // Once per run.
        rig.server.clearedAt[c1] = t0.add(seconds(10));
        await rig.receiver.applyClearedAtOnce(c1);
        expect((await row(mid(2))), isNotNull);
        expect(rig.server.calls, ['listEpochMessages']);

        // A new run with a value in the future: nothing is deleted.
        rig.contexts.clear();
        rig.server.clearedAt[c1] = rig.clock.now().add(
          const Duration(hours: 1),
        );
        await rig.receiver.applyClearedAtOnce(c1);
        expect((await row(mid(2))), isNotNull);
        expect((await sync()).clearedAtMicros, t0.microsecondsSinceEpoch);
      });

      test('applyClearedAtOnce lists without the lock', () async {
        await setUpJoined();
        final held = <bool>[];
        rig.server.onCall = (c) async {
          if (c == 'listEpochMessages') held.add(rig.locks.isHeld(c1));
        };
        rig.server.clearedAt[c1] = t0;

        await rig.receiver.applyClearedAtOnce(c1);

        expect(held, [false]);
        expect((await sync()).clearedAtMicros, t0.microsecondsSinceEpoch);
      });
    });

    // ---------------------------------------------------------------------
    // Step 2a: the failure rule (§7), the deferred record, the placeholder.

    const internal = MlsException(MlsErrorCode.internal, 'x');
    const deadline = MlsException(MlsErrorCode.deadline, 'x');
    const unavailable = MlsException(MlsErrorCode.unavailable, 'x');

    RigEngine engine() => rig.device.engine;

    /// The stored deferred record.
    Future<DeferredRecord> deferred() async =>
        (await DeferredRecords().read(rig.device.vault, c1)).record;

    Future<List<String>> deferredIds() async => [
      for (final i in (await deferred()).items) i.id,
    ];

    /// Stores [r] as the deferred record (as a transaction would leave it).
    Future<void> putDeferred(DeferredRecord r) => rig.device.vault.transaction(
      (tx) => DeferredRecords().putIn(tx, c1, r),
    );

    /// Every `process` call with [m]'s bytes fails with [e].
    void failAlways(pb.Message m, MlsException e) =>
        engine().failWireAlways[RigEngine.key(m.ciphertext)] = e;

    /// The next `process` calls with [m]'s bytes fail with [errors], in order.
    void failNext(pb.Message m, List<MlsException> errors) =>
        engine().failWire[RigEngine.key(m.ciphertext)] = [...errors];

    int count(String name) => engine().calls.where((c) => c == name).length;

    /// A new app run in the same process: the engine and the receiver resume.
    void resume() {
      engine().onAppResumed();
      rig.receiver.onAppResumed();
    }

    group('the failure rule on a fresh message (§7.2)', () {
      test('internal whose describe probe succeeds defers the message with a '
          'strike and the walk goes on', () async {
        await setUpJoined();
        final m1 = await say(bobGroup(), 1);
        await say(bobGroup(), 2, at: seconds(1));
        failNext(m1, [internal]);
        final before = await groupState();

        final out = await rig.receiver.pullLive(c1);

        expect(out.kind, ReceiveOutcomeKind.complete);
        expect(await row(mid(1)), isNull);
        expect((await row(mid(2)))!.state, StoredMessageState.visible);
        final item = (await deferred()).items.single;
        expect(item.id, mid(1));
        expect(item.pair, const MlsPair(1, 1));
        expect(item.at, t0.microsecondsSinceEpoch);
        expect(item.da, rig.clock.now().microsecondsSinceEpoch);
        expect(item.la, item.da);
        expect(item.ct, m1.ciphertext);
        expect(item.rc, m1.reportCommitment);
        expect(item.fs, isFalse);
        expect((item.k, item.cc, item.cu), (1, 0, 0));
        expect(item.ru, matches(RegExp(r'^[0-9a-f]{16}$')));
        // The probe ran on the group state the failure left untouched.
        expect(count('describe'), 1);
        expect(count('randomBytes'), 0);
        expect(await groupState(), isNot(before));
        expect((await sync()).sinceToken, isNotEmpty);
        expect(rig.changed, contains(c1));
        expect(rig.receiver.deferredCount, 1);

        // A walk never gives a deferred id to the engine again.
        await say(bobGroup(), 3, at: seconds(2));
        await rig.receiver.pullLive(c1);
        expect(processedCount(m1.ciphertext), 1);
        expect((await row(mid(3)))!.state, StoredMessageState.visible);
      });

      test('two adjacent internal failures with succeeding probes are both '
          'deferred and the walk goes on', () async {
        await setUpJoined();
        final m1 = await say(bobGroup(), 1);
        final m2 = await say(bobGroup(), 2, at: seconds(1));
        await say(bobGroup(), 3, at: seconds(2));
        failAlways(m1, internal);
        failAlways(m2, internal);

        final out = await rig.receiver.pullLive(c1);

        expect(out.kind, ReceiveOutcomeKind.complete);
        expect(await deferredIds(), [mid(1), mid(2)]);
        expect(await row(mid(1)), isNull);
        expect(await row(mid(2)), isNull);
        expect((await row(mid(3)))!.state, StoredMessageState.visible);
        expect(count('describe'), 2);
        expect(rig.contexts.of(c1).walkBackoffUntil, isNull);
      });

      test('internal whose describe and device probes fail stops the pass with '
          'no strike, no deferral and no row', () async {
        await setUpJoined();
        // The walks' own records are written first, so that the dump shows
        // only what the failure writes.
        await prime();
        final m1 = await say(bobGroup(), 1, at: seconds(1));
        await say(bobGroup(), 2, at: seconds(2));
        failAlways(m1, internal);
        engine().failAlways['describe'] = internal;
        engine().failAlways['randomBytes'] = internal;
        final before = await rig.dump();

        final out = await rig.receiver.pullLive(c1);

        expect(out.kind, ReceiveOutcomeKind.stopped);
        expect(out.until, rig.clock.now().add(kEngineBackoff));
        expect(await rig.dump(), before);
        expect(rig.receiver.breakerOpened, 1);
        // Not before the backoff; then the backoff doubles.
        final again = await rig.receiver.pullLive(c1);
        expect(again.kind, ReceiveOutcomeKind.stopped);
        expect(processedCount(m1.ciphertext), 1);
        rig.clock.advance(kEngineBackoff);
        final third = await rig.receiver.pullLive(c1);
        expect(third.until, rig.clock.now().add(kEngineBackoff * 2));
        expect(processedCount(m1.ciphertext), 2);
        expect(await rig.dump(), before);

        // Once the engine works again everything decrypts: nothing was lost.
        engine().failAlways.clear();
        engine().failWireAlways.clear();
        rig.clock.advance(kEngineBackoff * 2);
        await rig.receiver.pullLive(c1);
        expect((await row(mid(1)))!.state, StoredMessageState.visible);
        expect((await row(mid(2)))!.state, StoredMessageState.visible);
        expect(await deferredIds(), isEmpty);
      });

      test('unavailable stops the pass and counts no attempt', () async {
        await setUpJoined();
        await prime();
        final m1 = await say(bobGroup(), 1, at: seconds(1));
        await say(bobGroup(), 2, at: seconds(2));
        failNext(m1, [unavailable]);
        final before = await rig.dump();

        final out = await rig.receiver.pullLive(c1);

        expect(out.kind, ReceiveOutcomeKind.stopped);
        expect(out.until, rig.clock.now().add(kEngineBackoff));
        expect(await rig.dump(), before);
        // No probe either: the device is down.
        expect(count('describe'), 0);
        expect(count('randomBytes'), 0);

        // An unavailable answer from the describe probe is device-down too.
        failNext(m1, [internal]);
        engine().failNext['describe'] = unavailable;
        rig.clock.advance(kEngineBackoff);
        final second = await rig.receiver.pullLive(c1);
        expect(second.kind, ReceiveOutcomeKind.stopped);
        // The second device-level result in a row: the hold doubles.
        expect(second.until, rig.clock.now().add(kEngineBackoff * 2));
        expect(await rig.dump(), before);
        expect(count('randomBytes'), 0);

        rig.clock.advance(kEngineBackoff * 2);
        await rig.receiver.pullLive(c1);
        expect((await row(mid(1)))!.state, StoredMessageState.visible);
        expect(await deferredIds(), isEmpty);
      });

      test('a deadline whose describe probe fails is deferred unwitnessed and '
          'stops the pass, and the next pass goes on past it', () async {
        await setUpJoined();
        final m1 = await say(bobGroup(), 1);
        await say(bobGroup(), 2, at: seconds(1));
        failNext(m1, [deadline]);
        engine().failNext['describe'] = internal;
        engine().failNext['randomBytes'] = internal;

        final out = await rig.receiver.pullLive(c1);

        expect(out.kind, ReceiveOutcomeKind.stopped);
        expect(out.until, rig.clock.now().add(kEngineBackoff));
        final item = (await deferred()).items.single;
        expect((item.id, item.k, item.cc, item.cu), (mid(1), 0, 0, 1));
        expect(await row(mid(1)), isNull);
        expect(await row(mid(2)), isNull);
        expect((await sync()).sinceToken, '');
        expect(rig.changed, contains(c1));
        // The cursor passed nothing: the next pass lists the page again,
        // skips the deferred id and goes on.
        rig.clock.advance(kEngineBackoff);
        await rig.receiver.pullLive(c1);
        expect(processedCount(m1.ciphertext), 1);
        expect((await row(mid(2)))!.state, StoredMessageState.visible);
      });

      test('three group failures with a working engine make the message a row '
          'and the group is rowed for the run', () async {
        await setUpJoined();
        final m1 = await say(bobGroup(), 1);
        final m2 = await say(bobGroup(), 2, at: seconds(1));
        final m3 = await say(bobGroup(), 3, at: seconds(2));
        final state = await groupState();
        // The engine works (the device probe answers), this group state does
        // not.
        engine().failState[RigEngine.key(state)] = internal;

        final first = await rig.receiver.pullLive(c1);
        expect(first.kind, ReceiveOutcomeKind.stopped);
        expect(first.until, rig.clock.now().add(kEngineBackoff));
        expect((await receiveRecord()).gf!.n, 1);
        expect((await receiveRecord()).gf!.pair, const MlsPair(1, 1));
        expect(await row(mid(1)), isNull);
        expect(await deferredIds(), isEmpty);
        expect(count('randomBytes'), 1);

        rig.clock.advance(kEngineBackoff);
        final second = await rig.receiver.pullLive(c1);
        expect(second.kind, ReceiveOutcomeKind.stopped);
        // The wait doubles with the count (1 min, then 2).
        expect(second.until, rig.clock.now().add(kEngineBackoff * 2));
        expect((await receiveRecord()).gf!.n, 2);
        expect(await row(mid(1)), isNull);
        // Inside the wait a pass makes no engine call.
        rig.clock.advance(kEngineBackoff);
        final inside = await rig.receiver.pullLive(c1);
        expect(inside.until, second.until);
        expect(processedCount(m1.ciphertext), 2);

        rig.clock.advance(kEngineBackoff);
        final probes = count('describe');
        final third = await rig.receiver.pullLive(c1);
        expect(third.kind, ReceiveOutcomeKind.complete);
        expect((await receiveRecord()).gf!.n, kGroupFailuresMax);
        for (final n in [1, 2, 3]) {
          final r = (await row(mid(n)))!;
          expect(r.state, StoredMessageState.undecryptable);
          expect(r.mine, isFalse);
        }
        // Rowed for the run: the later failures of the group got no probe.
        expect(count('describe'), probes + 1);
        expect(processedCount(m1.ciphertext), 3);
        expect(processedCount(m2.ciphertext), 1);
        expect(processedCount(m3.ciphertext), 1);
        expect(await deferredIds(), isEmpty);
        expect(await groupState(), state);
      });

      test('a group failure count survives a restart', () async {
        await setUpJoined();
        await say(bobGroup(), 1);
        final state = await groupState();
        engine().failState[RigEngine.key(state)] = internal;
        await rig.receiver.pullLive(c1);
        rig.clock.advance(kEngineBackoff);
        await rig.receiver.pullLive(c1);
        expect((await receiveRecord()).gf!.n, 2);

        await rig.restart();
        // A strike counts only a minute or more after the last counted one,
        // whatever the app run (fix round 2): at once it is not counted.
        await rig.receiver.pullLive(c1);
        expect((await receiveRecord()).gf!.n, 2);
        expect(await row(mid(1)), isNull);

        await rig.restart();
        rig.clock.advance(kEngineBackoff);
        expect((await rig.receiver.pullLive(c1)).kind, isNotNull);
        expect((await receiveRecord()).gf!.n, kGroupFailuresMax);
        expect((await row(mid(1)))!.state, StoredMessageState.undecryptable);
      });

      test('three group failures within the same minute across three app '
          'resumes count once', () async {
        await setUpJoined();
        // The walks' own records are written first, so that the dump shows
        // only what a failure writes.
        await prime();
        final m1 = await say(bobGroup(), 1, at: seconds(1));
        final state = await groupState();
        engine().failState[RigEngine.key(state)] = internal;
        final t1 = rig.clock.now();

        final first = await rig.receiver.pullLive(c1);
        expect(first.kind, ReceiveOutcomeKind.stopped);
        expect((await receiveRecord()).gf!.n, 1);

        // Each resume clears the conversation's hold, so the engine is tried
        // again at once; the strike is not counted and nothing is written.
        for (var i = 0; i < 2; i++) {
          resume();
          rig.clock.advance(seconds(20));
          final before = await rig.dump();
          final out = await rig.receiver.pullLive(c1);
          expect(out.kind, ReceiveOutcomeKind.stopped);
          expect(out.until, rig.clock.now().add(kEngineBackoff));
          expect(await rig.dump(), before);
        }
        expect(processedCount(m1.ciphertext), 3);
        final gf = (await receiveRecord()).gf!;
        expect((gf.n, gf.at), (1, t1.microsecondsSinceEpoch));
        expect(await row(mid(1)), isNull);
        expect(rig.contexts.of(c1).groupBroken, isEmpty);

        // A minute after the counted strike the next one counts.
        resume();
        rig.clock.advance(seconds(20));
        await rig.receiver.pullLive(c1);
        expect((await receiveRecord()).gf!.n, 2);
        expect(
          (await receiveRecord()).gf!.at,
          t1.add(kEngineBackoff).microsecondsSinceEpoch,
        );
        expect(await row(mid(1)), isNull);
      });

      test('a group whose describe fails is still broken at the third '
          'strike', () async {
        await setUpJoined();
        final m1 = await say(bobGroup(), 1);
        final m2 = await say(bobGroup(), 2, at: seconds(1));
        final state = await groupState();
        // `describe` itself fails for this group state while the device
        // probe answers: the design's group-level rule (§7.2), unchanged.
        engine().failState[RigEngine.key(state)] = internal;

        await rig.receiver.pullLive(c1);
        rig.clock.advance(kEngineBackoff);
        await rig.receiver.pullLive(c1);
        expect((await receiveRecord()).gf!.n, 2);
        expect(await rig.device.vault.messages(c1, limit: 10), isEmpty);

        rig.clock.advance(kEngineBackoff * 2);
        final probes = count('describe');
        final third = await rig.receiver.pullLive(c1);

        expect(third.kind, ReceiveOutcomeKind.complete);
        expect((await receiveRecord()).gf!.n, kGroupFailuresMax);
        expect(rig.contexts.of(c1).groupBroken, hasLength(1));
        // The group is rowed for the run: the next failing message is a row
        // at once, with no probe.
        expect((await row(mid(1)))!.state, StoredMessageState.undecryptable);
        expect((await row(mid(2)))!.state, StoredMessageState.undecryptable);
        expect(count('describe'), probes + 1);
        expect(processedCount(m1.ciphertext), 3);
        expect(processedCount(m2.ciphertext), 1);
      });

      test('a process success in the group clears its failure count', () async {
        await setUpJoined();
        final m1 = await say(bobGroup(), 1);
        final state = await groupState();
        engine().failState[RigEngine.key(state)] = internal;
        await rig.receiver.pullLive(c1);
        expect((await receiveRecord()).gf!.n, 1);
        engine().failState.clear();

        rig.clock.advance(kEngineBackoff);
        expect(
          (await rig.receiver.pullLive(c1)).kind,
          ReceiveOutcomeKind.complete,
        );

        expect((await receiveRecord()).gf, isNull);
        expect((await row(mid(1)))!.state, StoredMessageState.visible);
        expect(processedCount(m1.ciphertext), 2);
      });

      test('a failing message on the fast path is deferred and the since token '
          'is saved past it', () async {
        await setUpJoined();
        final token = await prime();
        final m1 = await say(bobGroup(), 1, at: seconds(1));
        await say(bobGroup(), 2, at: seconds(2));
        failNext(m1, [internal]);
        final calls = epochCalls();

        final out = await rig.receiver.pullLive(c1);

        expect(out.kind, ReceiveOutcomeKind.complete);
        expect(epochCalls(), calls);
        expect(await deferredIds(), [mid(1)]);
        expect((await row(mid(2)))!.state, StoredMessageState.visible);
        expect((await sync()).sinceToken, isNot(token));
      });

      test('a report commitment longer than the record holds is deferred as '
          'empty, so the record stays readable', () async {
        await setUpJoined();
        final m1 = await say(
          bobGroup(),
          1,
          commitment: Uint8List(kMaxDeferredCommitmentBytes + 1),
        );
        failNext(m1, [internal]);

        await rig.receiver.pullLive(c1);

        expect((await deferred()).items.single.rc, isEmpty);
        expect(rig.unexpected, isEmpty);
      });
    });

    /// An item as another run left it: not attempted in this run; its last
    /// attempt [ago] before now.
    DeferredItem heldItem(
      int n, {
      List<int> ct = const [9, 9, 9],
      MlsPair pair = const MlsPair(1, 1),
      int k = 1,
      int cc = 0,
      int cu = 0,
      Duration ago = Duration.zero,
      int? at,
      int? da,
    }) {
      final now = rig.clock.now().microsecondsSinceEpoch;
      return DeferredItem(
        id: mid(n),
        pair: pair,
        at: at ?? now,
        da: da ?? now,
        ct: Uint8List.fromList(ct),
        rc: Uint8List.fromList(List.filled(32, 1)),
        fs: false,
        k: k,
        cc: cc,
        cu: cu,
        la: now - ago.inMicroseconds,
        ru: 'bbbbbbbbbbbbbbbb',
      );
    }

    /// A later run, past the retry spacing.
    void nextRun() {
      resume();
      rig.clock.advance(kDeferredRetrySpacing);
    }

    group('deferred retries (§7.4-§7.6)', () {
      test('a deferred message is decrypted on a later run from the sealed '
          'record', () async {
        await setUpJoined();
        final bytes = messageBytes('kept for later');
        final m1 = await say(bobGroup(), 1, bytes: bytes);
        await say(bobGroup(), 2, at: seconds(1));
        failNext(m1, [internal]);
        await rig.receiver.pullLive(c1);
        expect(await deferredIds(), [mid(1)]);
        await reconciled();
        final before = await groupState();
        rig.changed.clear();

        await rig.restart();
        rig.clock.advance(kDeferredRetrySpacing);
        expect(
          (await rig.receiver.pullLive(c1)).kind,
          ReceiveOutcomeKind.complete,
        );

        final r = (await row(mid(1)))!;
        expect(r.state, StoredMessageState.visible);
        expect(r.content, bytes);
        expect(r.check, StoredMessageCheck.ok);
        expect(r.mine, isFalse);
        expect(rigEq(r.senderDeviceId!, bob.id), isTrue);
        expect(r.createdAtMicros, t0.microsecondsSinceEpoch);
        expect((r.generation, r.epoch), (1, 1));
        expect(await deferredIds(), isEmpty);
        expect(processedCount(m1.ciphertext), 2);
        expect(await groupState(), isNot(before));
        expect(rig.changed, contains(c1));
      });

      test('a deferred message keeps its control mark: a text under it is not '
          'shown by the retry either', () async {
        await setUpJoined();
        final m1 = await say(bobGroup(), 1, control: true);
        await say(bobGroup(), 2, at: seconds(1));
        failNext(m1, [internal]);
        await rig.receiver.pullLive(c1);
        expect(await deferredIds(), [mid(1)]);
        await reconciled();

        await rig.restart();
        rig.clock.advance(kDeferredRetrySpacing);
        await rig.receiver.pullLive(c1);

        final r = (await row(mid(1)))!;
        expect(r.state, StoredMessageState.removed);
        expect(r.content, isNull);
        expect(await deferredIds(), isEmpty);
      });

      test('a deferred item is attempted at most once per run and not before '
          'the retry spacing', () async {
        await setUpJoined();
        final m1 = await say(bobGroup(), 1);
        failAlways(m1, internal);
        await rig.receiver.pullLive(c1);
        await reconciled();
        // The run that deferred it never retries it.
        rig.clock.advance(kDeferredRetrySpacing);
        await rig.receiver.pullLive(c1);
        expect(processedCount(m1.ciphertext), 1);
        // A new run, but the spacing is counted from the last attempt.
        await putDeferred(DeferredRecord([heldItem(1, ct: m1.ciphertext)]));
        resume();
        rig.clock.advance(kDeferredRetrySpacing - seconds(1));
        await rig.receiver.pullLive(c1);
        expect(processedCount(m1.ciphertext), 1);
        rig.clock.advance(seconds(1));
        await rig.receiver.pullLive(c1);
        expect(processedCount(m1.ciphertext), 2);
        // Not again in the same run.
        rig.clock.advance(kDeferredRetrySpacing);
        await rig.receiver.pullLive(c1);
        expect(processedCount(m1.ciphertext), 2);
        final item = (await deferred()).items.single;
        expect(item.k, 2);
        expect(item.ru, isNot('bbbbbbbbbbbbbbbb'));
      });

      test('a deferred item becomes a row after three witnessed '
          'strikes', () async {
        await setUpJoined();
        final m1 = await say(bobGroup(), 1);
        failAlways(m1, internal);
        await rig.receiver.pullLive(c1);
        expect((await deferred()).items.single.k, 1);
        await reconciled();

        nextRun();
        await rig.receiver.pullLive(c1);
        expect((await deferred()).items.single.k, 2);
        expect(await row(mid(1)), isNull);

        nextRun();
        rig.changed.clear();
        await rig.receiver.pullLive(c1);

        expect(await deferredIds(), isEmpty);
        final r = (await row(mid(1)))!;
        expect(r.state, StoredMessageState.undecryptable);
        expect(r.mine, isFalse);
        expect(r.createdAtMicros, t0.microsecondsSinceEpoch);
        expect(processedCount(m1.ciphertext), kDeferredStrikes);
        expect(rig.changed, contains(c1));
      });

      test('a deferred retry that answers bad_input becomes an undecryptable '
          'row', () async {
        await setUpJoined();
        final m1 = await say(bobGroup(), 1);
        failNext(m1, [
          internal,
          const MlsException(MlsErrorCode.badInput, 'too late'),
        ]);
        await rig.receiver.pullLive(c1);
        await reconciled();
        final state = await groupState();

        nextRun();
        await rig.receiver.pullLive(c1);

        expect((await row(mid(1)))!.state, StoredMessageState.undecryptable);
        expect(await deferredIds(), isEmpty);
        expect(await groupState(), state);
      });

      test('a deadline whose describe probe succeeds is a witnessed crash and '
          'the second crash makes a row', () async {
        await setUpJoined();
        final m1 = await say(bobGroup(), 1);
        await say(bobGroup(), 2, at: seconds(1));
        failAlways(m1, deadline);

        final out = await rig.receiver.pullLive(c1);

        // Witnessed: the walk went on.
        expect(out.kind, ReceiveOutcomeKind.complete);
        expect((await row(mid(2)))!.state, StoredMessageState.visible);
        final item = (await deferred()).items.single;
        expect((item.k, item.cc, item.cu), (1, 1, 0));
        expect(count('describe'), 1);
        await reconciled();

        nextRun();
        await rig.receiver.pullLive(c1);

        expect(processedCount(m1.ciphertext), kDeferredCrashStrikes);
        expect((await row(mid(1)))!.state, StoredMessageState.undecryptable);
        expect(await deferredIds(), isEmpty);
      });

      test('a deadline whose describe probe fails is deferred unwitnessed, is '
          'promoted after a later success in the run, and is never rowed while '
          'nothing succeeds', () async {
        await setUpJoined();
        final m1 = await say(bobGroup(), 1);
        final m2 = await say(bobGroup(), 2, at: seconds(1));
        await say(bobGroup(), 3, at: seconds(2));
        // A hung engine: nothing answers.
        engine().failAlways['process'] = deadline;
        engine().failAlways['describe'] = deadline;
        engine().failAlways['randomBytes'] = deadline;

        for (var i = 0; i < 3; i++) {
          final out = await rig.receiver.pullLive(c1);
          expect(out.kind, ReceiveOutcomeKind.stopped);
          // The receiver-wide hold doubles while nothing succeeds.
          expect(out.until, rig.clock.now().add(kEngineBackoff * (1 << i)));
          rig.clock.value = out.until!;
        }

        // One new unwitnessed deferral per pass; no row, ever.
        expect(await deferredIds(), [mid(1), mid(2), mid(3)]);
        for (final i in (await deferred()).items) {
          expect((i.k, i.cc, i.cu), (0, 0, 1));
        }
        expect(await rig.device.vault.messages(c1, limit: 10), isEmpty);
        expect(processedCount(m1.ciphertext), 1);
        expect(processedCount(m2.ciphertext), 1);

        // The engine works again: a later success in the same run promotes
        // them (in one transaction at the end of the pass).
        engine().failAlways.clear();
        await say(bobGroup(), 4, at: seconds(3));
        await rig.receiver.pullLive(c1);

        expect((await row(mid(4)))!.state, StoredMessageState.visible);
        for (final i in (await deferred()).items) {
          expect((i.k, i.cc, i.cu), (1, 1, 0));
        }
        // Still no row: a promoted item waits for its one retry.
        expect(await row(mid(1)), isNull);
      });

      test('a deadline whose describe probe fails while the device probe '
          'answers is promoted at the end of the same pass', () async {
        await setUpJoined();
        final m1 = await say(bobGroup(), 1);
        await say(bobGroup(), 2, at: seconds(1));
        failNext(m1, [deadline]);
        engine().failNext['describe'] = internal;

        final out = await rig.receiver.pullLive(c1);

        // The pass stops at the crash (unwitnessed when it was written), but
        // the device probe that answered after it is a later engine success:
        // the item is witnessed by the end of the pass, so its strikes run.
        expect(out.kind, ReceiveOutcomeKind.stopped);
        expect(count('randomBytes'), 1);
        final item = (await deferred()).items.single;
        expect((item.k, item.cc, item.cu), (1, 1, 0));
        expect(await row(mid(2)), isNull);
      });

      test('a seventeenth unwitnessed failure is neither deferred nor evicts '
          'and stops the pass', () async {
        await setUpJoined();
        await putDeferred(
          DeferredRecord([
            for (var n = 101; n <= 100 + kDeferredMax; n++)
              heldItem(n, k: 0, cu: 1),
          ]),
        );
        final m1 = await say(bobGroup(), 1);
        failNext(m1, [deadline]);
        engine().failNext['describe'] = internal;
        engine().failNext['randomBytes'] = internal;
        final held = await deferredIds();

        final out = await rig.receiver.pullLive(c1);

        expect(out.kind, ReceiveOutcomeKind.stopped);
        expect(await deferredIds(), held);
        expect(await rig.device.vault.messages(c1, limit: 10), isEmpty);
        expect(rig.receiver.evictedCount, 0);
        // The cursor is at the message: it is tried again.
        rig.clock.advance(kEngineBackoff);
        await rig.receiver.pullLive(c1);
        expect((await row(mid(1)))!.state, StoredMessageState.visible);
      });

      test('with no successful decrypt in the group this run, a seventeenth '
          'failure evicts nothing', () async {
        await setUpJoined();
        await putDeferred(
          DeferredRecord([
            for (var n = 101; n <= 100 + kDeferredMax; n++) heldItem(n),
          ]),
        );
        final held = (await deferred()).encode();
        // Every `process` of the group fails while `describe` answers.
        final m1 = await say(bobGroup(), 1);
        final m2 = await say(bobGroup(), 2, at: seconds(1));
        failAlways(m1, internal);
        failAlways(m2, internal);

        // A group-level result: nothing evicted, the message not deferred,
        // the group failure count up, and the pass stops for the conversation.
        final first = await rig.receiver.pullLive(c1);
        expect(first.kind, ReceiveOutcomeKind.stopped);
        expect(first.until, rig.clock.now().add(kEngineBackoff));
        expect((await deferred()).encode(), held);
        expect(await rig.device.vault.messages(c1, limit: 20), isEmpty);
        expect(rig.receiver.evictedCount, 0);
        expect((await receiveRecord()).gf!.pair, const MlsPair(1, 1));
        expect((await receiveRecord()).gf!.n, 1);
        expect(processedCount(m2.ciphertext), 0);
        expect(rig.receiver.engineHeldUntil, isNull);

        rig.clock.advance(kEngineBackoff);
        final second = await rig.receiver.pullLive(c1);
        expect(second.until, rig.clock.now().add(kEngineBackoff * 2));
        expect((await receiveRecord()).gf!.n, 2);
        expect((await deferred()).encode(), held);
        expect(await rig.device.vault.messages(c1, limit: 20), isEmpty);

        // The third spaced failure makes that ONE message a row and clears
        // the count in the same transaction. The group is NOT rowed for the
        // run (`describe` answers: it is not the group that is broken): the
        // next message is not a row in this pass, it is the first strike of a
        // new count, with its own probe, and the pass stops again. The
        // sixteen held messages are still held, none of them evicted.
        rig.clock.advance(kEngineBackoff * 2);
        final probes = count('describe');
        final third = await rig.receiver.pullLive(c1);
        expect((await row(mid(1)))!.state, StoredMessageState.undecryptable);
        expect(await row(mid(2)), isNull);
        expect(third.kind, ReceiveOutcomeKind.stopped);
        expect(third.until, rig.clock.now().add(kEngineBackoff));
        expect(processedCount(m2.ciphertext), 1);
        expect(count('describe'), probes + 2);
        expect((await receiveRecord()).gf!.n, 1);
        expect(rig.contexts.of(c1).groupBroken, isEmpty);
        expect((await deferred()).encode(), held);
        expect(rig.receiver.evictedCount, 0);
        for (var n = 101; n <= 100 + kDeferredMax; n++) {
          expect(await row(mid(n)), isNull);
        }
        expect(await rig.device.vault.messages(c1, limit: 20), hasLength(1));
      });

      test('with a full deferred record and no witness, the third spaced '
          'failure rows only that message and the group is not '
          'broken', () async {
        await setUpJoined();
        await putDeferred(
          DeferredRecord([
            for (var n = 101; n <= 100 + kDeferredMax; n++) heldItem(n),
          ]),
        );
        final held = (await deferred()).encode();
        // The first message always fails, the second fails once, the third
        // decrypts; `describe` answers throughout.
        final m1 = await say(bobGroup(), 1);
        final m2 = await say(bobGroup(), 2, at: seconds(1));
        await say(bobGroup(), 3, at: seconds(2));
        failAlways(m1, internal);
        failNext(m2, [internal]);

        // Two spaced strikes: counted durably with their time, nothing rowed.
        final t1 = rig.clock.now();
        await rig.receiver.pullLive(c1);
        expect((await receiveRecord()).gf!.n, 1);
        expect((await receiveRecord()).gf!.at, t1.microsecondsSinceEpoch);
        rig.clock.advance(kEngineBackoff);
        await rig.receiver.pullLive(c1);
        expect((await receiveRecord()).gf!.n, 2);
        expect(await rig.device.vault.messages(c1, limit: 20), isEmpty);

        // The third: that message alone is a row, and the count is cleared
        // with it; the next failure of the group starts a new count.
        rig.clock.advance(kEngineBackoff * 2);
        final t3 = rig.clock.now();
        final third = await rig.receiver.pullLive(c1);
        expect((await row(mid(1)))!.state, StoredMessageState.undecryptable);
        expect(third.kind, ReceiveOutcomeKind.stopped);
        expect(await row(mid(2)), isNull);
        expect(await row(mid(3)), isNull);
        final gf = (await receiveRecord()).gf!;
        expect(
          (gf.pair, gf.n, gf.at),
          (const MlsPair(1, 1), 1, t3.microsecondsSinceEpoch),
        );
        expect(rig.contexts.of(c1).groupBroken, isEmpty);
        expect((await deferred()).encode(), held);
        expect(rig.receiver.evictedCount, 0);

        // The group was never rowed for the run: its next messages reach the
        // engine and decrypt, and that success clears the count.
        rig.clock.advance(kEngineBackoff);
        await rig.receiver.pullLive(c1);
        expect((await row(mid(2)))!.state, StoredMessageState.visible);
        expect((await row(mid(3)))!.state, StoredMessageState.visible);
        expect((await receiveRecord()).gf, isNull);
        expect((await deferred()).encode(), held);
        expect(processedCount(m1.ciphertext), 3);
        expect(processedCount(m2.ciphertext), 2);
      });

      test('an uncounted group strike writes nothing, whatever its '
          'kind', () async {
        await setUpJoined();
        // The walks' own records are written first (the since token is
        // stored, the reconcile entry disarmed), so that the dump shows only
        // what a strike writes.
        await prime();
        await putDeferred(
          DeferredRecord([
            for (var n = 101; n <= 100 + kDeferredMax; n++) heldItem(n),
          ]),
        );
        final m1 = await say(bobGroup(), 1, at: seconds(1));
        // A counted strike of the describe-failed kind.
        final state = await groupState();
        engine().failState[RigEngine.key(state)] = internal;
        final t1 = rig.clock.now();
        await rig.receiver.pullLive(c1);
        var gf = (await receiveRecord()).gf!;
        expect(
          (gf.n, gf.kind, gf.at),
          (1, GroupFailureKind.describeFailed, t1.microsecondsSinceEpoch),
        );

        // Less than a minute later, a strike of each kind: `describe` fails
        // again (the same kind), then `describe` answers while the record is
        // full with no witness (the full-record kind). Neither is counted,
        // and the pass writes NOTHING: the vault is byte-identical.
        for (final describeFails in [true, false]) {
          if (!describeFails) {
            engine().failState.clear();
            failAlways(m1, internal);
          }
          resume();
          rig.clock.advance(seconds(20));
          final attempts = processedCount(m1.ciphertext);
          final before = await rig.dump();
          final out = await rig.receiver.pullLive(c1);
          expect(out.kind, ReceiveOutcomeKind.stopped);
          expect(out.until, rig.clock.now().add(kEngineBackoff));
          expect(processedCount(m1.ciphertext), attempts + 1);
          expect(await rig.dump(), before);
        }
        gf = (await receiveRecord()).gf!;
        expect(
          (gf.n, gf.kind, gf.at),
          (1, GroupFailureKind.describeFailed, t1.microsecondsSinceEpoch),
        );
        expect(await row(mid(1)), isNull);
      });

      test('two full-record strikes then one describe failure do not break the '
          'group', () async {
        await setUpJoined();
        await putDeferred(
          DeferredRecord([
            for (var n = 101; n <= 100 + kDeferredMax; n++) heldItem(n),
          ]),
        );
        final held = (await deferred()).encode();
        // The record is full with no witness: every `process` of the first
        // message fails while `describe` answers.
        final m1 = await say(bobGroup(), 1);
        final m2 = await say(bobGroup(), 2, at: seconds(1));
        failAlways(m1, internal);
        await rig.receiver.pullLive(c1);
        rig.clock.advance(kEngineBackoff);
        await rig.receiver.pullLive(c1);
        expect((await receiveRecord()).gf!.n, 2);

        // Now `describe` itself fails for the group (the device probe
        // answers): a strike of the OTHER kind. It is the first of a new
        // count, not the third of the old one: nothing is a row and the group
        // is not rowed for the run.
        final state = await groupState();
        engine().failState[RigEngine.key(state)] = internal;
        rig.clock.advance(kEngineBackoff * 2);
        final t3 = rig.clock.now();
        final third = await rig.receiver.pullLive(c1);
        expect(await row(mid(1)), isNull);
        expect(await row(mid(2)), isNull);
        expect(rig.contexts.of(c1).groupBroken, isEmpty);
        expect(processedCount(m2.ciphertext), 0);
        expect(third.kind, ReceiveOutcomeKind.stopped);
        expect(third.until, t3.add(kEngineBackoff));
        var gf = (await receiveRecord()).gf!;
        expect(
          (gf.n, gf.kind, gf.at),
          (1, GroupFailureKind.describeFailed, t3.microsecondsSinceEpoch),
        );
        expect(await rig.device.vault.messages(c1, limit: 20), isEmpty);
        expect((await deferred()).encode(), held);

        // Less than a minute after it a strike is not counted, whatever its
        // kind (here the full-record kind again): the count, its kind and its
        // time stay, and nothing is a row.
        engine().failState.clear();
        resume();
        rig.clock.advance(seconds(20));
        await rig.receiver.pullLive(c1);
        expect(processedCount(m1.ciphertext), 4);
        expect(await rig.device.vault.messages(c1, limit: 20), isEmpty);
        gf = (await receiveRecord()).gf!;
        expect(
          (gf.n, gf.kind, gf.at),
          (1, GroupFailureKind.describeFailed, t3.microsecondsSinceEpoch),
        );

        // Two more spaced describe failures: the third IN A ROW breaks the
        // group, and the next message is a row with no probe.
        engine().failState[RigEngine.key(state)] = internal;
        resume();
        rig.clock.advance(seconds(40));
        await rig.receiver.pullLive(c1);
        gf = (await receiveRecord()).gf!;
        expect((gf.n, gf.kind), (2, GroupFailureKind.describeFailed));
        expect(await rig.device.vault.messages(c1, limit: 20), isEmpty);
        expect(rig.contexts.of(c1).groupBroken, isEmpty);

        resume();
        rig.clock.advance(kEngineBackoff);
        final probes = count('describe');
        await rig.receiver.pullLive(c1);
        gf = (await receiveRecord()).gf!;
        expect(
          (gf.n, gf.kind),
          (kGroupFailuresMax, GroupFailureKind.describeFailed),
        );
        expect(rig.contexts.of(c1).groupBroken, hasLength(1));
        expect((await row(mid(1)))!.state, StoredMessageState.undecryptable);
        expect((await row(mid(2)))!.state, StoredMessageState.undecryptable);
        expect(count('describe'), probes + 1);
        expect(processedCount(m2.ciphertext), 1);
        expect((await deferred()).encode(), held);
      });

      test('two describe failures then a full-record strike restart the count '
          'and row nothing', () async {
        await setUpJoined();
        await putDeferred(
          DeferredRecord([
            for (var n = 101; n <= 100 + kDeferredMax; n++) heldItem(n),
          ]),
        );
        final held = (await deferred()).encode();
        final m1 = await say(bobGroup(), 1);
        final m2 = await say(bobGroup(), 2, at: seconds(1));
        // `describe` fails for the group while the device probe answers.
        engine().failState[RigEngine.key(await groupState())] = internal;
        await rig.receiver.pullLive(c1);
        rig.clock.advance(kEngineBackoff);
        await rig.receiver.pullLive(c1);
        var gf = (await receiveRecord()).gf!;
        expect((gf.n, gf.kind), (2, GroupFailureKind.describeFailed));

        // Now `describe` answers and only the message fails, with the record
        // full and no witness: a strike of the OTHER kind. It is the first of
        // a new count: this message is not a row (it would have been at the
        // third strike of one shared count) and the pass stops.
        engine().failState.clear();
        failAlways(m1, internal);
        rig.clock.advance(kEngineBackoff * 2);
        final t3 = rig.clock.now();
        final third = await rig.receiver.pullLive(c1);
        expect(await row(mid(1)), isNull);
        expect(await rig.device.vault.messages(c1, limit: 20), isEmpty);
        expect(processedCount(m2.ciphertext), 0);
        expect(third.kind, ReceiveOutcomeKind.stopped);
        expect(third.until, t3.add(kEngineBackoff));
        expect(rig.contexts.of(c1).groupBroken, isEmpty);
        gf = (await receiveRecord()).gf!;
        expect(
          (gf.n, gf.kind, gf.at),
          (1, GroupFailureKind.fullRecord, t3.microsecondsSinceEpoch),
        );
        expect((await deferred()).encode(), held);
        expect(rig.receiver.evictedCount, 0);
      });

      test('with a successful decrypt in the group this run, a seventeenth '
          'witnessed failure evicts as before', () async {
        await setUpJoined();
        await putDeferred(
          DeferredRecord([
            for (var n = 101; n <= 100 + kDeferredMax; n++)
              heldItem(n, k: n == 107 ? 2 : 1),
          ]),
        );
        // The group works: its first message decrypts, the second fails.
        await say(bobGroup(), 1);
        final m2 = await say(bobGroup(), 2, at: seconds(1));
        await say(bobGroup(), 3, at: seconds(2));
        failAlways(m2, internal);

        final out = await rig.receiver.pullLive(c1);

        expect(out.kind, ReceiveOutcomeKind.complete);
        expect((await row(mid(1)))!.state, StoredMessageState.visible);
        expect((await row(mid(3)))!.state, StoredMessageState.visible);
        expect((await row(mid(107)))!.state, StoredMessageState.undecryptable);
        final ids = await deferredIds();
        expect(ids, hasLength(kDeferredMax));
        expect(ids, contains(mid(2)));
        expect(ids, isNot(contains(mid(107))));
        expect(rig.receiver.evictedCount, 1);
        expect((await receiveRecord()).gf, isNull);
      });

      test('a seventeenth witnessed failure evicts the witnessed item with the '
          'most strikes to a row and the walk goes on', () async {
        await setUpJoined();
        await putDeferred(
          DeferredRecord([
            for (var n = 101; n <= 100 + kDeferredMax; n++)
              heldItem(n, k: n == 107 ? 2 : (n == 103 ? 1 : 0), cu: 1),
          ]),
        );
        // A decrypt in the group this run: the witness an eviction needs.
        await say(bobGroup(), 9, at: seconds(-1));
        final m1 = await say(bobGroup(), 1);
        final m2 = await say(bobGroup(), 2, at: seconds(1));
        final m3 = await say(bobGroup(), 3, at: seconds(2));
        for (final m in [m1, m2, m3]) {
          failAlways(m, internal);
        }
        await say(bobGroup(), 4, at: seconds(3));

        final out = await rig.receiver.pullLive(c1);

        // Never stops the walk while the engine works.
        expect(out.kind, ReceiveOutcomeKind.complete);
        expect((await row(mid(4)))!.state, StoredMessageState.visible);
        final ids = await deferredIds();
        expect(ids, hasLength(kDeferredMax));
        // Most strikes first (107, then 103); the third eviction takes the
        // oldest of the two fresh one-strike items.
        for (final n in [107, 103, 1]) {
          expect(ids, isNot(contains(mid(n))));
          final r = (await row(mid(n)))!;
          expect(r.state, StoredMessageState.undecryptable);
          expect(r.mine, isFalse);
        }
        expect(ids, containsAll([mid(2), mid(3)]));
        expect(await row(mid(2)), isNull);
        expect(rig.receiver.evictedCount, 3);
      });

      test('a seventeenth witnessed failure with no witnessed item held '
          'becomes a row itself and evicts nothing', () async {
        await setUpJoined();
        await putDeferred(
          DeferredRecord([
            for (var n = 101; n <= 100 + kDeferredMax; n++)
              heldItem(n, k: 0, cu: 1),
          ]),
        );
        final held = await deferredIds();
        // A decrypt in the group this run: without it the failure would be a
        // group-level result, not a row.
        await say(bobGroup(), 9, at: seconds(-1));
        final m1 = await say(bobGroup(), 1);
        failAlways(m1, internal);

        final out = await rig.receiver.pullLive(c1);

        expect(out.kind, ReceiveOutcomeKind.complete);
        expect((await row(mid(1)))!.state, StoredMessageState.undecryptable);
        expect(await deferredIds(), held);
        expect(rig.receiver.evictedCount, 0);
      });

      test('a crash-class item is retried at most once per run, never in the '
          "run it crashed, and after the pass's fresh work", () async {
        await setUpJoined();
        final m1 = await say(bobGroup(), 1);
        final m2 = await say(bobGroup(), 2, at: seconds(1));
        failNext(m1, [deadline]);
        failNext(m2, [deadline]);
        await rig.receiver.pullLive(c1);
        expect(await deferredIds(), [mid(1), mid(2)]);
        await reconciled();

        // Never in the run it crashed.
        rig.clock.advance(kDeferredRetrySpacing);
        await rig.receiver.pullLive(c1);
        expect(processedCount(m1.ciphertext), 1);

        // A new run: fresh work first, then ONE crash-class retry.
        nextRun();
        final m3 = await say(bobGroup(), 3, at: seconds(2));
        await rig.receiver.pullLive(c1);
        final order = [
          for (final w in engine().processed)
            if (rigEq(w, m3.ciphertext))
              3
            else if (rigEq(w, m1.ciphertext))
              1
            else if (rigEq(w, m2.ciphertext))
              2,
        ];
        expect(order, [1, 2, 3, 1]);
        expect((await row(mid(1)))!.state, StoredMessageState.visible);
        expect(await deferredIds(), [mid(2)]);

        // Not a second one in the same run.
        rig.clock.advance(kDeferredRetrySpacing);
        await rig.receiver.pullLive(c1);
        expect(processedCount(m2.ciphertext), 1);

        nextRun();
        await rig.receiver.pullLive(c1);
        expect((await row(mid(2)))!.state, StoredMessageState.visible);
        expect(await deferredIds(), isEmpty);
      });

      test('no crash-class retry runs after a deadline answer in the same '
          'run', () async {
        await setUpJoined();
        final m1 = await say(bobGroup(), 1);
        failNext(m1, [deadline]);
        await rig.receiver.pullLive(c1);
        expect((await deferred()).items.single.cc, 1);
        await reconciled();

        nextRun();
        final m2 = await say(bobGroup(), 2, at: seconds(1));
        failNext(m2, [deadline]);
        await rig.receiver.pullLive(c1);

        // The fresh message crashed in this run: the held one is not tried.
        expect(processedCount(m1.ciphertext), 1);
        expect(await deferredIds(), [mid(1), mid(2)]);
        // An item that never crashed is still retried in such a run.
        await putDeferred(
          (await deferred()).put(
            heldItem(9, ct: [1, 2, 3], ago: kDeferredRetrySpacing),
          ),
        );
        await rig.receiver.pullLive(c1);
        expect(processedCount([1, 2, 3]), 1);
      });

      test('an unavailable answer stops every retry of the pass and counts no '
          'attempt', () async {
        await setUpJoined();
        // A stored since token and no armed reconcile: the retries may reach
        // the engine.
        await prime();
        await reconciled();
        await putDeferred(
          DeferredRecord([
            heldItem(1, ct: [1, 1, 1], ago: kDeferredRetrySpacing),
            heldItem(2, ct: [2, 2, 2], ago: kDeferredRetrySpacing),
          ]),
        );
        final before = (await deferred()).encode();
        engine().failAlways['process'] = unavailable;

        await rig.receiver.pullLive(c1);

        expect(engine().processed, hasLength(1));
        expect((await deferred()).encode(), before);
        expect(
          rig.receiver.engineHeldUntil,
          rig.clock.now().add(kEngineBackoff),
        );
      });

      test('a retry whose probes both fail writes nothing, and one that hangs '
          'with a failing describe probe only counts an unwitnessed '
          'crash', () async {
        await setUpJoined();
        final m1 = await say(bobGroup(), 1);
        failAlways(m1, internal);
        await rig.receiver.pullLive(c1);
        await reconciled();
        final held = (await deferred()).encode();

        // The breaker: no strike, nothing durable, the pass's retries stop.
        nextRun();
        engine().failAlways['describe'] = internal;
        engine().failAlways['randomBytes'] = internal;
        await rig.receiver.pullLive(c1);
        expect((await deferred()).encode(), held);
        expect(rig.receiver.breakerOpened, 1);
        expect(
          rig.receiver.engineHeldUntil,
          rig.clock.now().add(kEngineBackoff),
        );
        expect(await row(mid(1)), isNull);

        // A hang with a failing describe probe: an unwitnessed crash, counted
        // durably, never a strike and never a row.
        rig.clock.advance(kEngineBackoff);
        failAlways(m1, deadline);
        await rig.receiver.pullLive(c1);
        final item = (await deferred()).items.single;
        expect((item.k, item.cc, item.cu), (1, 0, 1));
        expect(await row(mid(1)), isNull);
        expect(processedCount(m1.ciphertext), 3);
      });

      test('a group-level failure at a retry counts against the group, not the '
          'message', () async {
        await setUpJoined();
        final m1 = await say(bobGroup(), 1);
        failNext(m1, [internal]);
        await rig.receiver.pullLive(c1);
        await reconciled();
        final held = (await deferred()).encode();
        engine().failState[RigEngine.key(await groupState())] = internal;

        nextRun();
        await rig.receiver.pullLive(c1);

        expect((await receiveRecord()).gf!.n, 1);
        expect((await deferred()).encode(), held);
        expect(await row(mid(1)), isNull);
      });

      test('a third spaced describe failure at a retry breaks the group and '
          'the next item is rowed without a probe', () async {
        await setUpJoined();
        final m1 = await say(bobGroup(), 1);
        final m2 = await say(bobGroup(), 2, at: seconds(1));
        failNext(m1, [internal]);
        failNext(m2, [internal]);
        await rig.receiver.pullLive(c1);
        expect(await deferredIds(), [mid(1), mid(2)]);
        await reconciled();
        // From now `describe` fails for the group while the device probe
        // answers.
        engine().failState[RigEngine.key(await groupState())] = internal;

        // Two spaced strikes at the retry of the oldest item: counted, the
        // pass's retries stop, nothing is a row.
        nextRun();
        await rig.receiver.pullLive(c1);
        var gf = (await receiveRecord()).gf!;
        expect((gf.n, gf.kind), (1, GroupFailureKind.describeFailed));
        rig.clock.advance(kEngineBackoff);
        await rig.receiver.pullLive(c1);
        gf = (await receiveRecord()).gf!;
        expect((gf.n, gf.kind), (2, GroupFailureKind.describeFailed));
        expect(processedCount(m1.ciphertext), 3);
        expect(processedCount(m2.ciphertext), 1);
        expect(await rig.device.vault.messages(c1, limit: 10), isEmpty);
        expect(rig.contexts.of(c1).groupBroken, isEmpty);

        // The third: its item is a row and the group is rowed for the run,
        // so the next item's failure is a row at once, with no probe.
        rig.clock.advance(kEngineBackoff * 2);
        final probes = count('describe');
        await rig.receiver.pullLive(c1);

        expect(rig.contexts.of(c1).groupBroken, hasLength(1));
        gf = (await receiveRecord()).gf!;
        expect(
          (gf.n, gf.kind),
          (kGroupFailuresMax, GroupFailureKind.describeFailed),
        );
        expect((await row(mid(1)))!.state, StoredMessageState.undecryptable);
        expect((await row(mid(2)))!.state, StoredMessageState.undecryptable);
        expect(count('describe'), probes + 1);
        expect(processedCount(m1.ciphertext), 4);
        expect(processedCount(m2.ciphertext), 2);
        expect(await deferredIds(), isEmpty);
      });

      test('on the web a second crashing message in a run is held as an '
          'unwitnessed crash and reaches the engine twice', () async {
        await setUpJoined();
        // The since token is stored and no reconcile is armed before the
        // messages arrive (a retry reaches the engine only then), so the
        // first pass below takes the fast path.
        await prime();
        await reconciled();
        engine().webLike = true;
        final m1 = await say(bobGroup(), 1);
        final m2 = await say(bobGroup(), 2, at: seconds(1));
        await say(bobGroup(), 3, at: seconds(2));
        failAlways(m1, deadline);
        failAlways(m2, deadline);

        // The first crash is witnessed on the replacement worker. The second
        // makes the engine unavailable, and its describe probe says so: an
        // unwitnessed crash, counted durably.
        final first = await rig.receiver.pullLive(c1);
        expect(first.kind, ReceiveOutcomeKind.stopped);
        expect(
          [for (final i in (await deferred()).items) (i.id, i.k, i.cc, i.cu)],
          [(mid(1), 1, 1, 0), (mid(2), 0, 0, 1)],
        );
        expect(await rig.device.vault.messages(c1, limit: 10), isEmpty);

        // The next resume: the walk passes both, the third message decrypts
        // (an engine success after the crash: the second is promoted), and
        // the run's one crash-class retry rows the first at its second crash.
        resume();
        rig.clock.advance(kDeferredRetrySpacing);
        await rig.receiver.pullLive(c1);
        expect((await row(mid(3)))!.state, StoredMessageState.visible);
        expect((await row(mid(1)))!.state, StoredMessageState.undecryptable);
        final held = (await deferred()).items.single;
        expect((held.id, held.k, held.cc, held.cu), (mid(2), 1, 1, 0));
        // `cu` alone never made it a row, and it was not tried again.
        expect(await row(mid(2)), isNull);
        expect(processedCount(m2.ciphertext), 1);

        // The resume after: its one retry is its second crash, and a row.
        resume();
        rig.clock.advance(kDeferredRetrySpacing);
        await rig.receiver.pullLive(c1);
        expect((await row(mid(2)))!.state, StoredMessageState.undecryptable);
        expect(await deferredIds(), isEmpty);
        // Each crashing message replaced the worker at most twice, ever.
        expect(processedCount(m1.ciphertext), kDeferredCrashStrikes);
        expect(processedCount(m2.ciphertext), kDeferredCrashStrikes);
      });

      test('a deferred item past 30 days from the earlier of its server time '
          'and its local time becomes a row', () async {
        await setUpJoined();
        final now = rig.clock.now().microsecondsSinceEpoch;
        final d = kCiphertextRetention.inMicroseconds;
        await putDeferred(
          DeferredRecord([
            // The server's time is the earlier one.
            heldItem(1, ct: [1, 1, 1], at: now - d, da: now),
            // The local deferred-at time is the earlier one.
            heldItem(2, ct: [2, 2, 2], at: now, da: now - d),
            // One second short on both.
            heldItem(3, ct: [3, 3, 3], at: now - d + 1000000, da: now),
          ]),
        );

        await rig.receiver.pullLive(c1);

        expect((await row(mid(1)))!.state, StoredMessageState.undecryptable);
        expect((await row(mid(1)))!.createdAtMicros, now - d);
        expect((await row(mid(2)))!.state, StoredMessageState.undecryptable);
        expect(await row(mid(3)), isNull);
        expect(await deferredIds(), [mid(3)]);
        expect(engine().processed, isEmpty);
      });

      test('the deferred items of a generation whose group is gone become rows '
          'with no engine call', () async {
        await setUpJoined();
        await putDeferred(
          DeferredRecord([
            heldItem(1),
            // Its group moved past its epoch: its keys are gone too.
            heldItem(2, pair: const MlsPair(1, 0)),
          ]),
        );
        await rig.receiver.pullLive(c1);
        expect((await row(mid(2)))!.state, StoredMessageState.undecryptable);
        expect(await deferredIds(), [mid(1)]);

        // A reset: the generation's group is gone.
        await rig.device.vault.transaction((tx) => tx.deleteGroup(c1, 1));
        await rig.receiver.pullLive(c1);

        final r = (await row(mid(1)))!;
        expect(r.state, StoredMessageState.undecryptable);
        expect((r.generation, r.epoch), (1, 1));
        expect(await deferredIds(), isEmpty);
        expect(processedCount([9, 9, 9]), 0);
      });

      // Renamed in fix round 1 to what it proves: whether the stored-row check
      // runs before the tombstone check cannot be observed (an item whose id
      // is stored never gets a row from either), only that neither replaces
      // a stored row and that both come before the engine.
      test('a retry never replaces a stored row with a tombstone seen this '
          'run, ends a tombstoned item as its tombstone row, and only then '
          'calls the engine', () async {
        await setUpJoined();
        final m3 = await say(bobGroup(), 3);
        failNext(m3, [internal]);
        await rig.receiver.pullLive(c1);
        await reconciled();
        final v = rig.device.vault;
        // Item 1 has a stored row AND a tombstone seen this run; item 2 has a
        // tombstone only; item 3 has neither.
        await v.transaction(
          (tx) => tx.putMessage(
            StoredMessage(
              conversationId: c1,
              messageId: mid(1),
              createdAtMicros: t0.microsecondsSinceEpoch,
              mine: false,
              state: StoredMessageState.undecryptable,
              generation: 1,
              epoch: 1,
              content: null,
            ),
          ),
        );
        await putDeferred(
          (await deferred())
              .put(heldItem(1, ct: [1, 1, 1], ago: kDeferredRetrySpacing))
              .put(heldItem(2, ct: [2, 2, 2], ago: kDeferredRetrySpacing)),
        );
        nextRun();
        rig.contexts.of(c1).tombstoned
          ..[mid(1)] = StoredMessageState.removed
          ..[mid(2)] = StoredMessageState.deletedAccount;
        engine().processed.clear();

        await rig.receiver.pullLive(c1);

        // 1: the stored row wins (it is not replaced by the tombstone row).
        expect((await row(mid(1)))!.state, StoredMessageState.undecryptable);
        // 2: the tombstone, before any engine call.
        final r2 = (await row(mid(2)))!;
        expect(r2.state, StoredMessageState.deletedAccount);
        expect(r2.content, isNull);
        // 3: the engine.
        expect((await row(mid(3)))!.state, StoredMessageState.visible);
        expect(engine().processed, hasLength(1));
        expect(rigEq(engine().processed.single, m3.ciphertext), isTrue);
        expect(await deferredIds(), isEmpty);
      });

      test('a deferred echo of an own outbox row completes it with no engine '
          'call, and one whose digest is in the sent log is dropped', () async {
        await setUpJoined();
        final own = await sayOwn(1, text: 'sent by me');
        await putOutbox(
          expectedId: mid(1),
          ciphertext: Uint8List.fromList(own.ciphertext),
          content: messageBytes('sent by me'),
        );
        await rig.device.vault.transaction(
          (tx) => tx.addSent(
            c1,
            const MlsPair(1, 1),
            sentDigest(Uint8List.fromList([7, 7, 7])),
          ),
        );
        await putDeferred(
          DeferredRecord([
            heldItem(1, ct: own.ciphertext),
            heldItem(2, ct: [7, 7, 7]),
          ]),
        );
        rig.server.rewriteLive = (r) => r..messages.clear();
        rig.server.rewriteEpoch = (r) => r..messages.clear();

        await rig.receiver.pullLive(c1);

        final r = (await row(mid(1)))!;
        expect(r.mine, isTrue);
        expect(r.state, StoredMessageState.visible);
        expect(r.content, messageBytes('sent by me'));
        expect((await rig.device.vault.outbox()).items, isEmpty);
        expect(await row(mid(2)), isNull);
        expect(await deferredIds(), isEmpty);
        expect(engine().processed, isEmpty);
      });
    });

    group('final attempts and the group-delete hold (§7.6 end 1)', () {
      /// A final group of generation 2 at epoch 1 stored beside generation
      /// 1's (the device moved on and kept generation 1's group).
      Future<void> keepBesideGeneration2() async {
        final g1 = (await rig.device.vault.group(c1, 1))!;
        await rig.device.vault.transaction(
          (tx) => tx.putGroup(
            GroupRecord(
              conversationId: c1,
              generation: 2,
              epoch: 1,
              state: g1.state,
            ),
          ),
        );
      }

      Future<int?> epochOf(int generation) async =>
          (await rig.device.vault.group(c1, generation))?.epoch;

      /// A catch-up outside a pass meets the waiting commit: its sink walks
      /// the close walk to its end, where a final attempt that needs the
      /// engine WAITS (the whole-branch fix wave: with no reconcile entry the
      /// engine runs only in a pass whose probe was answered for the stored
      /// since token). The passes after it make the attempt.
      Future<void> commitMet() async {
        final processed = engine().processed.length;
        expect(await rig.crypto.catchUp(c1), CatchUpResult.interrupted);
        expect(engine().processed, hasLength(processed));
        expect((await receiveRecord()).close!.end, isFalse);
      }

      test('a deferred message gets one final attempt at its close walk and '
          'the commit applies', () async {
        await setUpJoined();
        final bytes = messageBytes('decrypted at the close');
        final m1 = await say(bobGroup(), 1, bytes: bytes);
        await say(bobGroup(), 2, at: seconds(1));
        failNext(m1, [internal]);
        await rig.receiver.pullLive(c1);
        expect(await deferredIds(), [mid(1)]);
        await bobSelfUpdate();
        await commitMet();

        // The same run, no spacing: the final attempt is owed regardless.
        // The pass's close walk makes it, and its catch-up applies the commit.
        await rig.receiver.pullLive(c1);

        final r = (await row(mid(1)))!;
        expect(r.state, StoredMessageState.visible);
        expect(r.content, bytes);
        expect(r.check, StoredMessageCheck.ok);
        expect(processedCount(m1.ciphertext), 2);
        expect(await deferredIds(), isEmpty);
        expect(await epochOf(1), 2);
        // The next epoch decrypts: the final attempt's group state was kept
        // under the commit.
        await say(bobGroup(), 3, at: seconds(2));
        await rig.receiver.pullLive(c1);
        expect((await row(mid(3)))!.state, StoredMessageState.visible);
      });

      test('a final attempt that fails with the engine working is a row and '
          'the commit applies', () async {
        await setUpJoined();
        final m1 = await say(bobGroup(), 1);
        failAlways(m1, internal);
        await rig.receiver.pullLive(c1);
        await bobSelfUpdate();
        await commitMet();

        await rig.receiver.pullLive(c1);

        expect((await row(mid(1)))!.state, StoredMessageState.undecryptable);
        expect(processedCount(m1.ciphertext), 2);
        expect(await deferredIds(), isEmpty);
        expect(await epochOf(1), 2);
      });

      test("a crash-class item is rowed at the close walk's final attempt "
          'without an engine call', () async {
        await setUpJoined();
        final m1 = await say(bobGroup(), 1);
        failNext(m1, [deadline]);
        await rig.receiver.pullLive(c1);
        expect((await deferred()).items.single.cc, 1);
        await bobSelfUpdate();

        expect(await rig.crypto.catchUp(c1), CatchUpResult.current);

        expect((await row(mid(1)))!.state, StoredMessageState.undecryptable);
        expect(processedCount(m1.ciphertext), 1);
        expect(await deferredIds(), isEmpty);
        expect(await epochOf(1), 2);
      });

      test('a seventeenth deferral evicts the item with the most strikes to a '
          'row and the close walk still ends', () async {
        await setUpJoined();
        await putDeferred(
          DeferredRecord([
            for (var n = 101; n <= 100 + kDeferredMax; n++)
              heldItem(n, ct: [n, n, n], k: n == 105 ? 2 : 1),
          ]),
        );
        // A decrypt in the group this run: the witness an eviction needs.
        await say(bobGroup(), 9, at: seconds(-1));
        final m1 = await say(bobGroup(), 1);
        await say(bobGroup(), 2, at: seconds(1));
        failAlways(m1, internal);

        final out = await rig.receiver.pullLive(c1);

        expect(out.kind, ReceiveOutcomeKind.complete);
        expect((await row(mid(105)))!.state, StoredMessageState.undecryptable);
        expect((await row(mid(2)))!.state, StoredMessageState.visible);
        final ids = await deferredIds();
        expect(ids, hasLength(kDeferredMax));
        expect(ids, contains(mid(1)));
        expect(ids, isNot(contains(mid(105))));

        // The close's final attempts handle every item of the pair, whatever
        // the record holds: the walk ends and the commit applies.
        await bobSelfUpdate();
        await commitMet();
        await rig.receiver.pullLive(c1);

        expect(await deferredIds(), isEmpty);
        expect(await epochOf(1), 2);
        for (var n = 101; n <= 100 + kDeferredMax; n++) {
          expect((await row(mid(n)))!.state, StoredMessageState.undecryptable);
        }
        expect((await row(mid(1)))!.state, StoredMessageState.undecryptable);
      });

      test('the close waits while the describe probe fails at a final attempt, '
          'at most three group failures long, and the commit then '
          'applies', () async {
        await setUpJoined();
        final m1 = await say(bobGroup(), 1);
        failNext(m1, [internal]);
        await rig.receiver.pullLive(c1);
        await bobSelfUpdate();
        // From now the engine works but this group state does not.
        engine().failState[RigEngine.key(await groupState())] = internal;
        await commitMet();

        for (var n = 1; n < kGroupFailuresMax; n++) {
          final out = await rig.receiver.pullLive(c1);
          expect(out.kind, ReceiveOutcomeKind.stopped);
          expect((await receiveRecord()).gf!.n, n);
          expect((await receiveRecord()).close!.end, isFalse);
          expect(await epochOf(1), 1);
          expect(await deferredIds(), [mid(1)]);
          expect(await row(mid(1)), isNull);
          // The conversation's own wait doubles with the count: 1 min, 2.
          rig.clock.advance(kEngineBackoff * n - seconds(1));
          final held = await rig.receiver.pullLive(c1);
          expect(held.kind, ReceiveOutcomeKind.stopped);
          expect((await receiveRecord()).gf!.n, n);
          rig.clock.advance(seconds(1));
        }
        // The commit is applied by another engine call on the same state:
        // the group works again for it.
        engine().failState.clear();
        failAlways(m1, internal);
        engine().failNext['describe'] = internal;
        await rig.receiver.pullLive(c1);

        expect((await row(mid(1)))!.state, StoredMessageState.undecryptable);
        expect(await deferredIds(), isEmpty);
        expect(await epochOf(1), 2);
      });

      test('a third spaced describe failure at a final attempt breaks the '
          'group and the next item is rowed without a probe', () async {
        await setUpJoined();
        final m1 = await say(bobGroup(), 1);
        final m2 = await say(bobGroup(), 2, at: seconds(1));
        failNext(m1, [internal]);
        failNext(m2, [internal]);
        await rig.receiver.pullLive(c1);
        expect(await deferredIds(), [mid(1), mid(2)]);
        await bobSelfUpdate();
        // From now the engine works but this group state does not.
        engine().failState[RigEngine.key(await groupState())] = internal;
        await commitMet();
        for (var n = 1; n < kGroupFailuresMax; n++) {
          final out = await rig.receiver.pullLive(c1);
          expect(out.kind, ReceiveOutcomeKind.stopped);
          final gf = (await receiveRecord()).gf!;
          expect((gf.n, gf.kind), (n, GroupFailureKind.describeFailed));
          rig.clock.advance(kEngineBackoff * n);
        }
        expect(rig.contexts.of(c1).groupBroken, isEmpty);
        expect(await rig.device.vault.messages(c1, limit: 10), isEmpty);

        // The third strike: `describe` fails once more for the oldest item's
        // attempt, then would answer. The group is rowed for the run at that
        // strike, so the next item's failure asks no probe. (The commit is
        // applied by another engine call on the same state, which works.)
        engine().failState.clear();
        failAlways(m1, internal);
        failAlways(m2, internal);
        engine().failNext['describe'] = internal;
        final from = engine().calls.length;
        await rig.receiver.pullLive(c1);

        expect(rig.contexts.of(c1).groupBroken, hasLength(1));
        // The two final attempts, and one probe pair between them only.
        final calls = engine().calls.skip(from).toList();
        final second = calls.indexOf('process', calls.indexOf('process') + 1);
        expect(calls.sublist(0, second + 1), [
          'process',
          'describe',
          'randomBytes',
          'process',
        ]);
        // What follows is the commit's own application (pinned as observed:
        // a probe of the second item would be one more `describe` here).
        expect(calls.sublist(second + 1), ['describe', 'process', 'describe']);
        expect(processedCount(m1.ciphertext), 4);
        expect(processedCount(m2.ciphertext), 2);
        expect((await row(mid(1)))!.state, StoredMessageState.undecryptable);
        expect((await row(mid(2)))!.state, StoredMessageState.undecryptable);
        expect(await deferredIds(), isEmpty);
        expect(await epochOf(1), 2);
      });

      test('an unavailable engine at a final attempt writes nothing and the '
          'close ends once it answers', () async {
        await setUpJoined();
        final m1 = await say(bobGroup(), 1);
        failNext(m1, [internal, unavailable]);
        await rig.receiver.pullLive(c1);
        await bobSelfUpdate();
        final held = (await deferred()).encode();
        await commitMet();

        final down = await rig.receiver.pullLive(c1);

        expect(down.kind, ReceiveOutcomeKind.stopped);
        expect(processedCount(m1.ciphertext), 2);
        expect((await deferred()).encode(), held);
        expect(await row(mid(1)), isNull);
        expect((await receiveRecord()).close!.end, isFalse);
        expect(await epochOf(1), 1);

        rig.clock.advance(kEngineBackoff);
        await rig.receiver.pullLive(c1);
        expect((await row(mid(1)))!.state, StoredMessageState.visible);
        expect(await epochOf(1), 2);
      });

      test('final attempts stop at the first deadline and the walk ends on a '
          'later pass', () async {
        await setUpJoined();
        final m1 = await say(bobGroup(), 1);
        final m2 = await say(bobGroup(), 2, at: seconds(1));
        failNext(m1, [internal]);
        failNext(m2, [internal]);
        await rig.receiver.pullLive(c1);
        expect(await deferredIds(), [mid(1), mid(2)]);
        await bobSelfUpdate();
        // From now both hang; the describe probe answers.
        failAlways(m1, deadline);
        failAlways(m2, deadline);
        await commitMet();

        // The first hangs: its crash is counted (durably, so it never reaches
        // the engine again), nothing is written for the second, which is not
        // tried in this body, and the walk has not ended.
        final first = await rig.receiver.pullLive(c1);
        expect(first.kind, ReceiveOutcomeKind.stopped);
        expect(processedCount(m1.ciphertext), 2);
        expect(processedCount(m2.ciphertext), 1);
        var items = (await deferred()).items;
        expect(
          [for (final i in items) (i.id, i.k, i.cc, i.cu)],
          [(mid(1), 2, 1, 0), (mid(2), 1, 0, 0)],
        );
        expect((await receiveRecord()).close!.end, isFalse);
        expect(await epochOf(1), 1);
        expect(await row(mid(1)), isNull);
        expect(await row(mid(2)), isNull);

        // The next one: the first is a row with no engine call (in the end's
        // transaction, so not yet), the second hangs once.
        final second = await rig.receiver.pullLive(c1);
        expect(second.kind, ReceiveOutcomeKind.stopped);
        expect(processedCount(m1.ciphertext), 2);
        expect(processedCount(m2.ciphertext), 2);
        items = (await deferred()).items;
        expect([for (final i in items) i.cc], [1, 1]);
        expect(await epochOf(1), 1);

        // Then the walk ends with no engine call and the commit applies. A
        // bare catch-up may do it: neither item needs the engine any more.
        expect(await rig.crypto.catchUp(c1), CatchUpResult.current);
        expect(processedCount(m1.ciphertext), 2);
        expect(processedCount(m2.ciphertext), 2);
        for (final n in [1, 2]) {
          expect((await row(mid(n)))!.state, StoredMessageState.undecryptable);
        }
        expect(await deferredIds(), isEmpty);
        expect(await epochOf(1), 2);
      });

      test('sixteen final attempts on a hanging engine make one engine attempt '
          'in a lock hold', () async {
        await setUpJoined();
        // Step 2b: a final attempt reaches the engine only once the reconcile
        // entry is disarmed (the first pass does it).
        await prime();
        await putDeferred(
          DeferredRecord([
            for (var n = 101; n <= 100 + kDeferredMax; n++)
              heldItem(n, ct: [n, n, n]),
          ]),
        );
        engine().failAlways['process'] = deadline;

        Future<Object?> close() async {
          Object? refused;
          await rig.locks.run(c1, () async {
            try {
              await rig.receiver.completeEpoch(
                c1,
                const MlsPair(1, 1),
                priority: BudgetPriority.user,
              );
            } on Object catch (e) {
              refused = e;
            }
          });
          return refused;
        }

        // The bare sink reaches the walk's end and makes no engine call at
        // all (no pass has answered a probe for it): the end waits.
        expect(await close(), isA<Exception>());
        expect(engine().processed, isEmpty);
        expect((await receiveRecord()).close!.end, isFalse);

        // A pass's close walk makes the attempts, under the lock.
        await rig.receiver.pullLive(c1);
        // One attempt and its describe probe, not sixteen of each.
        expect(engine().processed, hasLength(1));
        expect(count('describe'), 1);
        expect((await receiveRecord()).close!.end, isFalse);
        expect(await deferredIds(), hasLength(kDeferredMax));
        expect(await rig.device.vault.messages(c1, limit: 20), isEmpty);

        await rig.receiver.pullLive(c1);
        expect(engine().processed, hasLength(2));
      });

      test('an undecryptable close walk rows its deferred items with no engine '
          'call', () async {
        await setUpJoined();
        final m1 = await say(bobGroup(), 1);
        failNext(m1, [internal]);
        await rig.receiver.pullLive(c1);

        await rig.locks.run(
          c1,
          () => rig.receiver.markEpochUndecryptable(
            c1,
            const MlsPair(1, 1),
            priority: BudgetPriority.user,
          ),
        );

        expect((await receiveRecord()).close!.end, isTrue);
        expect((await row(mid(1)))!.state, StoredMessageState.undecryptable);
        expect(processedCount(m1.ciphertext), 1);
        expect(await deferredIds(), isEmpty);
      });

      test("an orphan generation's group is deleted only with its deferred "
          "message's final attempt, in one transaction", () async {
        await setUpJoined();
        final bytes = messageBytes('from the kept generation');
        final m1 = await say(bobGroup(), 1, at: seconds(-1), bytes: bytes);
        failNext(m1, [internal, unavailable]);
        await rig.receiver.pullLive(c1);
        expect(await deferredIds(), [mid(1)]);
        await keepBesideGeneration2();

        // The orphan walk reaches its end while the engine is down: the final
        // attempt is owed, so the group stays and the slot is not cleared.
        final first = await rig.receiver.pullLive(c1);
        expect(first.kind, ReceiveOutcomeKind.stopped);
        expect(await epochOf(1), 1);
        expect(await deferredIds(), [mid(1)]);
        expect(await row(mid(1)), isNull);

        rig.clock.advance(kEngineBackoff);
        await rig.receiver.pullLive(c1);

        final r = (await row(mid(1)))!;
        expect(r.state, StoredMessageState.visible);
        expect(r.content, bytes);
        expect(await rig.device.vault.group(c1, 1), isNull);
        expect(await deferredIds(), isEmpty);
        expect((await receiveRecord()).orphan, isNull);
      });

      test('a close walk that ended before the generation moved makes its '
          "deferred message's final attempt before it deletes the "
          'group', () async {
        await setUpJoined();
        await say(bobGroup(), 1, at: const Duration(minutes: -10));
        // Step 2b: a final attempt reaches the engine only once the reconcile
        // entry is disarmed (the first pass does it).
        await rig.receiver.pullLive(c1);
        expect((await receiveRecord()).rec, isNull);
        await rig.locks.run(
          c1,
          () => rig.receiver.completeEpoch(
            c1,
            const MlsPair(1, 1),
            priority: BudgetPriority.user,
          ),
        );
        expect((await receiveRecord()).close!.end, isTrue);
        // A message of the pair deferred after the walk ended (the fast path
        // is not there to list it: stored as a transaction would leave it).
        final bytes = messageBytes('late');
        final late = await say(bobGroup(), 2, at: seconds(-5), bytes: bytes);
        rig.server.rewriteEpoch = (r) =>
            r..messages.removeWhere((m) => m.id == mid(2));
        rig.server.rewriteLive = (r) =>
            r..messages.removeWhere((m) => m.id == mid(2));
        await putDeferred(
          DeferredRecord([
            DeferredItem(
              id: mid(2),
              pair: const MlsPair(1, 1),
              at: late.createdAt.toDateTime().microsecondsSinceEpoch,
              da: rig.clock.now().microsecondsSinceEpoch,
              ct: Uint8List.fromList(late.ciphertext),
              rc: Uint8List.fromList(late.reportCommitment),
              fs: false,
              k: 1,
              la: rig.clock.now().microsecondsSinceEpoch,
              ru: 'bbbbbbbbbbbbbbbb',
            ),
          ]),
        );
        await keepBesideGeneration2();
        engine().failNext['process'] = unavailable;

        // The engine is down: the final attempt is owed, the group stays, and
        // the sink does not answer "walked" (catch-up would record the pair
        // and the next join would delete the group without the attempt).
        Object? refused;
        await rig.locks.run(c1, () async {
          try {
            await rig.receiver.completeEpoch(
              c1,
              const MlsPair(1, 1),
              priority: BudgetPriority.user,
            );
          } on Object catch (e) {
            refused = e;
          }
        });
        expect(refused, isA<Exception>());
        expect(await epochOf(1), 1);
        expect(await deferredIds(), [mid(2)]);
        // Nor does a pass delete it while the engine is held.
        await rig.receiver.pullLive(c1);
        expect(await epochOf(1), 1);
        expect(await deferredIds(), [mid(2)]);

        rig.clock.advance(kEngineBackoff);
        await rig.receiver.pullLive(c1);

        final r = (await row(mid(2)))!;
        expect(r.state, StoredMessageState.visible);
        expect(r.content, bytes);
        expect(await rig.device.vault.group(c1, 1), isNull);
        expect(await deferredIds(), isEmpty);
        expect((await receiveRecord()).close, isNull);
      });

      test('an ended undecryptable close walk below the current generation '
          'rows its deferred items with no engine call when its group is let '
          'go', () async {
        await setUpJoined();
        await say(bobGroup(), 1, at: const Duration(minutes: -10));
        await rig.receiver.pullLive(c1);
        await reconciled();
        // A message of the pair is deferred; the close walk of (1, 1) is at
        // its end in mode u (the epoch was marked undecryptable), with its
        // group still stored; then the device moved on to generation 2.
        final late = await say(bobGroup(), 2, at: seconds(-5));
        rig.server.rewriteEpoch = (r) =>
            r..messages.removeWhere((m) => m.id == mid(2));
        rig.server.rewriteLive = (r) =>
            r..messages.removeWhere((m) => m.id == mid(2));
        await putDeferred(
          DeferredRecord([
            DeferredItem(
              id: mid(2),
              pair: const MlsPair(1, 1),
              at: late.createdAt.toDateTime().microsecondsSinceEpoch,
              da: rig.clock.now().microsecondsSinceEpoch,
              ct: Uint8List.fromList(late.ciphertext),
              rc: Uint8List.fromList(late.reportCommitment),
              fs: false,
              k: 1,
              la: rig.clock.now().microsecondsSinceEpoch,
              ru: 'bbbbbbbbbbbbbbbb',
            ),
          ]),
        );
        await putReceiveRecord(
          (await receiveRecord()).copyWith(
            open: null,
            close: const WalkEntry(
              pair: MlsPair(1, 1),
              end: true,
              mode: WalkMode.undecryptable,
            ),
          ),
        );
        await keepBesideGeneration2();

        await rig.receiver.pullLive(c1);

        // The slot's mode decides, as at the walk's own end: never the
        // engine for a walk that was marked undecryptable.
        expect(processedCount(late.ciphertext), 0);
        final r = (await row(mid(2)))!;
        expect((r.state, r.content), (StoredMessageState.undecryptable, null));
        expect(await deferredIds(), isEmpty);
        expect(await rig.device.vault.group(c1, 1), isNull);
        expect((await receiveRecord()).close, isNull);
      });
    });

    group('single flight', () {
      test('a pass that throws does not stay the running pass', () async {
        late _FailingMessaging messaging;
        rig = await RigCrypto.create(
          messaging: (server) =>
              messaging = _FailingMessaging(server, 'user-a'),
        );
        bob = await RigPeer.create('bob');
        rig.keys.peers['ref-bob'] = [rigKeyDevice(bob.idString, bob.key)];
        await rig.accept(c1);
        rig.header(c1, 'ref-bob');
        offer = await rig.offer(c1, bob);
        expect(await rig.crypto.processWelcomes(), [c1]);
        t0 = rig.clock.now();
        // A receiver whose error reporter itself throws: the one way a pass
        // can end with an error (a pass reports a bug and goes on).
        var reporterThrows = true;
        final receiver = MessageReceiver(
          crypto: rig.crypto,
          session: rig.device.session,
          engine: () => rig.device.engine,
          messaging: rig.messaging,
          syncBudget: rig.syncBudget,
          readBudget: rig.readBudget,
          locks: rig.locks,
          contexts: rig.contexts,
          now: rig.clock.now,
          onChanged: rig.changed.add,
          ledger: rig.ledger,
          onUnexpectedError: (e, s) {
            if (reporterThrows) throw StateError('the reporter failed');
          },
        );
        messaging.failRead = true;

        await expectLater(receiver.pullLive(c1), throwsStateError);

        // Not the running pass any more: the next call starts a new one
        // instead of joining the failed one for good.
        expect(rig.contexts.of(c1).running, isNull);
        messaging.failRead = false;
        reporterThrows = false;
        final out = await receiver.pullLive(c1);
        expect(out.kind, ReceiveOutcomeKind.complete);
        expect(rig.contexts.of(c1).running, isNull);
      });
    });

    group('the engine holds (fix round 1: receiver-wide for device-level '
        'trouble)', () {
      const c2 = '22222222222222222222222222222222';

      /// This device joins a second conversation with bob; returns bob's
      /// group of it.
      Future<RigGroup> joinSecond() async {
        await rig.accept(c2);
        rig.header(c2, 'ref-bob');
        final second = await rig.offer(c2, bob);
        expect(await rig.crypto.processWelcomes(), [c2]);
        engine().calls.clear();
        return second.add.group;
      }

      /// Nothing answers: every engine call runs into its deadline.
      void hang() {
        for (final name in const ['process', 'describe', 'randomBytes']) {
          engine().failAlways[name] = deadline;
        }
      }

      int liveCalls() =>
          rig.server.calls.where((c) => c == 'listMlsMessages').length;

      test('a hung engine seen in one conversation holds engine work in every '
          'conversation', () async {
        await setUpJoined();
        final g2 = await joinSecond();
        await say(bobGroup(), 1);
        final n1 = await say(g2, 2, conversation: c2);
        hang();

        final first = await rig.receiver.pullLive(c1);
        expect(first.kind, ReceiveOutcomeKind.stopped);
        expect(first.until, rig.clock.now().add(kEngineBackoff));
        final calls = engine().calls.length;
        final listed = liveCalls();

        // The other conversation makes no engine call at all while the hold
        // stands, and says when it ends; its listing is not gated.
        final second = await rig.receiver.pullLive(c2);
        expect(second.kind, ReceiveOutcomeKind.stopped);
        expect(second.until, first.until);
        expect(engine().calls.length, calls);
        expect(processedCount(n1.ciphertext), 0);
        expect(liveCalls(), listed + 1);
        expect(
          (await DeferredRecords().read(rig.device.vault, c2)).record.items,
          isEmpty,
        );
        expect(await rig.device.vault.message(c2, mid(2)), isNull);

        // Nothing was lost: once the hold is over and the engine answers, the
        // other conversation's message decrypts.
        engine().failAlways.clear();
        rig.clock.advance(kEngineBackoff);
        await rig.receiver.pullLive(c2);
        expect(
          (await rig.device.vault.message(c2, mid(2)))!.state,
          StoredMessageState.visible,
        );
      });

      test('the receiver-wide hold doubles on a second device-level failure '
          'and clears on a success', () async {
        await setUpJoined();
        final g2 = await joinSecond();
        await say(bobGroup(), 1);
        await say(g2, 2, conversation: c2);
        hang();

        final first = await rig.receiver.pullLive(c1);
        expect(first.until, rig.clock.now().add(kEngineBackoff));
        // The second device-level result, seen by ANOTHER conversation.
        rig.clock.advance(kEngineBackoff);
        final second = await rig.receiver.pullLive(c2);
        expect(second.kind, ReceiveOutcomeKind.stopped);
        expect(second.until, rig.clock.now().add(kEngineBackoff * 2));
        // And the third.
        rig.clock.advance(kEngineBackoff * 2);
        await say(bobGroup(), 3, at: seconds(1));
        final third = await rig.receiver.pullLive(c1);
        expect(third.until, rig.clock.now().add(kEngineBackoff * 4));

        // Any engine success ends the doubling.
        engine().failAlways.clear();
        rig.clock.advance(kEngineBackoff * 4);
        await say(bobGroup(), 4, at: seconds(2));
        await rig.receiver.pullLive(c1);
        expect((await row(mid(4)))!.state, StoredMessageState.visible);
        hang();
        await say(g2, 5, at: seconds(3), conversation: c2);
        final after = await rig.receiver.pullLive(c2);
        expect(after.kind, ReceiveOutcomeKind.stopped);
        expect(after.until, rig.clock.now().add(kEngineBackoff));
      });

      test('app resume clears the engine holds', () async {
        await setUpJoined();
        await prime();
        final m1 = await say(bobGroup(), 1, at: seconds(1));
        failNext(m1, [unavailable]);
        final first = await rig.receiver.pullLive(c1);
        expect(first.kind, ReceiveOutcomeKind.stopped);
        expect(rig.receiver.engineHeldUntil, first.until);

        // The receiver-wide hold: no wait after a resume.
        resume();
        expect(rig.receiver.engineHeldUntil, isNull);
        expect(
          (await rig.receiver.pullLive(c1)).kind,
          ReceiveOutcomeKind.complete,
        );
        expect((await row(mid(1)))!.state, StoredMessageState.visible);

        // A conversation's own hold (a group-level failure) too.
        await say(bobGroup(), 2, at: seconds(2));
        engine().failState[RigEngine.key(await groupState())] = internal;
        final second = await rig.receiver.pullLive(c1);
        expect(second.kind, ReceiveOutcomeKind.stopped);
        expect((await receiveRecord()).gf!.n, 1);
        expect(rig.receiver.engineHeldUntil, isNull);
        engine().failState.clear();
        resume();
        expect(
          (await rig.receiver.pullLive(c1)).kind,
          ReceiveOutcomeKind.complete,
        );
        expect((await row(mid(2)))!.state, StoredMessageState.visible);
      });

      test('a group-level failure holds only its own conversation', () async {
        await setUpJoined();
        final g2 = await joinSecond();
        await say(bobGroup(), 1);
        await say(g2, 2, conversation: c2);
        engine().failState[RigEngine.key(await groupState())] = internal;

        final first = await rig.receiver.pullLive(c1);
        expect(first.kind, ReceiveOutcomeKind.stopped);
        expect((await receiveRecord()).gf!.n, 1);

        expect(
          (await rig.receiver.pullLive(c2)).kind,
          ReceiveOutcomeKind.complete,
        );
        expect(
          (await rig.device.vault.message(c2, mid(2)))!.state,
          StoredMessageState.visible,
        );
      });

      test('an unwitnessed crash whose device probe answers still doubles the '
          'receiver-wide hold', () async {
        await setUpJoined();
        final m1 = await say(bobGroup(), 1);
        final m2 = await say(bobGroup(), 2, at: seconds(1));
        // Each hangs, its describe probe fails and the device probe answers.
        failNext(m1, [deadline]);
        engine().failNext['describe'] = internal;

        final first = await rig.receiver.pullLive(c1);
        expect(first.kind, ReceiveOutcomeKind.stopped);
        expect(first.until, rig.clock.now().add(kEngineBackoff));
        expect(count('randomBytes'), 1);

        // The second in a row, with no other engine success between them:
        // the device probe's own answer does not start the wait again.
        rig.clock.advance(kEngineBackoff);
        failNext(m2, [deadline]);
        engine().failNext['describe'] = internal;
        final second = await rig.receiver.pullLive(c1);
        expect(second.kind, ReceiveOutcomeKind.stopped);
        expect(count('randomBytes'), 2);
        expect(second.until, rig.clock.now().add(kEngineBackoff * 2));
        expect(rig.receiver.engineHeldUntil, second.until);
      });

      test('the receiver-wide hold reads as none once its time has '
          'passed', () async {
        await setUpJoined();
        await prime();
        final m1 = await say(bobGroup(), 1, at: seconds(1));
        failNext(m1, [unavailable]);
        final first = await rig.receiver.pullLive(c1);
        expect(rig.receiver.engineHeldUntil, first.until);

        rig.clock.advance(kEngineBackoff - seconds(1));
        expect(rig.receiver.engineHeldUntil, first.until);
        rig.clock.advance(seconds(1));
        expect(rig.receiver.engineHeldUntil, isNull);
      });

      // The hold check INSIDE the retry's write body (fix round 2 replaced a
      // pin that proved nothing about it). The other conversation's retry is
      // allowed by its caller while no hold stands, then waits for the user's
      // one vault write lock behind this conversation's hanging engine call,
      // which sets the receiver-wide hold before that body starts.
      test('a retry that queued for the vault behind another conversation\'s '
          'hanging engine call makes no engine call once the hold is '
          'set', () async {
        await setUpJoined();
        final g2 = await joinSecond();
        // The other conversation holds a deferred message, due in a new run,
        // with nothing but an engine hold to keep it from the engine.
        final n1 = await say(g2, 2, conversation: c2);
        failNext(n1, [internal]);
        await rig.receiver.pullLive(c2);
        await reconciled(c2);
        nextRun();
        await say(bobGroup(), 1);
        final listed = liveCalls();
        final parked = Completer<void>();
        final answer = Completer<void>();
        engine().onProcessCall[engine().processed.length + 1] = () async {
          // This conversation's engine call is in flight inside its write
          // body until the test lets it run into its deadline.
          parked.complete();
          await answer.future;
          throw deadline;
        };
        final running = rig.receiver.pullLive(c1);
        await parked.future;
        // The other conversation's pass is started HERE, by the test (started
        // from the engine hook it would run in the zone of the first write
        // body, and the vault's mutex would refuse its write as re-entrant
        // instead of queueing it). Its probe is answered with its stored
        // token on a gap page (not processed: no write) and a walk backoff
        // stands, so the first vault write its pass asks for is its retry.
        rig.server.rewriteLive = (r) => r..gapPageToken = 'gap';
        rig.contexts.of(c2).walkBackoffUntil = rig.clock.now().add(
          kWalkBackoffMax,
        );
        final queued = Completer<void>();
        rig.device.onWriteAsked = () {
          if (!queued.isCompleted) queued.complete();
        };
        final other = rig.receiver.pullLive(c2);
        await queued.future;
        rig.device.onWriteAsked = null;
        // The retry's write is queued behind the first body. Only now does
        // the engine call run into its deadline, and nothing answers after
        // it: the receiver-wide hold is set before the retry's body starts.
        hang();
        answer.complete();

        final first = await running;
        final second = await other;
        rig.server.rewriteLive = null;

        expect(first.kind, ReceiveOutcomeKind.stopped);
        expect(rig.receiver.engineHeldUntil, isNotNull);
        expect(second.kind, ReceiveOutcomeKind.stopped);
        // Both probes were answered (the first conversation's, then the
        // other's with its stored token).
        expect(liveCalls(), listed + 2);
        // The hold was set while the retry waited: it made no engine call.
        expect(processedCount(n1.ciphertext), 1);
        final item = (await DeferredRecords().read(
          rig.device.vault,
          c2,
        )).record.items;
        expect([for (final i in item) (i.k, i.cc, i.cu)], [(1, 0, 0)]);
      });

      // Inverted in fix round 2 (it was `a pass stopped by a failed call still
      // retries a due deferred item`): a pass that listed nothing has not
      // seen whether the message was taken down.
      test('a due retry in a pass whose probe failed does not reach the '
          'engine', () async {
        await setUpJoined();
        final m1 = await say(bobGroup(), 1);
        failNext(m1, [internal]);
        await rig.receiver.pullLive(c1);
        expect(await deferredIds(), [mid(1)]);
        // Nothing else keeps it from the engine: the since token is stored,
        // no reconcile is armed, no hold stands and the item is due.
        await reconciled();
        nextRun();
        rig.server.onCall = (c) async {
          if (c == 'listMlsMessages') throw const NetworkException('rig');
        };

        final out = await rig.receiver.pullLive(c1);
        rig.server.onCall = null;

        expect(out.kind, ReceiveOutcomeKind.stopped);
        expect(rig.receiver.engineHeldUntil, isNull);
        expect(processedCount(m1.ciphertext), 1);
        expect(await row(mid(1)), isNull);
        expect(await deferredIds(), [mid(1)]);

        // The next pass's probe is answered with the stored token: retried.
        rig.clock.advance(kWalkBackoff);
        await rig.receiver.pullLive(c1);
        expect(processedCount(m1.ciphertext), 2);
        expect((await row(mid(1)))!.state, StoredMessageState.visible);
        expect(await deferredIds(), isEmpty);
      });
    });

    group('a deferred message that is taken down, cleared or unreadable '
        '(§7.3, §7.6, §8.1)', () {
      /// Message [n] is deferred by a first pull (the since token is saved).
      Future<pb.Message> deferOne(int n, {Duration at = Duration.zero}) async {
        final m = await say(bobGroup(), n, at: at);
        failNext(m, [internal]);
        await rig.receiver.pullLive(c1);
        expect(await deferredIds(), contains(mid(n)));
        return m;
      }

      test('a removed state seen for a deferred id writes a removed row and '
          'purges the item in one transaction', () async {
        await setUpJoined();
        // An older since token stays valid after the takedown (Task 13).
        rig.server.takedownRetiresSince = false;
        final m1 = await deferOne(1);
        rig.server.tombstone(c1, mid(1), MessageState.MESSAGE_STATE_REMOVED);
        rig.changed.clear();
        // One transaction: when the row cannot be written the item stays.
        rig.device.cipher.failSeal = (label) =>
            label.startsWith('vault_messages.');
        await rig.receiver.pullLive(c1);
        expect(await deferredIds(), [mid(1)]);
        rig.device.cipher.failSeal = null;
        expect(await row(mid(1)), isNull);

        await rig.receiver.pullLive(c1);

        final r = (await row(mid(1)))!;
        expect(r.state, StoredMessageState.removed);
        expect(r.content, isNull);
        expect(r.mine, isFalse);
        expect(r.createdAtMicros, t0.microsecondsSinceEpoch);
        expect(await deferredIds(), isEmpty);
        expect(processedCount(m1.ciphertext), 1);
        expect(
          rig.contexts.of(c1).tombstoned[mid(1)],
          StoredMessageState.removed,
        );
        expect(rig.changed, contains(c1));
      });

      test('a deleted-account state seen for a deferred id writes that row, '
          'and at or before cleared_at the item is only purged', () async {
        await setUpJoined();
        // An older since token stays valid after the takedown (Task 13).
        rig.server.takedownRetiresSince = false;
        await deferOne(1);
        await deferOne(2, at: seconds(10));
        final s = await sync();
        await rig.device.vault.transaction(
          (tx) => tx.putConversationSync(
            c1,
            s.copyWith(
              clearedAtMicros: t0.add(seconds(5)).microsecondsSinceEpoch,
            ),
          ),
        );
        for (final n in [1, 2]) {
          rig.server.tombstone(
            c1,
            mid(n),
            MessageState.MESSAGE_STATE_DELETED_ACCOUNT,
          );
        }

        await rig.receiver.pullLive(c1);

        expect(await row(mid(1)), isNull);
        expect((await row(mid(2)))!.state, StoredMessageState.deletedAccount);
        expect(await deferredIds(), isEmpty);
      });

      test('a tombstone on a probe page that is not processed still ends its '
          'deferred message as a removed row', () async {
        await setUpJoined();
        // An older since token stays valid after the takedown (Task 13).
        rig.server.takedownRetiresSince = false;
        final m1 = await deferOne(1);
        rig.server.tombstone(c1, mid(1), MessageState.MESSAGE_STATE_REMOVED);
        // A gapped page: never processed as a batch.
        rig.server.rewriteLive = (r) => r..gapPageToken = 'gap';
        rig.server.rewriteEpoch = (r) =>
            r..messages.removeWhere((m) => m.id == mid(1));

        await rig.receiver.pullLive(c1);

        expect((await row(mid(1)))!.state, StoredMessageState.removed);
        expect(await deferredIds(), isEmpty);
        expect(processedCount(m1.ciphertext), 1);
      });

      test('a tombstone on a probe page that is not processed is noted for the '
          'run even when its write never starts', () async {
        await setUpJoined();
        // An older since token stays valid after the takedown (Task 13).
        rig.server.takedownRetiresSince = false;
        final m1 = await deferOne(1);
        await reconciled();
        // A later run, past the retry spacing: the item is due.
        nextRun();
        rig.server.tombstone(c1, mid(1), MessageState.MESSAGE_STATE_REMOVED);
        // A gapped page: never processed as a batch. The first write asked
        // for after it was listed (the one for its tombstones) fails before
        // its body runs.
        var listed = false;
        rig.server.rewriteLive = (r) {
          // The rig's strict hook: the next write asked for never starts.
          if (!listed) rig.device.failNextWriteAsked = true;
          listed = true;
          return r..gapPageToken = 'gap';
        };
        rig.server.rewriteEpoch = (r) =>
            r..messages.removeWhere((m) => m.id == mid(1));

        await rig.receiver.pullLive(c1);

        // The probe was answered with the stored token, so the due retry was
        // allowed: only the note keeps the stored ciphertext from the engine
        // (it would decrypt, and a removed message would be stored as
        // visible).
        expect(rig.device.writesRefused, 1);
        expect(
          rig.contexts.of(c1).tombstoned[mid(1)],
          StoredMessageState.removed,
        );
        expect(processedCount(m1.ciphertext), 1);
        expect((await row(mid(1)))!.state, StoredMessageState.removed);
        expect(await deferredIds(), isEmpty);
      });

      test(
        'a tombstone on the page of a probe with no since token is noted for '
        'the run even when the write that arms the reconcile entry never '
        'starts',
        () async {
          await setUpJoined();
          await say(bobGroup(), 1);
          rig.server.tombstone(c1, mid(1), MessageState.MESSAGE_STATE_REMOVED);
          var listed = false;
          rig.server.rewriteLive = (r) {
            // The first write asked for after the page was listed is the one
            // that arms the entry.
            if (!listed) rig.device.failNextWriteAsked = true;
            listed = true;
            return r;
          };

          await rig.receiver.pullLive(c1);

          expect(rig.device.writesRefused, 1);
          expect(
            rig.contexts.of(c1).tombstoned[mid(1)],
            StoredMessageState.removed,
          );
        },
      );

      test('a tombstone for an id that is neither stored nor deferred writes '
          'nothing and is remembered for the run', () async {
        await setUpJoined();
        // An older since token stays valid after the takedown (Task 13).
        rig.server.takedownRetiresSince = false;
        await prime();
        await say(bobGroup(), 1, at: seconds(1));
        rig.server.tombstone(c1, mid(1), MessageState.MESSAGE_STATE_REMOVED);

        await rig.receiver.pullLive(c1);

        expect(await row(mid(1)), isNull);
        expect(
          rig.contexts.of(c1).tombstoned[mid(1)],
          StoredMessageState.removed,
        );
      });

      test('a replayed deferred record never stores a taken-down message as '
          'visible', () async {
        await setUpJoined();
        // An older since token stays valid after the takedown (Task 13).
        rig.server.takedownRetiresSince = false;
        final m1 = await deferOne(1);
        final key = DeferredRecords.keyOf(c1);
        final held = (await rig.sealedSetting(key))!;
        rig.server.tombstone(c1, mid(1), MessageState.MESSAGE_STATE_REMOVED);
        await rig.receiver.pullLive(c1);
        expect((await row(mid(1)))!.state, StoredMessageState.removed);

        // Someone with the vault file puts the old record back, and the app
        // starts again (the tombstones seen in the run are forgotten).
        await rig.replaySealedSetting(key, held);
        expect(await deferredIds(), [mid(1)]);
        await rig.restart();
        rig.clock.advance(kDeferredRetrySpacing);
        await rig.receiver.pullLive(c1);

        final r = (await row(mid(1)))!;
        expect(r.state, StoredMessageState.removed);
        expect(r.content, isNull);
        expect(await deferredIds(), isEmpty);
        expect(processedCount(m1.ciphertext), 1);

        // The same at the final attempt of its close walk.
        await rig.replaySealedSetting(key, held);
        await bobSelfUpdate();
        expect(await rig.crypto.catchUp(c1), CatchUpResult.current);
        expect((await row(mid(1)))!.state, StoredMessageState.removed);
        expect(await deferredIds(), isEmpty);
        expect(processedCount(m1.ciphertext), 1);
      });

      test('a deferred message is not retried between a token retirement and '
          'the next listing', () async {
        await setUpJoined();
        final m1 = await deferOne(1);
        final token = (await sync()).sinceToken;
        expect(token, isNotEmpty);
        // The message is taken down, and the server retires the since token
        // that would have listed the change.
        rig.server.tombstone(c1, mid(1), MessageState.MESSAGE_STATE_REMOVED);
        rig.server.retiredSince.add(token);
        // A later run, past the retry spacing: the item is due.
        nextRun();

        // The retirement pass has listed nothing when its retries run: the
        // stored ciphertext must not reach the engine (it would decrypt, and
        // a removed message would be stored as visible).
        final out = await rig.receiver.pullLive(c1);
        expect(out.kind, ReceiveOutcomeKind.more);
        expect((await sync()).sinceToken, '');
        expect(processedCount(m1.ciphertext), 1);
        expect(await row(mid(1)), isNull);
        expect(await deferredIds(), [mid(1)]);

        // The next listings show its state: a removed row, never the engine.
        for (var i = 0; i < 3 && await row(mid(1)) == null; i++) {
          await rig.receiver.pullLive(c1);
          expect(processedCount(m1.ciphertext), 1);
        }
        final r = (await row(mid(1)))!;
        expect(r.state, StoredMessageState.removed);
        expect(r.content, isNull);
        expect(await deferredIds(), isEmpty);
      });

      test('a deferred message is not retried while a reconcile is armed, even '
          'after a new since token was saved', () async {
        await setUpJoined();
        final m1 = await deferOne(1);
        await reconciled();
        final token = (await sync()).sinceToken;
        // The message is taken down and the since token that would have
        // listed the change is retired. No listing after the retirement
        // carries the change: not the page of the probe that arms the
        // reconcile entry, and not the open walk's pages. Only the by-id
        // tombstone listing (step 2b) could show it.
        rig.server.tombstone(c1, mid(1), MessageState.MESSAGE_STATE_REMOVED);
        rig.server.retiredSince.add(token);
        rig.server.rewriteLive = (r) =>
            r..messages.removeWhere((m) => m.id == mid(1));
        rig.server.rewriteEpoch = (r) =>
            r..messages.removeWhere((m) => m.id == mid(1));
        // Step 2b: and the by-id listing is not available (an older server),
        // so the entry stays armed for the whole test.
        rig.server.tombstoneError = () => const UnknownApiException('x');
        // A later run, past the retry spacing: the item is due.
        nextRun();

        // The retirement.
        final retired = await rig.receiver.pullLive(c1);
        expect(retired.kind, ReceiveOutcomeKind.more);
        expect((await sync()).sinceToken, '');
        expect((await receiveRecord()).rec!.armed, isFalse);

        // The probe with no token arms the entry, and the open walk's end
        // saves a NEW since token: the stored token is no longer empty.
        for (var i = 0; i < 3 && (await sync()).sinceToken.isEmpty; i++) {
          await rig.receiver.pullLive(c1);
        }
        final saved = (await sync()).sinceToken;
        expect(saved, isNotEmpty);
        expect(saved, isNot(token));
        expect((await receiveRecord()).rec!.armed, isTrue);
        expect(processedCount(m1.ciphertext), 1);
        expect(await row(mid(1)), isNull);

        // A pass whose probe is answered with the new stored token: the
        // armed entry alone still keeps the stored ciphertext from the
        // engine (it would decrypt, and a removed message would be stored as
        // visible).
        final calls = rig.server.calls.length;
        await rig.receiver.pullLive(c1);
        expect(rig.server.calls.skip(calls), contains('listMlsMessages'));
        expect((await sync()).sinceToken, isNotEmpty);
        expect((await receiveRecord()).rec!.armed, isTrue);
        expect(processedCount(m1.ciphertext), 1);
        expect(await row(mid(1)), isNull);
        expect(await deferredIds(), [mid(1)]);
      });

      test('a deferred retry runs after a probe answered with the stored '
          'token', () async {
        await setUpJoined();
        final m1 = await deferOne(1);
        await reconciled();
        nextRun();
        // A walk backoff alone does not skip the retry.
        final until = rig.clock.now().add(kWalkBackoff);
        rig.contexts.of(c1).walkBackoffUntil = until;
        final calls = rig.server.calls.length;

        final out = await rig.receiver.pullLive(c1);

        expect(out.kind, ReceiveOutcomeKind.stopped);
        expect(out.until, until);
        expect(rig.server.calls.skip(calls), ['listMlsMessages']);
        expect(processedCount(m1.ciphertext), 2);
        expect((await row(mid(1)))!.state, StoredMessageState.visible);
        expect(await deferredIds(), isEmpty);
      });

      test('a tombstone on a fast-path page whose batch stopped before it '
          'still keeps its deferred message from the engine', () async {
        await setUpJoined();
        // An older since token stays valid after the takedown (Task 13).
        rig.server.takedownRetiresSince = false;
        final m1 = await deferOne(1);
        await reconciled();
        nextRun();
        // The fast path's page: a new message that sorts first, then the
        // takedown of the deferred one.
        await say(bobGroup(), 2, at: seconds(-1));
        rig.server.tombstone(c1, mid(1), MessageState.MESSAGE_STATE_REMOVED);
        // The new message's row cannot be written: the batch stops at it,
        // before it reaches the tombstone.
        rig.device.cipher.failSeal = (label) =>
            label.startsWith('vault_messages.');

        await rig.receiver.pullLive(c1);
        rig.device.cipher.failSeal = null;

        // The probe was answered with the stored token, so the retry was
        // allowed; the page's tombstone was noted before the batch ran (the
        // open walk's settle listing stops at the same message).
        expect(await row(mid(2)), isNull);
        expect(processedCount(m1.ciphertext), 1);
        expect(await row(mid(1)), isNull);
        expect(await deferredIds(), [mid(1)]);

        await rig.receiver.pullLive(c1);
        expect((await row(mid(1)))!.state, StoredMessageState.removed);
        expect(await deferredIds(), isEmpty);
        expect(processedCount(m1.ciphertext), 1);
      });

      test('a retry with an empty since token still runs the checks that need '
          'no engine', () async {
        await setUpJoined();
        await deferOne(1);
        final s = await sync();
        await rig.device.vault.transaction(
          (tx) => tx.putConversationSync(c1, s.copyWith(sinceToken: '')),
        );
        // Its generation's group is gone (a reset), and no listing can
        // re-establish the token.
        await rig.device.vault.transaction((tx) => tx.deleteGroup(c1, 1));

        await rig.receiver.pullLive(c1);

        expect((await sync()).sinceToken, '');
        expect((await row(mid(1)))!.state, StoredMessageState.undecryptable);
        expect(await deferredIds(), isEmpty);
      });

      test('the deferred-record hint is set only after its transaction '
          'committed', () async {
        await setUpJoined();
        await deferOne(1);
        rig.server.tombstone(c1, mid(1), MessageState.MESSAGE_STATE_REMOVED);
        // The transaction that would write the removed row and drop the item
        // fails.
        rig.device.cipher.failSeal = (label) =>
            label.startsWith('vault_messages.');
        Object? refused;
        await rig.locks.run(c1, () async {
          try {
            await rig.receiver.completeEpoch(
              c1,
              const MlsPair(1, 1),
              priority: BudgetPriority.user,
            );
          } on Object catch (e) {
            refused = e;
          }
        });
        rig.device.cipher.failSeal = null;

        expect(refused, isA<Exception>());
        expect(await deferredIds(), [mid(1)]);
        // The item is still held, and the hint does not say otherwise.
        expect(rig.contexts.of(c1).deferredEmpty, isFalse);
      });

      test('a stale empty hint costs one engine attempt and nothing '
          'else', () async {
        await setUpJoined();
        final m1 = await deferOne(1);
        // The probe page is not processed, so the open walk lists the message
        // again; while that page is in flight the hint goes stale (it says
        // the record is empty: the file changed under the running app).
        rig.server.rewriteLive = (r) => r..gapPageToken = 'gap';
        rig.server.afterEpochAnswer = () async {
          rig.contexts.of(c1).deferredEmpty = true;
        };

        await rig.receiver.pullLive(c1);
        rig.server.afterEpochAnswer = null;

        // One attempt on a message the record held; it is stored once, and
        // the end-of-pass retries (which read the record fresh) drop the item
        // for its stored row.
        expect(processedCount(m1.ciphertext), 2);
        expect((await row(mid(1)))!.state, StoredMessageState.visible);
        expect(await rig.device.vault.messages(c1, limit: 10), hasLength(1));
        expect(await deferredIds(), isEmpty);
      });

      test('cleared_at purges deferred items at or before it in the delete '
          'transaction', () async {
        await setUpJoined();
        await say(bobGroup(), 9, at: seconds(-1));
        await deferOne(1);
        await deferOne(2, at: seconds(10));
        expect((await row(mid(9)))!.state, StoredMessageState.visible);
        rig.clock.advance(seconds(30));
        rig.server.clearedAt[c1] = t0.add(seconds(5));
        // One transaction: when the record cannot be written, no row is
        // deleted either.
        rig.device.cipher.failSeal = (label) =>
            label.startsWith('vault_settings.');
        await rig.receiver.applyClearedAtOnce(c1);
        rig.device.cipher.failSeal = null;
        expect(await row(mid(9)), isNotNull);
        expect(await deferredIds(), [mid(1), mid(2)]);
        rig.changed.clear();

        await rig.receiver.applyClearedAtOnce(c1);

        expect(await row(mid(9)), isNull);
        expect(await deferredIds(), [mid(2)]);
        expect(rig.changed, contains(c1));
      });

      test('purgeDeferredIn removes the items at or before a time in the '
          "caller's transaction", () async {
        await setUpJoined();
        await deferOne(1);
        await deferOne(2, at: seconds(10));
        final v = rig.device.vault;

        await v.transaction(
          (tx) => rig.receiver.purgeDeferredIn(
            v,
            tx,
            c1,
            t0.add(seconds(5)).microsecondsSinceEpoch,
          ),
        );

        expect(await deferredIds(), [mid(2)]);
      });

      test('deferredView lists ids and times newest first and hides those at '
          'or before cleared_at', () async {
        await setUpJoined();
        expect(await rig.receiver.deferredView(c1), isEmpty);
        await deferOne(1);
        await deferOne(2, at: seconds(10));
        await deferOne(3, at: seconds(20));

        final all = await rig.receiver.deferredView(c1);
        expect(
          [for (final d in all) (d.id, d.atMicros)],
          [
            for (final (n, s) in [(3, 20), (2, 10), (1, 0)])
              (mid(n), t0.add(seconds(s)).microsecondsSinceEpoch),
          ],
        );

        final s = await sync();
        await rig.device.vault.transaction(
          (tx) => tx.putConversationSync(
            c1,
            s.copyWith(
              clearedAtMicros: t0.add(seconds(10)).microsecondsSinceEpoch,
            ),
          ),
        );
        expect(
          [for (final d in await rig.receiver.deferredView(c1)) d.id],
          [mid(3)],
        );
      });

      test('an unreadable deferred record resets every walk of the '
          'conversation to its start', () async {
        await setUpJoined();
        final bytes = messageBytes('lost with the record');
        final m1 = await say(bobGroup(), 1, bytes: bytes);
        await say(bobGroup(), 2, at: seconds(1));
        failNext(m1, [internal]);
        await rig.receiver.pullLive(c1);
        expect((await receiveRecord()).open!.end, isTrue);
        final key = DeferredRecords.keyOf(c1);
        await rig.replaySealedSetting(key, Uint8List.fromList([1, 2, 3]));
        rig.server.epochRequests.clear();

        await rig.receiver.pullLive(c1);

        // Replaced by an empty record; the walk listed again from the start
        // and the lost message, listed unstored, was processed as first
        // sight.
        expect(orderedTokens(const MlsPair(1, 1)).first, '');
        final r = (await row(mid(1)))!;
        expect(r.state, StoredMessageState.visible);
        expect(r.content, bytes);
        expect(await deferredIds(), isEmpty);
        expect(processedCount(m1.ciphertext), 2);
        // Reported once, by its step name only.
        expect(rig.unexpected, hasLength(1));
        final e = rig.unexpected.single as E2eePipelineError;
        expect(e.step, 'receive.deferred.read');
        rig.unexpected.clear();

        // Not reset again: the record reads now.
        rig.server.epochRequests.clear();
        await rig.receiver.pullLive(c1);
        expect(orderedTokens(const MlsPair(1, 1)), isNot(contains('')));
        expect(rig.unexpected, isEmpty);
      });

      test('an unreadable deferred record resets a close walk too and nothing '
          'is written by the body that met it', () async {
        await setUpJoined();
        await deferOne(1);
        final key = DeferredRecords.keyOf(c1);
        await putReceiveRecord(
          const ReceiveRecord(
            close: WalkEntry(
              pair: MlsPair(1, 1),
              t: 'tok',
              s: 'tok',
              r: false,
              end: true,
            ),
          ),
        );
        await rig.replaySealedSetting(key, Uint8List.fromList([1, 2, 3]));

        await rig.receiver.pullLive(c1);

        final close = (await receiveRecord()).close!;
        expect(rig.unexpected, hasLength(1));
        rig.unexpected.clear();
        // The reset walk listed again from the start and ended again.
        expect(orderedTokens(const MlsPair(1, 1)).first, '');
        expect(close.end, isTrue);
        expect((await row(mid(1)))!.state, StoredMessageState.visible);
      });
    });
  }
}

/// The rig's repository with one fault: while [failRead] is set, asking for
/// the read hold throws an [Error] (a bug in a dependency, as a pass sees
/// it: outside every expected failure).
class _FailingMessaging extends RigMessaging {
  _FailingMessaging(super.server, super.user);

  bool failRead = false;

  @override
  RateLimitedException? rateLimitedFor() =>
      failRead ? throw UnimplementedError('rig') : super.rateLimitedFor();
}
