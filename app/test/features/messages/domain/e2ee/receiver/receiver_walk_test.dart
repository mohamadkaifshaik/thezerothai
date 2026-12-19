import 'dart:async';
import 'dart:typed_data';

import 'package:dzeroth/core/crypto/crypto_types.dart';
import 'package:dzeroth/core/crypto/mls_derivations.dart';
import 'package:dzeroth/core/crypto/mls_pair.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/vault/secure_vault.dart';
import 'package:dzeroth/features/messages/domain/e2ee/conversation/conversation_crypto.dart';
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/e2ee_types.dart';
import 'package:dzeroth/features/messages/domain/e2ee/receiver/message_receiver.dart';
import 'package:dzeroth/features/messages/domain/e2ee/receiver/receive_record.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sync/sync_budget.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as ts;

import 'receiver_fixture.dart';

void main() => _WalkCases().register();

class _WalkCases extends ReceiverFixture {
  void register() {
    group('durable walks (C1)', () {
      test('an epoch of 5000 messages completes across passes and across a '
          'restart, refetching at most one page, and its commit applies', () async {
        // Scaled tenfold (M7): 500 messages in pages of 5 are the 100 pages
        // of 5000 messages in pages of 50.
        const pageSize = 5;
        const count = 500;
        await setUpJoined(pageSize: pageSize);
        final sent = await sayMany(
          1,
          count,
          start: const Duration(minutes: -10),
        );
        await bobSelfUpdate();
        final listed = <String>[];
        rig.server.rewriteEpoch = (real) {
          listed.addAll(real.messages.map((m) => m.id));
          return real;
        };

        // The sink lists 2 pages under the lock, then leaves the walk pending.
        expect(await rig.crypto.catchUp(c1), CatchUpResult.interrupted);
        expect(rig.contexts.of(c1).catchUpDueAt, const MlsPair(1, 1));
        var passes = 0;
        var killed = false;
        // The pass that ends the close walk applies the commit (I2).
        while ((await rig.device.vault.group(c1, 1))!.epoch == 1) {
          if (++passes == 4) {
            // The app is killed while the third message of a page is being
            // decrypted: that pass never returns; the app starts again.
            final inFlight = Completer<void>();
            rig.device.engine.onProcessCall[rig.device.engine.processed.length +
                3] = () {
              inFlight.complete();
              return Completer<void>().future;
            };
            unawaited(rig.receiver.pullLive(c1));
            await inFlight.future;
            await rig.restart();
            killed = true;
            continue;
          }
          await rig.receiver.pullLive(c1);
          expect(passes, lessThan(40));
        }
        expect(killed, isTrue);
        expect(await rig.crypto.catchUp(c1), CatchUpResult.current);

        expect((await rig.device.vault.group(c1, 1))!.epoch, 2);
        // At most the page in flight was listed again, and only its message
        // in flight was given to the engine again.
        expect(
          listed.length - listed.toSet().length,
          lessThanOrEqualTo(pageSize),
        );
        expect(listed.toSet(), hasLength(count));
        final wires = {
          for (final m in sent) String.fromCharCodes(m.ciphertext),
        };
        final decrypts = rig.device.engine.processed
            .where((w) => wires.contains(String.fromCharCodes(w)))
            .length;
        expect(decrypts, inInclusiveRange(count, count + 1));
        final tokens = orderedTokens(const MlsPair(1, 1));
        expect(tokens.length, lessThanOrEqualTo(count ~/ pageSize + 2));
        final rows = await rig.device.vault.messages(c1, limit: 600);
        expect(
          rows.where((m) => m.state == StoredMessageState.visible),
          hasLength(count),
        );
      }, timeout: const Timeout(Duration(minutes: 2)));

      test(
        'a walk resumes from the stored cursor after a restart in the middle '
        'of a page',
        () async {
          await setUpJoined();
          final sent = await sayMany(
            1,
            80,
            start: const Duration(minutes: -10),
          );
          // The app is killed while page 2's tenth message (the 60th process
          // call) is being decrypted: the pass never returns.
          final inFlight = Completer<void>();
          rig.device.engine.onProcessCall[60] = () {
            inFlight.complete();
            return Completer<void>().future;
          };
          unawaited(rig.receiver.pullLive(c1));
          await inFlight.future;

          expect((await row(mid(59)))!.state, StoredMessageState.visible);
          expect(await row(mid(60)), isNull);
          final page2 = orderedTokens(const MlsPair(1, 1)).last;
          expect(page2, isNotEmpty);
          expect((await receiveRecord()).open!.t, page2);

          // The receiver is dropped; the same vault file is opened again.
          await rig.restart();
          rig.server.epochRequests.clear();
          await rig.receiver.pullLive(c1);

          expect(orderedTokens(const MlsPair(1, 1)).first, page2);
          for (var i = 1; i <= 80; i++) {
            expect((await row(mid(i)))!.state, StoredMessageState.visible);
          }
          // Only the message in flight was given to the engine twice.
          for (final m in sent) {
            expect(processedCount(m.ciphertext), m.id == mid(60) ? 2 : 1);
          }
        },
      );

      test('an oversized next or resume token is treated as refused', () async {
        await setUpJoined();
        await sayMany(1, 3, start: const Duration(minutes: -10));
        final long = 'x' * (kMaxTokenChars + 1);
        var n = 0;
        rig.server.rewriteEpoch = (real) => switch (++n) {
          1 => real.deepCopy()..nextPageToken = long,
          2 => real.deepCopy()..resumePageToken = long,
          _ => real,
        };
        // Before the second and third listings: nothing of the pages with an
        // oversized token was processed.
        final before = <StoredMessage?>[];
        rig.server.afterEpochAnswer = () async {
          if (n >= 1) before.add(await row(mid(1)));
        };

        await rig.receiver.pullLive(c1);

        expect(before, [null, null]);
        // Each was a refused token: the walk listed again from the start.
        expect(orderedTokens(const MlsPair(1, 1)), ['', '', '']);
        expect(rig.contexts.of(c1).orderViolation, 0);
        for (var i = 1; i <= 3; i++) {
          expect((await row(mid(i)))!.state, StoredMessageState.visible);
        }
        expect((await receiveRecord()).open!.end, isTrue);
      });

      test(
        'a page whose next token holds control characters is refused and the '
        'record still decodes',
        () async {
          await setUpJoined();
          final sent = await sayMany(
            1,
            60,
            start: const Duration(minutes: -10),
          );
          final shape = RegExp(r'^[\x21\x23-\x5b\x5d-\x7e]*$');
          // Page 1 is full; its next and resume tokens are 1,024 × U+0001 (six
          // bytes each in JSON).
          final bad = '\u0001' * kMaxTokenChars;
          var n = 0;
          rig.server.rewriteEpoch = (real) => ++n == 1
              ? (real.deepCopy()
                  ..nextPageToken = bad
                  ..resumePageToken = bad)
              : real;
          // Before the second listing: nothing of page 1 was processed.
          final before = <StoredMessage?>[];
          rig.server.afterEpochAnswer = () async {
            if (n == 1 && before.isEmpty) before.add(await row(mid(1)));
          };

          await rig.receiver.pullLive(c1);

          expect(before, [null]);
          // The token was refused: the walk listed again from the start, and no
          // token outside the shape was ever sent or stored.
          final tokens = orderedTokens(const MlsPair(1, 1));
          expect(tokens.take(2), ['', '']);
          expect(tokens.where((t) => !shape.hasMatch(t)), isEmpty);
          expect(rig.contexts.of(c1).orderViolation, 0);
          final bytes = await rig.device.vault.setting(
            ReceiveRecords.keyOf(c1),
          );
          final stored = ReceiveRecord.decode(bytes!);
          for (final t in [stored.open!.t, stored.open!.s, stored.anchor]) {
            expect(shape.hasMatch(t), isTrue);
          }
          expect(stored.open!.end, isTrue);
          for (final m in sent) {
            expect((await row(m.id))!.state, StoredMessageState.visible);
          }
        },
      );

      test('a page goes stale when only the record serial changed', () async {
        await setUpJoined();
        final sent = await sayMany(1, 60, start: const Duration(minutes: -10));
        // While page 1 is in flight, a record write elsewhere bumps the serial;
        // the pair and the token of the entry are unchanged.
        rig.server.afterEpochAnswer = () async {
          rig.server.afterEpochAnswer = null;
          rig.contexts.of(c1).serial++;
        };

        await rig.receiver.pullLive(c1);

        expect(rig.contexts.of(c1).discardedPages, 1);
        expect(orderedTokens(const MlsPair(1, 1)).take(2), ['', '']);
        for (final m in sent) {
          expect(processedCount(m.ciphertext), 1);
          expect((await row(m.id))!.state, StoredMessageState.visible);
        }
      });

      test(
        'a page stops when its pass goes stale in the middle of it',
        () async {
          await setUpJoined();
          final sent = await sayMany(
            1,
            10,
            start: const Duration(minutes: -10),
          );
          // While the fourth message is decrypted, another tab takes the vault:
          // the session stops its writers at once.
          final engine = rig.device.engine;
          engine.onProcessCall[engine.processed.length + 4] = () async {
            rig.device.owner!.steal();
          };
          rig.changed.clear();

          final out = await rig.receiver.pullLive(c1);

          expect(out.kind, ReceiveOutcomeKind.stopped);
          // The message whose body was running commits; nothing after it is
          // given to the engine or written, and the cursor did not move.
          expect(engine.processed, hasLength(4));
          expect(rig.changed, contains(c1));

          await rig.restart();
          expect((await receiveRecord()).open!.t, '');
          for (var i = 1; i <= 4; i++) {
            expect((await row(mid(i)))!.state, StoredMessageState.visible);
          }
          expect(await row(mid(5)), isNull);

          // The next run lists the page again; stored messages are skipped.
          await rig.receiver.pullLive(c1);
          for (final m in sent) {
            expect(processedCount(m.ciphertext), 1);
            expect((await row(m.id))!.state, StoredMessageState.visible);
          }
        },
      );

      test('an unreadable or older receive record only re-lists pages and '
          'stores every message once', () async {
        await setUpJoined();
        final sent = await sayMany(1, 120, start: const Duration(minutes: -10));
        rig.device.engine.failProcessCall[51] = const MlsException(
          MlsErrorCode.unavailable,
          'x',
        );
        await rig.receiver.pullLive(c1);
        final key = ReceiveRecords.keyOf(c1);
        final older = (await rig.sealedSetting(key))!;
        rig.clock.advance(kEngineBackoff);
        await rig.receiver.pullLive(c1);
        expect(await rig.receiver.pullLive(c1), ReceiveOutcome.complete);
        final processed = rig.device.engine.processed.length;
        final dump = await rig.device.vault.messages(c1, limit: 500);

        // A replayed older record: the walk re-lists from its old cursor.
        await rig.replaySealedSetting(key, older);
        rig.server.epochRequests.clear();
        await rig.receiver.pullLive(c1);
        expect(orderedTokens(const MlsPair(1, 1)), isNotEmpty);
        // An unreadable one: it reads with no walk (and the reconcile entry
        // armed) and re-lists from the start.
        await rig.replaySealedSetting(key, Uint8List.fromList([1, 2, 3]));
        rig.server.epochRequests.clear();
        await rig.receiver.pullLive(c1);
        expect(orderedTokens(const MlsPair(1, 1)).first, '');

        // Reads only: nothing was decrypted again and every row is as it was.
        expect(rig.device.engine.processed.length, processed);
        final after = await rig.device.vault.messages(c1, limit: 500);
        expect(after, hasLength(sent.length));
        expect(
          [for (final m in after) (m.messageId, m.state)],
          [for (final m in dump) (m.messageId, m.state)],
        );
        expect(
          rig.unexpected.whereType<E2eePipelineError>().map((e) => e.step),
          ['receive.read'],
        );
        rig.unexpected.clear();
      });

      test(
        'a first sync of 3000 current-pair messages decrypts oldest first '
        'through the open walk and only then saves the since token',
        () async {
          // Scaled tenfold (M7): 300 messages in pages of 5 are the 60 pages of
          // 3000 messages in pages of 50.
          await setUpJoined(pageSize: 5);
          final sent = await sayMany(
            1,
            300,
            start: const Duration(minutes: -10),
          );
          final index = {
            for (var i = 0; i < sent.length; i++)
              String.fromCharCodes(sent[i].ciphertext): i,
          };
          var passes = 0;
          ReceiveOutcome out;
          do {
            out = await rig.receiver.pullLive(
              c1,
              priority: BudgetPriority.user,
            );
            if (out.kind != ReceiveOutcomeKind.complete) {
              expect((await sync()).sinceToken, '');
            }
            expect(++passes, lessThan(20));
          } while (out.kind != ReceiveOutcomeKind.complete);

          expect(passes, greaterThan(1));
          expect((await sync()).sinceToken, isNotEmpty);
          final order = [
            for (final w in rig.device.engine.processed)
              index[String.fromCharCodes(w)]!,
          ];
          expect(order, List.generate(300, (i) => i));
          // Only the probe's one ListMessages call per pass: no ListMessages
          // paging.
          expect(
            rig.server.calls.where((c) => c == 'listMlsMessages'),
            hasLength(passes),
          );
        },
        timeout: const Timeout(Duration(minutes: 3)),
      );

      test(
        'the open walk resumes from its settle token and lists only messages '
        'stored since',
        () async {
          await setUpJoined();
          await sayMany(1, 5, start: const Duration(minutes: -10));
          await prime();
          final s = (await receiveRecord()).open!.s;
          expect(s, isNotEmpty);
          await sayMany(6, 2);
          // A gapped probe page: the open walk lists once from s.
          rig.server.livePageSize = 1;
          final listed = <String>[];
          rig.server.rewriteEpoch = (real) {
            listed.addAll(real.messages.map((m) => m.id));
            return real;
          };
          rig.server.epochRequests.clear();

          await rig.receiver.pullLive(c1);

          expect(orderedTokens(const MlsPair(1, 1)).first, s);
          expect(listed, [mid(6), mid(7)]);
          expect((await row(mid(7)))!.state, StoredMessageState.visible);
        },
      );

      test('a message committed late inside the trail is found by the next listing', () async {
        await setUpJoined();
        await say(bobGroup(), 1);
        final token = await prime();
        // Stamped before message 1 (inside the 60 s trail), stored after the
        // listing that passed its position.
        await say(bobGroup(), 2, at: seconds(-30));
        await say(bobGroup(), 3, at: seconds(1));
        rig.server.livePageSize = 1;

        await rig.receiver.pullLive(c1);

        expect((await row(mid(2)))!.state, StoredMessageState.visible);
        expect((await row(mid(3)))!.state, StoredMessageState.visible);
        expect((await sync()).sinceToken, isNot(token));
      });

      test('the settle token stops at the first unsettled page and the next '
          'listing starts there', () async {
        await setUpJoined();
        await sayMany(1, 100, start: const Duration(minutes: -10));
        await sayMany(101, 20);
        await prime();
        final open = (await receiveRecord()).open!;
        // Pages 1 and 2 were settled (their floor is message 100); page 3
        // trails, so s is its resume token, not the end.
        expect(open.f, isNotNull);
        expect(open.f!.id, mid(100));
        // A time-only position (the trail), not the position after message
        // 120.
        expect(open.s, endsWith(':-'));
        expect(open.end, isTrue);
        // Two new messages and a page size of one: a gapped probe page.
        await sayMany(121, 2, start: seconds(1));
        rig.server.livePageSize = 1;
        final listed = <String>[];
        rig.server.rewriteEpoch = (real) {
          listed.addAll(real.messages.map((m) => m.id));
          return real;
        };
        rig.server.epochRequests.clear();

        await rig.receiver.pullLive(c1);

        expect(orderedTokens(const MlsPair(1, 1)).first, open.s);
        expect(listed, [for (var i = 101; i <= 122; i++) mid(i)]);
      });

      test(
        'the fast path runs one settle listing at most every ten minutes',
        () async {
          await setUpJoined();
          await prime();
          await say(bobGroup(), 1);
          rig.server.calls.clear();

          await rig.receiver.pullLive(c1);
          expect(epochCalls(), 0);
          expect((await row(mid(1)))!.state, StoredMessageState.visible);

          rig.clock.advance(const Duration(minutes: 10));
          await rig.receiver.pullLive(c1);
          expect(epochCalls(), 1);
          await rig.receiver.pullLive(c1);
          expect(epochCalls(), 1);
        },
      );
    });

    group('the since-token rule (§4)', () {
      test('a gapped since page is not processed and its token is saved only '
          'after the open walk reached its end', () async {
        await setUpJoined();
        final token = await prime();
        await sayMany(1, 7);
        rig.server.livePageSize = 2;
        final atListing = <String>[];
        rig.server.afterEpochAnswer = () async {
          atListing.add((await sync()).sinceToken);
          expect(await row(mid(7)), isNull);
        };
        rig.server.calls.clear();

        await rig.receiver.pullLive(c1);

        // One probe call (the gap is never followed), then the open walk.
        expect(
          rig.server.calls.where((c) => c == 'listMlsMessages'),
          hasLength(1),
        );
        expect(atListing, [token]);
        for (var i = 1; i <= 7; i++) {
          expect((await row(mid(i)))!.state, StoredMessageState.visible);
        }
        expect((await sync()).sinceToken, isNot(token));
      });

      test('the fast path reads the open walk again under the lock', () async {
        await setUpJoined();
        await prime();
        await say(bobGroup(), 1);
        // While the probe is in flight, the open walk's entry stops being at
        // its end (no serial bump: a write the serial does not see).
        rig.server.onCall = (c) async {
          if (c != 'listMlsMessages') return;
          rig.server.onCall = null;
          final r = await receiveRecord();
          await putReceiveRecord(
            r.copyWith(open: r.open!.copyWith(end: false)),
          );
        };
        final atListing = <StoredMessage?>[];
        rig.server.afterEpochAnswer = () async {
          atListing.add(await row(mid(1)));
        };

        await rig.receiver.pullLive(c1);

        // The probe page was not processed: message 1 came through the walk.
        expect(atListing, isNotEmpty);
        expect(atListing.first, isNull);
        expect((await row(mid(1)))!.state, StoredMessageState.visible);
      });

      test('the walked since token is not saved over a token that changed since '
          'the listing', () async {
        await setUpJoined();
        final token = await prime();
        await sayMany(1, 3);
        // A gapped probe page: its token waits for the open walk's end (§4
        // rule 2). While the walk's page is in flight, the stored token moves.
        rig.server.livePageSize = 1;
        // Neither the primed token nor the probe's (s:3).
        const other = 's:2';
        expect(other, isNot(token));
        rig.server.afterEpochAnswer = () async {
          rig.server.afterEpochAnswer = null;
          final s = await sync();
          await rig.device.vault.transaction(
            (tx) => tx.putConversationSync(c1, s.copyWith(sinceToken: other)),
          );
        };

        await rig.receiver.pullLive(c1);

        expect((await row(mid(3)))!.state, StoredMessageState.visible);
        expect((await sync()).sinceToken, other);
      });

      test('the since token is never saved while the open walk is for an older '
          'pair', () async {
        await setUpJoined();
        final token = await prime();
        await sayMany(1, 2);
        rig.server.livePageSize = 1;
        // While the open walk's page of (1, 1) is in flight, catch-up
        // applies bob's commit; the page is then stale.
        rig.server.afterEpochAnswer = () async {
          rig.server.afterEpochAnswer = null;
          await bobSelfUpdate();
          await say(bobGroup(), 3, at: seconds(1));
          expect(await rig.crypto.catchUp(c1), CatchUpResult.current);
          rig.device.engine.failProcessCall[rig.device.engine.processed.length +
              1] = const MlsException(
            MlsErrorCode.unavailable,
            'x',
          );
        };

        await rig.receiver.pullLive(c1);

        expect(rig.contexts.of(c1).discardedPages, greaterThanOrEqualTo(1));
        expect((await sync()).sinceToken, token);
        expect(await row(mid(3)), isNull);
        for (var i = 0; i < 3; i++) {
          rig.clock.advance(kEngineBackoff);
          await rig.receiver.pullLive(c1);
        }
        expect((await row(mid(3)))!.state, StoredMessageState.visible);
        expect((await sync()).sinceToken, isNot(token));
      });

      test('a probe page without a gap is not processed after a join until the '
          "new pair's open walk ended", () async {
        await setUpJoined();
        final token = await prime();
        await say(bobGroup(), 1);
        await bobSelfUpdate();
        expect(await rig.crypto.catchUp(c1), CatchUpResult.current);
        // The open walk of the new pair (1, 2) starts from the beginning.
        expect((await receiveRecord()).open, isNull);
        await say(bobGroup(), 2, at: seconds(1));
        rig.server.afterEpochAnswer = () async {
          // The probe page (messages 1 and 2, no gap) was not processed.
          expect(await row(mid(2)), isNull);
          expect((await sync()).sinceToken, token);
        };

        await rig.receiver.pullLive(c1);

        expect((await row(mid(2)))!.state, StoredMessageState.visible);
        expect((await sync()).sinceToken, isNot(token));
        expect((await receiveRecord()).open!.pair, const MlsPair(1, 2));
      });

      test('a probe batch whose catch-up changes the pair stops without saving the '
          'token', () async {
        await setUpJoined();
        final token = await prime();
        await say(bobGroup(), 1);
        await bobSelfUpdate();
        await say(bobGroup(), 2, at: seconds(1));

        await rig.receiver.pullLive(c1);

        expect((await rig.device.vault.group(c1, 1))!.epoch, 2);
        expect((await sync()).sinceToken, token);
        expect((await row(mid(2)))!.state, StoredMessageState.visible);
        // The next fast path saves it.
        await rig.receiver.pullLive(c1);
        expect((await sync()).sinceToken, isNot(token));
      });

      test(
        'rows written by another writer do not move the since token',
        () async {
          await setUpJoined();
          final token = await prime();
          await say(bobGroup(), 1);
          await bobSelfUpdate();

          // Catch-up's sink stores the epoch's rows; it never saves a token.
          expect(await rig.crypto.catchUp(c1), CatchUpResult.current);

          expect((await row(mid(1)))!.state, StoredMessageState.visible);
          expect((await sync()).sinceToken, token);
        },
      );

      test(
        'the probe draws on the read budget and never on the sync budget',
        () async {
          await setUpJoined();
          await prime();
          await say(bobGroup(), 1);
          rig.readBudget.pauseUntil(
            rig.clock.now().add(const Duration(hours: 1)),
          );
          rig.server.calls.clear();

          final held = await rig.receiver.pullLive(c1);

          expect(held.kind, ReceiveOutcomeKind.held);
          expect(rig.server.calls, isEmpty);

          rig.readBudget.reset();
          rig.syncBudget.pauseUntil(
            rig.clock.now().add(const Duration(hours: 1)),
          );

          await rig.receiver.pullLive(c1);

          expect(rig.server.calls, ['listMlsMessages']);
          expect((await row(mid(1)))!.state, StoredMessageState.visible);
        },
      );

      test('an own message whose digest is in the sent log is skipped before '
          'the engine', () async {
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

        expect(processedCount(m.ciphertext), 0);
        expect(await row(mid(1)), isNull);
      });

      test('a second pullLive joins the running pass', () async {
        await setUpJoined();
        final gate = Completer<void>();
        rig.server.onCall = (c) async {
          if (c == 'listMlsMessages') await gate.future;
        };
        final a = rig.receiver.pullLive(c1);
        final b = rig.receiver.pullLive(c1);
        gate.complete();

        expect(await a, same(await b));
        expect(
          rig.server.calls.where((c) => c == 'listMlsMessages'),
          hasLength(1),
        );
      });

      test(
        'no ListMessages call is made while the conversation lock is held',
        () async {
          await setUpJoined();
          final held = <bool>[];
          rig.server.onCall = (c) async {
            if (c == 'listMlsMessages') held.add(rig.locks.isHeld(c1));
          };
          await prime();
          await say(bobGroup(), 1);
          await bobSelfUpdate();
          await say(bobGroup(), 2, at: seconds(1));
          rig.server.livePageSize = 1;
          await rig.receiver.pullLive(c1);
          await rig.receiver.pullLive(c1);
          // The commit applies by catch-up (Task 13 runs it); the new pair's
          // open walk then lists message 2.
          await rig.crypto.catchUp(c1);
          await rig.receiver.pullLive(c1);

          expect(held, isNotEmpty);
          expect(held, everyElement(isFalse));
          expect((await row(mid(2)))!.state, StoredMessageState.visible);
        },
      );
    });

    group('ownership and the close walk (§5)', () {
      test("the close walk adopts the open walk's cursor for the same pair and "
          'ends after one listing from the settle token', () async {
        await setUpJoined();
        await sayMany(1, 5, start: const Duration(minutes: -10));
        await prime();
        final s = (await receiveRecord()).open!.s;
        await bobSelfUpdate();
        rig.server.epochRequests.clear();

        expect(await rig.crypto.catchUp(c1), CatchUpResult.current);

        expect(orderedTokens(const MlsPair(1, 1)), [s]);
      });

      test('a close created while the open walk is mid-backlog lists the epoch '
          'once in total', () async {
        await setUpJoined();
        await sayMany(1, 590, start: const Duration(minutes: -10));
        final out = await rig.receiver.pullLive(c1);
        expect(out.kind, ReceiveOutcomeKind.more);
        await bobSelfUpdate();

        expect(await rig.crypto.catchUp(c1), CatchUpResult.current);

        final tokens = orderedTokens(const MlsPair(1, 1));
        expect(tokens, hasLength(12));
        expect(tokens.toSet(), hasLength(12));
        for (var i = 1; i <= 590; i++) {
          expect((await row(mid(i)))!.state, StoredMessageState.visible);
        }
      });

      test('the sink lists at most 2 epoch pages per lock hold and never waits '
          'for the budget', () async {
        await setUpJoined();
        await sayMany(1, 200, start: const Duration(minutes: -10));
        await bobSelfUpdate();

        expect(await rig.crypto.catchUp(c1), CatchUpResult.interrupted);
        expect(orderedTokens(const MlsPair(1, 1)), hasLength(2));

        // No unit free: the sink makes no call and does not wait.
        rig.server.epochRequests.clear();
        rig.syncBudget.pauseUntil(
          rig.clock.now().add(const Duration(hours: 1)),
        );
        Object? error;
        await rig.locks.run(c1, () async {
          try {
            await rig.receiver.completeEpoch(
              c1,
              const MlsPair(1, 1),
              priority: BudgetPriority.user,
            );
          } on Object catch (e) {
            error = e;
          }
        });
        expect(error, isA<Exception>());
        expect(rig.server.epochRequests, isEmpty);
      });

      test("another conversation's sink hold does not reset this hold's page "
          'count', () async {
        await setUpJoined();
        await sayMany(1, 200, start: const Duration(minutes: -10));
        await bobSelfUpdate();
        const c2 = '22222222222222222222222222222222';
        // While this hold's first page is in flight, the sink runs for c2
        // under c2's own lock (one empty page).
        rig.server.afterEpochAnswer = () async {
          rig.server.afterEpochAnswer = null;
          await rig.locks.run(
            c2,
            () => rig.receiver.completeEpoch(
              c2,
              const MlsPair(1, 1),
              priority: BudgetPriority.user,
            ),
          );
        };

        expect(await rig.crypto.catchUp(c1), CatchUpResult.interrupted);

        // Two pages for c1's hold and one for c2's.
        expect(orderedTokens(const MlsPair(1, 1)), hasLength(3));
      });

      test(
        'a pending close walk is reported and the next pass completes it and '
        'the commit applies',
        () async {
          await setUpJoined();
          await sayMany(1, 200, start: const Duration(minutes: -10));
          await bobSelfUpdate();
          expect(await rig.crypto.catchUp(c1), CatchUpResult.interrupted);
          expect(rig.contexts.of(c1).catchUpDueAt, const MlsPair(1, 1));

          await rig.receiver.pullLive(c1);

          // The pass ended the close walk and applied the commit itself (I2).
          expect(rig.contexts.of(c1).catchUpDueAt, isNull);
          expect((await rig.device.vault.group(c1, 1))!.epoch, 2);
          expect(await rig.crypto.catchUp(c1), CatchUpResult.current);
          for (var i = 1; i <= 200; i++) {
            expect((await row(mid(i)))!.state, StoredMessageState.visible);
          }
        },
      );

      test(
        'a pass whose close walk has ended applies the commit itself and does '
        'not spend another probe read',
        () async {
          await setUpJoined();
          await sayMany(1, 200, start: const Duration(minutes: -10));
          await bobSelfUpdate();
          expect(await rig.crypto.catchUp(c1), CatchUpResult.interrupted);
          rig.server.calls.clear();

          final out = await rig.receiver.pullLive(c1);

          // The close walk ended in this pass, and the same pass applied the
          // commit: no further pass (and probe read) is needed for it.
          expect((await rig.device.vault.group(c1, 1))!.epoch, 2);
          expect(
            rig.server.calls.where((c) => c == 'listMlsMessages'),
            hasLength(1),
          );
          expect(
            rig.server.calls.where((c) => c == 'listConversationCommits'),
            hasLength(1),
          );
          // The new pair's open walk is left (created at the next read).
          expect(out.kind, ReceiveOutcomeKind.more);
          for (var i = 1; i <= 200; i++) {
            expect((await row(mid(i)))!.state, StoredMessageState.visible);
          }
        },
      );

      test('a pass that saw a later pair on the probe runs one catch-up and '
          'continues on the next pair', () async {
        await setUpJoined();
        final token = await prime();
        await say(bobGroup(), 1);
        await bobSelfUpdate();
        await say(bobGroup(), 2, at: seconds(1));
        // A gapped probe page: not processed; the open walk of (1, 1) ends and
        // §4 rule 2 saves the probe's token, past message 2 of (1, 2).
        rig.server.livePageSize = 1;
        rig.server.calls.clear();

        final out = await rig.receiver.pullLive(c1);

        expect((await sync()).sinceToken, isNot(token));
        expect((await row(mid(1)))!.state, StoredMessageState.visible);
        expect((await rig.device.vault.group(c1, 1))!.epoch, 2);
        expect(
          rig.server.calls.where((c) => c == 'listConversationCommits'),
          hasLength(1),
        );
        expect(out.kind, ReceiveOutcomeKind.more);
        expect(await row(mid(2)), isNull);

        rig.server.calls.clear();
        await rig.receiver.pullLive(c1);

        expect((await row(mid(2)))!.state, StoredMessageState.visible);
        expect(rig.server.calls, isNot(contains('listConversationCommits')));
      });

      test('a pass whose catch-up leaves the close walk pending asks for '
          'more', () async {
        await setUpJoined();
        final token = await prime();
        // 150 messages inside the 60 s trail: the open walk ends but its
        // settle token stays before all of them.
        await sayMany(1, 150);
        await bobSelfUpdate();
        await say(bobGroup(), 151, at: seconds(1));
        rig.server.livePageSize = 1;

        final out = await rig.receiver.pullLive(c1);

        // The catch-up's sink adopted the open walk at s and listed its 2
        // pages; the close walk is pending: work is left, not a wait.
        expect((await sync()).sinceToken, isNot(token));
        expect(out.kind, ReceiveOutcomeKind.more);
        expect((await rig.device.vault.group(c1, 1))!.epoch, 1);
        expect((await receiveRecord()).close!.end, isFalse);

        await rig.receiver.pullLive(c1);

        expect((await rig.device.vault.group(c1, 1))!.epoch, 2);
      });

      test('a later pair seen on the probe is caught up at the next pass when '
          'the catch-up failed', () async {
        await setUpJoined();
        await prime();
        await say(bobGroup(), 1);
        await bobSelfUpdate();
        await say(bobGroup(), 2, at: seconds(1));
        rig.server.livePageSize = 1;
        // The pass's one catch-up fails at its commit listing.
        var failed = false;
        rig.server.onCall = (c) async {
          if (c == 'listConversationCommits' && !failed) {
            failed = true;
            throw const NetworkException('rig');
          }
        };

        final first = await rig.receiver.pullLive(c1);

        expect(failed, isTrue);
        expect(first.kind, ReceiveOutcomeKind.stopped);
        expect((await rig.device.vault.group(c1, 1))!.epoch, 1);

        // The token was saved past message 2, so this probe sees nothing new;
        // the pass still runs the catch-up the last one could not finish.
        rig.server.calls.clear();
        await rig.receiver.pullLive(c1);

        expect(rig.server.calls, contains('listConversationCommits'));
        expect((await rig.device.vault.group(c1, 1))!.epoch, 2);
      });

      test(
        'a catch-up that applies nothing makes the pass wait, once',
        () async {
          await setUpJoined();
          await prime();
          await say(bobGroup(), 1);
          // A message of a pair the server has no commit for.
          rig.server.addMessage(
            pb.Message(
              id: mid(2),
              conversationId: c1,
              state: MessageState.MESSAGE_STATE_VISIBLE,
              createdAt: ts.Timestamp.fromDateTime(t0.add(seconds(1))),
              ciphertext: [1, 2, 3],
              reportCommitment: List.filled(32, 1),
              mlsGeneration: Int64(1),
              mlsEpoch: Int64(5),
            ),
          );
          rig.server.livePageSize = 1;
          rig.server.calls.clear();

          final out = await rig.receiver.pullLive(c1);

          expect(
            rig.server.calls.where((c) => c == 'listConversationCommits'),
            hasLength(1),
          );
          expect(out.kind, ReceiveOutcomeKind.stopped);
          expect(out.until, rig.clock.now().add(kWalkBackoff));
          expect((await row(mid(1)))!.state, StoredMessageState.visible);

          rig.server.calls.clear();
          expect(await rig.receiver.pullLive(c1), ReceiveOutcome.complete);
          expect(rig.server.calls, isNot(contains('listConversationCommits')));
        },
      );

      test(
        'two fruitless catch-ups in a row wait longer the second time',
        () async {
          await setUpJoined();
          await prime();
          await say(bobGroup(), 1);
          await bobSelfUpdate();
          await say(bobGroup(), 2, at: seconds(1));
          rig.server.livePageSize = 1;
          // Every commit listing fails.
          rig.server.onCall = (c) async {
            if (c == 'listConversationCommits') {
              throw const NetworkException('rig');
            }
          };

          final first = await rig.receiver.pullLive(c1);

          expect(first.kind, ReceiveOutcomeKind.stopped);
          expect(first.until, rig.clock.now().add(kWalkBackoff));

          rig.clock.advance(kWalkBackoff);
          rig.server.calls.clear();
          final second = await rig.receiver.pullLive(c1);

          expect(
            rig.server.calls.where((c) => c == 'listConversationCommits'),
            hasLength(1),
          );
          expect(second.kind, ReceiveOutcomeKind.stopped);
          expect(second.until, rig.clock.now().add(kWalkBackoff * 2));
          expect((await rig.device.vault.group(c1, 1))!.epoch, 1);
        },
      );

      test('after the fast path applied the waiting commit, the next pass runs '
          'no catch-up and sets no walk backoff', () async {
        await setUpJoined();
        // This device is in generation 2 (generation 1's group is gone); the
        // open walk of the current pair has ended and the token is saved.
        final offer2 = await rig.offer(c1, bob, generation: 2);
        expect(await rig.crypto.processWelcomes(), [c1]);
        await rig.device.vault.transaction((tx) => tx.deleteGroup(c1, 1));
        await prime();
        // An unfinished walk of an older pair holds the close slot: the sink
        // for the current pair is refused and the commit waits.
        await putReceiveRecord(
          (await receiveRecord()).copyWith(
            close: const WalkEntry(
              pair: MlsPair(1, 1),
              mode: WalkMode.undecryptable,
            ),
          ),
        );
        final epoch = (await rig.device.vault.group(c1, 2))!.epoch;
        final at = rig.server.current(c1);
        expect(at, MlsPair(2, epoch));
        final g2 = offer2.add.group;
        final c = await bob.engine.selfUpdate(bob.state, g2.state);
        g2.state = await bob.engine.confirmCommit(bob.state, c.groupState);
        rig.server.addCommit(c1, at, c.commit, fromUser: 'user-b');
        expect(await rig.crypto.catchUp(c1), CatchUpResult.interrupted);
        // The older walk no longer blocks (the slot is cleared by hand here; a
        // real end leaves it with `end`, which the sink also passes over); a
        // message of the next pair comes on an ungapped probe: the fast
        // path's batch applies the commit.
        await putReceiveRecord((await receiveRecord()).copyWith(close: null));
        await say(g2, 1, at: seconds(1), generation: 2);
        await rig.receiver.pullLive(c1);
        expect((await rig.device.vault.group(c1, 2))!.epoch, epoch + 1);
        expect((await row(mid(1)))!.state, StoredMessageState.visible);
        rig.server.calls.clear();

        final out = await rig.receiver.pullLive(c1);

        expect(rig.server.calls, isNot(contains('listConversationCommits')));
        expect(out.kind, isNot(ReceiveOutcomeKind.stopped));
        expect(rig.contexts.of(c1).walkBackoffUntil, isNull);
      });

      test(
        'two fruitless catch-ups at different pairs do not escalate',
        () async {
          await setUpJoined();
          await prime();
          await say(bobGroup(), 1);
          noCommitMessage(2, 5, seconds(1));
          rig.server.livePageSize = 1;
          final first = await rig.receiver.pullLive(c1);
          expect(first.until, rig.clock.now().add(kWalkBackoff));
          // Another catch-up (the scheduler's) moves the pair to (1, 2).
          await bobSelfUpdate();
          expect(await rig.crypto.catchUp(c1), CatchUpResult.current);
          expect((await rig.device.vault.group(c1, 1))!.epoch, 2);
          rig.clock.advance(kWalkBackoff);
          await say(bobGroup(), 3, at: seconds(2));
          noCommitMessage(4, 9, seconds(3));
          rig.server.calls.clear();

          final second = await rig.receiver.pullLive(c1);

          expect(
            rig.server.calls.where((c) => c == 'listConversationCommits'),
            hasLength(1),
          );
          // A first fruitless run at (1, 2): the flat wait, not the doubled.
          expect(second.kind, ReceiveOutcomeKind.stopped);
          expect(second.until, rig.clock.now().add(kWalkBackoff));
          expect(rig.contexts.of(c1).walkBackoffUntil, isNull);
          expect((await row(mid(3)))!.state, StoredMessageState.visible);
        },
      );

      test('a fruitless catch-up never delays an honest walk', () async {
        await setUpJoined();
        await prime();
        await say(bobGroup(), 1);
        noCommitMessage(2, 5, seconds(1));
        rig.server.livePageSize = 1;
        final first = await rig.receiver.pullLive(c1);
        expect(first.until, rig.clock.now().add(kWalkBackoff));
        rig.clock.advance(kWalkBackoff);
        await say(bobGroup(), 3, at: seconds(2));
        noCommitMessage(4, 6, seconds(3));
        final second = await rig.receiver.pullLive(c1);
        // The second fruitless run at the same pair waits twice as long.
        expect(second.until, rig.clock.now().add(kWalkBackoff * 2));
        rig.clock.advance(kWalkBackoff);
        // New messages of the current pair: the open walk has pages to fetch.
        final sent = await sayMany(5, 60, start: seconds(4));

        await rig.receiver.pullLive(c1);

        expect(rig.contexts.of(c1).walkBackoffUntil, isNull);
        for (final m in sent) {
          expect((await row(m.id))!.state, StoredMessageState.visible);
        }
      });

      test('a due catch-up inside its own wait is not run and the pass says '
          'when', () async {
        await setUpJoined();
        await prime();
        await say(bobGroup(), 1);
        await bobSelfUpdate();
        await say(bobGroup(), 2, at: seconds(1));
        rig.server.livePageSize = 1;
        // Every commit listing fails: the reason (the later pair) stands.
        rig.server.onCall = (c) async {
          if (c == 'listConversationCommits') {
            throw const NetworkException('rig');
          }
        };
        await rig.receiver.pullLive(c1);
        rig.clock.advance(kWalkBackoff);
        final second = await rig.receiver.pullLive(c1);
        // The second fruitless run at the pair armed the catch-up's own wait.
        final notBefore = rig.clock.now().add(kWalkBackoff * 2);
        expect(second.until, notBefore);
        final context = rig.contexts.of(c1);
        expect(context.catchUpNotBefore, notBefore);
        expect(context.laterPairSeen, const MlsPair(1, 2));
        // Inside the wait, and not at a time the flat wait would name.
        rig.clock.advance(const Duration(seconds: 45));
        rig.server.calls.clear();

        final third = await rig.receiver.pullLive(c1);

        // The pass ran (its probe), the catch-up did not, and the pass names
        // the end of that wait.
        expect(rig.server.calls, contains('listMlsMessages'));
        expect(rig.server.calls, isNot(contains('listConversationCommits')));
        expect(third.kind, ReceiveOutcomeKind.stopped);
        expect(third.until, notBefore);
        expect(context.catchUpNotBefore, notBefore);
        expect(context.walkBackoffUntil, isNull);
        expect(context.laterPairSeen, const MlsPair(1, 2));
      });

      test('a later pair seen on the probe is not caught up again once the '
          'current pair has passed it', () async {
        await setUpJoined();
        await prime();
        await say(bobGroup(), 1);
        await bobSelfUpdate();
        await say(bobGroup(), 2, at: seconds(1));
        rig.server.livePageSize = 1;
        var failed = false;
        rig.server.onCall = (c) async {
          if (c == 'listConversationCommits' && !failed) {
            failed = true;
            throw const NetworkException('rig');
          }
        };
        final first = await rig.receiver.pullLive(c1);
        expect(first.kind, ReceiveOutcomeKind.stopped);
        expect((await rig.device.vault.group(c1, 1))!.epoch, 1);

        // Another catch-up (the scheduler's) applies the commit: the pair
        // seen on the probe is the current pair now.
        expect(await rig.crypto.catchUp(c1), CatchUpResult.current);
        expect((await rig.device.vault.group(c1, 1))!.epoch, 2);
        rig.server.calls.clear();
        rig.clock.advance(kWalkBackoff);

        await rig.receiver.pullLive(c1);

        expect(rig.server.calls, isNot(contains('listConversationCommits')));
        expect((await row(mid(2)))!.state, StoredMessageState.visible);
      });

      test(
        'a provisional group at a close walk\'s generation reads as gone',
        () async {
          await setUpJoined();
          await sayMany(1, 60, start: const Duration(minutes: -10));
          // Generation 1 is being set up again: only a provisional group.
          final g1 = (await rig.device.vault.group(c1, 1))!;
          await rig.device.vault.transaction((tx) async {
            await tx.deleteGroup(c1, 1);
            await tx.putGroup(
              GroupRecord(
                conversationId: c1,
                generation: 1,
                epoch: 0,
                state: g1.state,
                provisional: true,
                provisionalCreatedAtMicros: t0.microsecondsSinceEpoch,
              ),
            );
          });
          await putReceiveRecord(
            const ReceiveRecord(
              close: WalkEntry(
                pair: MlsPair(1, 1),
                mode: WalkMode.undecryptable,
              ),
            ),
          );
          final processed = rig.device.engine.processed.length;

          await rig.receiver.pullLive(c1);

          for (var i = 1; i <= 60; i++) {
            expect(
              (await row(mid(i)))!.state,
              StoredMessageState.undecryptable,
            );
          }
          expect(rig.device.engine.processed, hasLength(processed));
          expect((await receiveRecord()).close!.end, isTrue);
          // The provisional group is kept.
          expect((await rig.device.vault.group(c1, 1))!.provisional, isTrue);
        },
      );

      test('a pass with no final group that moves no walk waits instead of '
          'asking for more', () async {
        await setUpJoined();
        await sayMany(1, 60, start: const Duration(minutes: -10));
        await rig.device.vault.transaction((tx) => tx.deleteGroup(c1, 1));
        await putReceiveRecord(
          const ReceiveRecord(
            close: WalkEntry(pair: MlsPair(1, 1), mode: WalkMode.undecryptable),
          ),
        );
        // Every page goes stale while in flight.
        rig.server.afterEpochAnswer = () async {
          rig.contexts.of(c1).serial++;
        };

        final out = await rig.receiver.pullLive(c1);

        expect(out.kind, ReceiveOutcomeKind.stopped);
        expect(out.until, rig.clock.now().add(kWalkBackoff));
        expect(rig.contexts.of(c1).discardedPages, kWalkPagesPerPass);
        expect(await row(mid(1)), isNull);
      });

      test(
        'a pass never calls catch-up while its epoch walk is unfinished',
        () async {
          // Scaled tenfold (M7): 65 messages in pages of 5 are the 13 pages of
          // 650 messages in pages of 50.
          await setUpJoined(pageSize: 5);
          await sayMany(1, 65, start: const Duration(minutes: -10));
          await bobSelfUpdate();
          // A message of the next pair on the probe page too.
          await say(bobGroup(), 66, at: seconds(1));
          expect(await rig.crypto.catchUp(c1), CatchUpResult.interrupted);
          rig.server.calls.clear();

          final out = await rig.receiver.pullLive(c1);

          // 2 sink pages and 10 pass pages: the close walk has not ended.
          expect(out.kind, ReceiveOutcomeKind.more);
          expect((await receiveRecord()).close!.end, isFalse);
          expect(rig.server.calls, isNot(contains('listConversationCommits')));
          expect((await rig.device.vault.group(c1, 1))!.epoch, 1);
        },
      );

      test('an unfinished undecryptable walk is finished before a new close walk '
          'takes its slot', () async {
        await setUpJoined();
        await sayMany(1, 120, start: const Duration(minutes: -10));
        // Generation 1's group is gone (a reset) with its close walk of (1, 1)
        // unfinished in mode u; the device is now in generation 2.
        final g1 = (await rig.device.vault.group(c1, 1))!;
        await rig.device.vault.transaction((tx) async {
          await tx.putGroup(
            GroupRecord(
              conversationId: c1,
              generation: 2,
              epoch: 1,
              state: g1.state,
            ),
          );
          await tx.deleteGroup(c1, 1);
        });
        await putReceiveRecord(
          const ReceiveRecord(
            close: WalkEntry(pair: MlsPair(1, 1), mode: WalkMode.undecryptable),
          ),
        );
        Future<Object?> sinkFor(MlsPair p) async {
          Object? error;
          await rig.locks.run(c1, () async {
            try {
              await rig.receiver.completeEpoch(
                c1,
                p,
                priority: BudgetPriority.user,
              );
            } on Object catch (e) {
              error = e;
            }
          });
          return error;
        }

        // The sink for (2, 1) does not take the slot: the walk is pending.
        expect(await sinkFor(const MlsPair(2, 1)), isA<Exception>());
        expect(rig.contexts.of(c1).catchUpDueAt, const MlsPair(2, 1));
        final kept = (await receiveRecord()).close!;
        expect(kept.pair, const MlsPair(1, 1));
        expect(kept.mode, WalkMode.undecryptable);

        // The pass finishes (1, 1): every unlisted message gets its row.
        final processed = rig.device.engine.processed.length;
        await rig.receiver.pullLive(c1);
        for (var i = 1; i <= 120; i++) {
          expect((await row(mid(i)))!.state, StoredMessageState.undecryptable);
        }
        expect(rig.device.engine.processed, hasLength(processed));

        // Now the slot is free for (2, 1).
        expect(await sinkFor(const MlsPair(2, 1)), isNull);
        expect((await receiveRecord()).close!.pair, const MlsPair(2, 1));
      });

      test('after an older undecryptable walk finishes, the next pass applies '
          'the waiting commit', () async {
        await setUpJoined();
        // This device joins generation 2 for real; generation 1's group is
        // then gone (a reset) with its close walk of (1, 1) unfinished in
        // mode u.
        final offer2 = await rig.offer(c1, bob, generation: 2);
        expect(await rig.crypto.processWelcomes(), [c1]);
        await sayMany(1, 120, start: const Duration(minutes: -10));
        await rig.device.vault.transaction((tx) => tx.deleteGroup(c1, 1));
        await putReceiveRecord(
          const ReceiveRecord(
            close: WalkEntry(pair: MlsPair(1, 1), mode: WalkMode.undecryptable),
          ),
        );
        final epoch = (await rig.device.vault.group(c1, 2))!.epoch;
        final at = rig.server.current(c1);
        expect(at, MlsPair(2, epoch));
        // Bob commits on generation 2: the sink for (2, epoch) is refused
        // while (1, 1) is unfinished, so the commit waits.
        final g2 = offer2.add.group;
        final c = await bob.engine.selfUpdate(bob.state, g2.state);
        g2.state = await bob.engine.confirmCommit(bob.state, c.groupState);
        rig.server.addCommit(c1, at, c.commit, fromUser: 'user-b');
        expect(await rig.crypto.catchUp(c1), CatchUpResult.interrupted);
        expect((await receiveRecord()).close!.pair, const MlsPair(1, 1));

        // Passes only, no catch-up from outside: the pass that finishes
        // (1, 1) applies the waiting commit and continues on the new pair.
        final out = await rig.receiver.pullLive(
          c1,
          priority: BudgetPriority.user,
        );

        for (var i = 1; i <= 120; i++) {
          expect((await row(mid(i)))!.state, StoredMessageState.undecryptable);
        }
        expect((await rig.device.vault.group(c1, 2))!.epoch, epoch + 1);
        expect(out.kind, ReceiveOutcomeKind.more);
        expect(
          await rig.receiver.pullLive(c1, priority: BudgetPriority.user),
          ReceiveOutcome.complete,
        );
      });

      test(
        "an unfinished orphan walk does not delay the current pair's commit",
        () async {
          await setUpJoined();
          final g1 = (await rig.device.vault.group(c1, 1))!;
          // This device joins generation 3 for real. Two older generations
          // are kept (stored by hand): 1 at epoch 2 and 2 at epoch 1, neither
          // walked; the orphan slot takes them one after the other.
          final offer3 = await rig.offer(c1, bob, generation: 3);
          expect(await rig.crypto.processWelcomes(), [c1]);
          await rig.device.vault.transaction((tx) async {
            for (final (g, e) in const [(1, 2), (2, 1)]) {
              await tx.putGroup(
                GroupRecord(
                  conversationId: c1,
                  generation: g,
                  epoch: e,
                  state: g1.state,
                ),
              );
            }
          });
          final epoch = (await rig.device.vault.group(c1, 3))!.epoch;
          final at = rig.server.current(c1);
          expect(at, MlsPair(3, epoch));
          // Bob commits on generation 3; the sink is held by a walk backoff,
          // so the commit waits.
          final g3 = offer3.add.group;
          final c = await bob.engine.selfUpdate(bob.state, g3.state);
          g3.state = await bob.engine.confirmCommit(bob.state, c.groupState);
          rig.server.addCommit(c1, at, c.commit, fromUser: 'user-b');
          rig.contexts.of(c1).walkBackoffUntil = rig.clock.now().add(
            const Duration(hours: 1),
          );
          expect(await rig.crypto.catchUp(c1), CatchUpResult.interrupted);
          expect((await rig.device.vault.group(c1, 3))!.epoch, epoch);
          rig.contexts.of(c1).walkBackoffUntil = null;

          // The pass ends generation 1's orphan walk (its group is deleted);
          // generation 2's orphan walk takes the slot, unfinished. The commit
          // does not wait for it.
          final out = await rig.receiver.pullLive(
            c1,
            priority: BudgetPriority.user,
          );

          expect(await rig.device.vault.group(c1, 1), isNull);
          expect((await rig.device.vault.group(c1, 3))!.epoch, epoch + 1);
          expect(out.kind, ReceiveOutcomeKind.more);
        },
      );

      test('the sink walks the close slot for a pair it holds instead of '
          'opening an orphan slot for the same pair', () async {
        await setUpJoined(pageSize: 5);
        await sayMany(1, 30, start: const Duration(minutes: -10));
        // The close walk of (1, 1) was started; then the device moved to
        // generation 2 and kept generation 1's group.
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
        await putReceiveRecord(
          const ReceiveRecord(close: WalkEntry(pair: MlsPair(1, 1))),
        );

        Object? error;
        await rig.locks.run(c1, () async {
          try {
            await rig.receiver.completeEpoch(
              c1,
              const MlsPair(1, 1),
              priority: BudgetPriority.user,
            );
          } on Object catch (e) {
            error = e;
          }
        });

        // 2 of the 6 pages in this hold: the walk is pending, in the close
        // slot; no second slot lists the same pair.
        expect(error, isA<Exception>());
        final r = await receiveRecord();
        expect(r.orphan, isNull);
        expect(r.close!.pair, const MlsPair(1, 1));
        expect(r.close!.t, isNotEmpty);
        expect(orderedTokens(const MlsPair(1, 1)), hasLength(2));
        for (var i = 1; i <= 10; i++) {
          expect((await row(mid(i)))!.state, StoredMessageState.visible);
        }
      });

      test("a close walk of an older generation's last epoch deletes its kept "
          'group when it ends', () async {
        await setUpJoined(pageSize: 5);
        // 28 messages: the last page is short, so the walk's end rides the
        // transaction of its last message.
        final sent = await sayMany(1, 28, start: const Duration(minutes: -10));
        // The close walk of (1, 1) was started; then the device moved to
        // generation 2 and kept generation 1's group.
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
        await putReceiveRecord(
          const ReceiveRecord(close: WalkEntry(pair: MlsPair(1, 1))),
        );
        rig.server.epochRequests.clear();

        await rig.receiver.pullLive(c1, priority: BudgetPriority.user);

        // Six pages, the last one short: no empty page ended the walk.
        expect(orderedTokens(const MlsPair(1, 1)), hasLength(6));

        for (final m in sent) {
          expect((await row(m.id))!.state, StoredMessageState.visible);
        }
        // The transaction that recorded the end deleted the kept group and
        // freed the close slot; no orphan slot is made for the pair.
        expect(await rig.device.vault.group(c1, 1), isNull);
        final r = await receiveRecord();
        expect(r.close, isNull);
        expect(r.orphan, isNull);
      });

      /// The sink for [pair], called as catch-up calls it (the lock held).
      Future<void> sinkComplete(MlsPair pair) => rig.locks.run(
        c1,
        () =>
            rig.receiver.completeEpoch(c1, pair, priority: BudgetPriority.user),
      );

      /// A final group of generation 2 at epoch 1 stored beside [g1] (the
      /// device moved on and kept generation 1's group).
      Future<void> keepBesideGeneration2(GroupRecord g1) =>
          rig.device.vault.transaction(
            (tx) => tx.putGroup(
              GroupRecord(
                conversationId: c1,
                generation: 2,
                epoch: 1,
                state: g1.state,
              ),
            ),
          );

      test('a close walk that ended before the generation moved still deletes '
          'its kept group', () async {
        await setUpJoined();
        final sent = await sayMany(1, 3, start: const Duration(minutes: -10));
        // The close walk of (1, 1) runs to its end while generation 1 is
        // current (a real walk, through the sink); its commit never applies.
        await sinkComplete(const MlsPair(1, 1));
        expect((await receiveRecord()).close!.end, isTrue);
        expect(await rig.device.vault.group(c1, 1), isNotNull);
        // Then the device moved to generation 2 and kept generation 1's group.
        await keepBesideGeneration2((await rig.device.vault.group(c1, 1))!);
        rig.server.epochRequests.clear();

        await rig.receiver.pullLive(c1);

        // The pass took the final step for the walk that had already ended:
        // the group is gone and the slot is free, with nothing listed again.
        expect(await rig.device.vault.group(c1, 1), isNull);
        final r = await receiveRecord();
        expect(r.close, isNull);
        expect(r.orphan, isNull);
        expect(orderedTokens(const MlsPair(1, 1)), isEmpty);
        for (final m in sent) {
          expect((await row(m.id))!.state, StoredMessageState.visible);
        }
        expect(await rig.device.vault.group(c1, 2), isNotNull);
      });

      test('a restart between a close walk\'s end and the delete of its kept '
          'group loses neither', () async {
        await setUpJoined();
        final sent = await sayMany(1, 3, start: const Duration(minutes: -10));
        await sinkComplete(const MlsPair(1, 1));
        await keepBesideGeneration2((await rig.device.vault.group(c1, 1))!);
        // The app stops with the end recorded and the group still stored.
        await rig.restart();
        expect((await receiveRecord()).close!.end, isTrue);
        expect(await rig.device.vault.group(c1, 1), isNotNull);
        rig.server.epochRequests.clear();

        await rig.receiver.pullLive(c1);

        expect(await rig.device.vault.group(c1, 1), isNull);
        expect((await receiveRecord()).close, isNull);
        expect(orderedTokens(const MlsPair(1, 1)), isEmpty);
        for (final m in sent) {
          expect((await row(m.id))!.state, StoredMessageState.visible);
        }
      });

      test('an ended close entry replaced by the current pair\'s close walk '
          'leaves its kept group to the orphan walk', () async {
        await setUpJoined();
        final sent = await sayMany(1, 3, start: const Duration(minutes: -10));
        await sinkComplete(const MlsPair(1, 1));
        await keepBesideGeneration2((await rig.device.vault.group(c1, 1))!);
        // Before any pass, the sink takes the close slot for the current pair.
        await sinkComplete(const MlsPair(2, 1));
        expect((await receiveRecord()).close!.pair, const MlsPair(2, 1));
        expect(await rig.device.vault.group(c1, 1), isNotNull);
        rig.server.epochRequests.clear();

        await rig.receiver.pullLive(c1);

        // The orphan check lists (1, 1) again from the start (stored ids are
        // skipped) and its final transaction deletes the group.
        expect(orderedTokens(const MlsPair(1, 1)), isNotEmpty);
        expect(await rig.device.vault.group(c1, 1), isNull);
        expect((await receiveRecord()).orphan, isNull);
        for (final m in sent) {
          expect((await row(m.id))!.state, StoredMessageState.visible);
        }
      });

      test('an ended close walk of the current generation keeps its '
          'group', () async {
        await setUpJoined();
        await sayMany(1, 3, start: const Duration(minutes: -10));
        await sinkComplete(const MlsPair(1, 1));
        expect((await receiveRecord()).close!.end, isTrue);

        await rig.receiver.pullLive(c1);

        expect((await rig.device.vault.group(c1, 1))!.epoch, 1);
        expect((await receiveRecord()).close!.end, isTrue);
      });

      test('an ended close walk below the current generation never deletes a '
          'provisional group', () async {
        await setUpJoined();
        final g1 = (await rig.device.vault.group(c1, 1))!;
        // Generation 1 is being set up again (a provisional group only),
        // beside a final generation 2.
        await rig.device.vault.transaction((tx) async {
          await tx.deleteGroup(c1, 1);
          await tx.putGroup(
            GroupRecord(
              conversationId: c1,
              generation: 1,
              epoch: 1,
              state: g1.state,
              provisional: true,
              provisionalCreatedAtMicros: t0.microsecondsSinceEpoch,
            ),
          );
        });
        await keepBesideGeneration2(g1);
        await putReceiveRecord(
          const ReceiveRecord(close: WalkEntry(pair: MlsPair(1, 1), end: true)),
        );

        await rig.receiver.pullLive(c1);

        expect((await rig.device.vault.group(c1, 1))!.provisional, isTrue);
        expect((await receiveRecord()).close!.pair, const MlsPair(1, 1));
      });

      test('an ended close walk for another epoch than its group never deletes '
          'the group unwalked', () async {
        await setUpJoined();
        final sent = await sayMany(1, 3, start: const Duration(minutes: -10));
        // A stale slot (a replayed record): it names (1, 3), the kept group is
        // at (1, 1), never walked.
        await keepBesideGeneration2((await rig.device.vault.group(c1, 1))!);
        await putReceiveRecord(
          const ReceiveRecord(close: WalkEntry(pair: MlsPair(1, 3), end: true)),
        );
        var keptAtListing = false;
        rig.server.afterEpochAnswer = () async {
          if (rig.server.epochRequests.last.pair == const MlsPair(1, 1)) {
            keptAtListing = await rig.device.vault.group(c1, 1) != null;
          }
        };

        await rig.receiver.pullLive(c1);

        // The slot was no reason to delete: the group went only after the
        // orphan walk of its own last epoch decrypted with it.
        expect(keptAtListing, isTrue);
        for (final m in sent) {
          expect((await row(m.id))!.state, StoredMessageState.visible);
        }
        expect(await rig.device.vault.group(c1, 1), isNull);
      });

      test('an orphan entry stored at its end still lets go of its kept '
          'group', () async {
        await setUpJoined();
        await keepBesideGeneration2((await rig.device.vault.group(c1, 1))!);
        // No writer leaves an orphan entry with `end` (its end clears the
        // slot); the decoder accepts one (an older or replayed record).
        await putReceiveRecord(
          const ReceiveRecord(
            orphan: WalkEntry(pair: MlsPair(1, 1), end: true),
          ),
        );

        await rig.receiver.pullLive(c1);

        expect(await rig.device.vault.group(c1, 1), isNull);
        expect((await receiveRecord()).orphan, isNull);
      });

      test('a generation switch whose lower generation\'s pair is in the close '
          'slot deletes that group, walks the last epoch, records both and '
          'joins', () async {
        await setUpJoined();
        final g1 = (await rig.device.vault.group(c1, 1))!;
        // This device joins generation 2 for real (that switch walks the then
        // empty (1, 1) and deletes generation 1).
        final offer2 = await rig.offer(c1, bob, generation: 2);
        expect(await rig.crypto.processWelcomes(), [c1]);
        expect(await rig.device.vault.group(c1, 1), isNull);
        // Generation 1's group is kept after all, with messages of its last
        // epoch and its close walk started before the generation moved.
        final old = await sayMany(1, 3, start: const Duration(minutes: -10));
        await rig.device.vault.transaction((tx) => tx.putGroup(g1));
        await putReceiveRecord(
          const ReceiveRecord(close: WalkEntry(pair: MlsPair(1, 1))),
        );
        final m2 = await say(
          offer2.add.group,
          10,
          at: seconds(-1),
          generation: 2,
        );
        final epoch2 = (await rig.device.vault.group(c1, 2))!.epoch;
        // Bob starts generation 3: Task 5's switch. What is stored when the
        // switch reaches its welcome poll (before the join):
        await rig.offer(c1, bob, generation: 3);
        GroupRecord? lowerAtPoll;
        WalkEntry? closeAtPoll;
        List<MlsPair>? doneAtPoll;
        var polls = 0;
        rig.server.onCall = (c) async {
          if (c != 'listWelcomes' || polls++ > 0) return;
          lowerAtPoll = await rig.device.vault.group(c1, 1);
          closeAtPoll = (await receiveRecord()).close;
          doneAtPoll = (await sync()).completedEpochs;
        };

        expect(await rig.crypto.catchUp(c1), CatchUpResult.current);

        // The sink ended (1, 1) in the close slot and deleted its group in
        // that transaction; then it walked (2, epoch2) in the freed slot.
        expect(polls, greaterThanOrEqualTo(1));
        expect(lowerAtPoll, isNull);
        expect(closeAtPoll!.pair, MlsPair(2, epoch2));
        expect(closeAtPoll!.end, isTrue);
        expect(
          doneAtPoll,
          containsAll([const MlsPair(1, 1), MlsPair(2, epoch2)]),
        );
        for (final m in old) {
          expect((await row(m.id))!.state, StoredMessageState.visible);
        }
        expect((await row(m2.id))!.state, StoredMessageState.visible);
        // The join happened and took generation 2's group.
        expect(await rig.device.vault.group(c1, 3), isNotNull);
        expect(await rig.device.vault.group(c1, 2), isNull);
        expect(await rig.device.vault.group(c1, 1), isNull);
        expect(
          (await rig.device.vault.conversation(c1))!.joinHighWater!.generation,
          3,
        );
      });

      test('a generation switch that meets an ended close walk of a lower '
          'generation deletes its group before the pair is recorded', () async {
        await setUpJoined();
        final old = await sayMany(1, 3, start: const Duration(minutes: -10));
        // The close walk of (1, 1) ends while generation 1 is current.
        await sinkComplete(const MlsPair(1, 1));
        final ended = (await receiveRecord()).close!;
        expect(ended.end, isTrue);
        final g1 = (await rig.device.vault.group(c1, 1))!;
        // This device joins generation 2 for real; generation 1's group is
        // kept after all, its ended close entry still stored.
        await rig.offer(c1, bob, generation: 2);
        expect(await rig.crypto.processWelcomes(), [c1]);
        await rig.device.vault.transaction((tx) => tx.putGroup(g1));
        await putReceiveRecord(ReceiveRecord(close: ended));
        await rig.offer(c1, bob, generation: 3);
        GroupRecord? lowerAtPoll;
        var polls = 0;
        rig.server.onCall = (c) async {
          if (c != 'listWelcomes' || polls++ > 0) return;
          lowerAtPoll = await rig.device.vault.group(c1, 1);
        };
        rig.server.epochRequests.clear();

        expect(await rig.crypto.catchUp(c1), CatchUpResult.current);

        expect(polls, greaterThanOrEqualTo(1));
        expect(lowerAtPoll, isNull);
        expect(orderedTokens(const MlsPair(1, 1)), isEmpty);
        for (final m in old) {
          expect((await row(m.id))!.state, StoredMessageState.visible);
        }
        expect(await rig.device.vault.group(c1, 3), isNotNull);
        expect(await rig.device.vault.group(c1, 2), isNull);
        expect(await rig.device.vault.group(c1, 1), isNull);
      });

      test('a pass with no final group probes as a detector and processes no '
          'message', () async {
        await setUpJoined();
        final token = await prime();
        await sayMany(1, 120, start: const Duration(minutes: -10));
        await rig.device.vault.transaction((tx) => tx.deleteGroup(c1, 1));
        rig.server.calls.clear();
        rig.changed.clear();
        final processed = rig.device.engine.processed.length;
        final engineCalls = [...rig.device.engine.calls];

        // No walk is left: the pass is its probe alone, and the probe's page
        // (the newest of the 120 messages) is not processed.
        final probed = await rig.receiver.pullLive(c1);

        expect(rig.server.calls, ['listMlsMessages']);
        expect(probed.kind, ReceiveOutcomeKind.complete);
        for (var i = 1; i <= 120; i++) {
          expect(await row(mid(i)), isNull);
        }
        expect(rig.device.engine.processed, hasLength(processed));
        expect(rig.device.engine.calls, engineCalls);
        expect(rig.changed, isEmpty);
        // The stored since token stays, and nothing is kept for §4 rule 2.
        expect((await sync()).sinceToken, token);
        expect(rig.contexts.of(c1).endToken, isNull);
        expect((await receiveRecord()).rec, isNull);

        // An undecryptable walk left over from the group that is gone is
        // still finished, after the probe.
        await putReceiveRecord(
          const ReceiveRecord(
            close: WalkEntry(pair: MlsPair(1, 1), mode: WalkMode.undecryptable),
          ),
        );
        rig.server.calls.clear();

        final out = await rig.receiver.pullLive(c1);

        expect(rig.server.calls.first, 'listMlsMessages');
        expect(rig.server.calls.where((c) => c == 'listMlsMessages'), [
          'listMlsMessages',
        ]);
        for (var i = 1; i <= 120; i++) {
          expect((await row(mid(i)))!.state, StoredMessageState.undecryptable);
        }
        expect(rig.device.engine.processed, hasLength(processed));
        expect((await receiveRecord()).close!.end, isTrue);
        expect(out.kind, ReceiveOutcomeKind.complete);
        expect((await sync()).sinceToken, token);
        // Done once ended: a later pass is one probe.
        rig.server.calls.clear();
        expect(await rig.receiver.pullLive(c1), ReceiveOutcome.complete);
        expect(rig.server.calls, ['listMlsMessages']);
      });

      test(
        'a takedown after the group is gone removes the stored row',
        () async {
          await setUpJoined();
          // An older since token stays valid after the takedown (Task 13).
          rig.server.takedownRetiresSince = false;
          await say(bobGroup(), 1);
          await say(bobGroup(), 2, at: seconds(1));
          await rig.receiver.pullLive(c1);
          expect((await row(mid(1)))!.state, StoredMessageState.visible);
          await reconciled();
          // No final group is left (a reset, or this device was removed).
          await rig.device.vault.transaction((tx) => tx.deleteGroup(c1, 1));
          rig.server.tombstone(c1, mid(1), MessageState.MESSAGE_STATE_REMOVED);
          final engineCalls = [...rig.device.engine.calls];
          rig.changed.clear();

          await rig.receiver.pullLive(c1);

          final r = (await row(mid(1)))!;
          expect((r.state, r.content), (StoredMessageState.removed, null));
          expect((await row(mid(2)))!.state, StoredMessageState.visible);
          expect(rig.changed, contains(c1));
          expect(rig.device.engine.calls, engineCalls);
        },
      );

      test(
        'a page listed by a pass is discarded when the sink advanced the same '
        'walk meanwhile',
        () async {
          await setUpJoined();
          final sent = await sayMany(
            1,
            250,
            start: const Duration(minutes: -10),
          );
          await bobSelfUpdate();
          expect(await rig.crypto.catchUp(c1), CatchUpResult.interrupted);
          rig.server.afterEpochAnswer = () async {
            rig.server.afterEpochAnswer = null;
            expect(await rig.crypto.catchUp(c1), CatchUpResult.interrupted);
          };

          await rig.receiver.pullLive(c1);

          expect(rig.contexts.of(c1).discardedPages, 1);
          expect(await rig.crypto.catchUp(c1), CatchUpResult.current);
          for (final m in sent) {
            expect(processedCount(m.ciphertext), 1);
            expect((await row(m.id))!.state, StoredMessageState.visible);
          }
        },
      );

      test('a walk whose group was deleted while listing switches to undecryptable '
          'rows', () async {
        await setUpJoined();
        await sayMany(1, 120, start: const Duration(minutes: -10));
        await bobSelfUpdate();
        expect(await rig.crypto.catchUp(c1), CatchUpResult.interrupted);
        final processed = rig.device.engine.processed.length;
        rig.server.afterEpochAnswer = () async {
          rig.server.afterEpochAnswer = null;
          await rig.device.vault.transaction((tx) => tx.deleteGroup(c1, 1));
        };

        await rig.receiver.pullLive(c1);

        expect((await row(mid(100)))!.state, StoredMessageState.visible);
        for (var i = 101; i <= 120; i++) {
          final m = (await row(mid(i)))!;
          expect(m.state, StoredMessageState.undecryptable);
          expect(m.mine, isFalse);
        }
        expect(rig.device.engine.processed.length, processed);
        final close = (await receiveRecord()).close!;
        expect(close.mode, WalkMode.undecryptable);
        expect(close.end, isTrue);
      });

      test(
        'a commit is never applied while its close walk has not ended',
        () async {
          await setUpJoined();
          await sayMany(1, 3);
          await bobSelfUpdate();
          // A sink that returns without walking.
          rig.crypto.sink = _NoWalkSink(rig.receiver);

          expect(await rig.crypto.catchUp(c1), CatchUpResult.interrupted);
          expect((await rig.device.vault.group(c1, 1))!.epoch, 1);

          rig.crypto.sink = rig.receiver;
          expect(await rig.crypto.catchUp(c1), CatchUpResult.current);
          expect((await rig.device.vault.group(c1, 1))!.epoch, 2);
        },
      );

      test('a close entry for a completed epoch reads as ended and writes no '
          'row', () async {
        await setUpJoined();
        await prime();
        await bobSelfUpdate();
        expect(await rig.crypto.catchUp(c1), CatchUpResult.current);
        // A late message of (1, 1) and a stale close entry for it in mode u.
        rig.server.addMessage(
          pb.Message(
            id: mid(10),
            conversationId: c1,
            state: MessageState.MESSAGE_STATE_VISIBLE,
            createdAt: ts.Timestamp.fromDateTime(t0),
            ciphertext: [1, 2, 3, 4],
            reportCommitment: List.filled(32, 1),
            mlsGeneration: Int64(1),
            mlsEpoch: Int64(1),
          ),
        );
        final s = await sync();
        await rig.device.vault.transaction(
          (tx) => tx.putConversationSync(
            c1,
            s.copyWith(completedEpochs: [const MlsPair(1, 1)]),
          ),
        );
        final r = await receiveRecord();
        await putReceiveRecord(
          r.copyWith(
            close: const WalkEntry(
              pair: MlsPair(1, 1),
              mode: WalkMode.undecryptable,
            ),
          ),
        );
        rig.server.epochRequests.clear();

        await rig.receiver.pullLive(c1);

        expect(orderedTokens(const MlsPair(1, 1)), isEmpty);
        expect(await row(mid(10)), isNull);
        expect((await receiveRecord()).close, isNull);
      });
    });

    group('the record and the orphan generation (§3.4, §6)', () {
      test(
        'an empty since token with no reconcile entry creates an armed entry '
        'at read',
        () {
          final group = GroupRecord(
            conversationId: c1,
            generation: 1,
            epoch: 1,
            state: Uint8List(1),
          );
          final r = ReceiveRecord.empty.normalized(
            sync: const ConversationSync(),
            groups: [group],
          );
          expect(r.rec, isNotNull);
          expect(r.rec!.armed, isTrue);
          expect(r.open!.pair, const MlsPair(1, 1));
          // A stored token: none is created.
          final kept = ReceiveRecord.empty.normalized(
            sync: const ConversationSync(sinceToken: 's:1'),
            groups: [group],
          );
          expect(kept.rec, isNull);
        },
      );

      test('a retired since token clears the token and creates the reconcile '
          'entry in one transaction', () async {
        await setUpJoined();
        final token = await prime();
        // Step 2b: the first pass listed the tombstones and disarmed the
        // entry (until then this line expected it armed).
        expect((await receiveRecord()).rec, isNull);
        rig.server.retiredSince.add(token);
        // The record's seal fails: the token is not cleared either.
        rig.device.cipher.failSeal = (label) =>
            label.startsWith('vault_settings');
        await rig.receiver.pullLive(c1);
        expect((await sync()).sinceToken, token);
        rig.device.cipher.failSeal = null;

        await rig.receiver.pullLive(c1);

        expect((await sync()).sinceToken, '');
        final rec = (await receiveRecord()).rec!;
        expect(rec.armed, isFalse);
        expect(rec.t, '');
        expect(rec.n, 0);
      });

      test('the reconcile entry is armed after one probe from the anchor even '
          'while the open walk is stalled', () async {
        await setUpJoined();
        await prime();
        final anchor = (await receiveRecord()).anchor;
        expect(anchor, isNotEmpty);
        // The since token moves on past the anchor; then it is retired.
        await say(bobGroup(), 1);
        await rig.receiver.pullLive(c1);
        final token = (await sync()).sinceToken;
        expect(token, isNot(anchor));
        rig.server.retiredSince.add(token);
        await rig.receiver.pullLive(c1);
        expect((await receiveRecord()).rec!.armed, isFalse);
        await say(bobGroup(), 2, at: seconds(1));
        rig.server.epochOrderFallback = true;

        final out = await rig.receiver.pullLive(c1);

        expect(out.kind, ReceiveOutcomeKind.stopped);
        expect(rig.contexts.of(c1).orderMissing, 1);
        final record = await receiveRecord();
        expect(record.rec!.armed, isTrue);
        expect(record.anchor, isNot(anchor));
        expect(await row(mid(2)), isNull);
      });

      test(
        'a since token outside the token shape is refused as an anchor',
        () async {
          await setUpJoined();
          // The first probe (no since token) answers a token with a control
          // character.
          var n = 0;
          rig.server.rewriteLive = (real) =>
              ++n == 1 ? (real.deepCopy()..sinceToken = 's:0\u0001') : real;

          await rig.receiver.pullLive(c1);

          expect(n, greaterThanOrEqualTo(1));
          final bytes = await rig.device.vault.setting(
            ReceiveRecords.keyOf(c1),
          );
          final stored = ReceiveRecord.decode(bytes!);
          expect(stored.anchor, '');
          expect(stored.rec!.armed, isTrue);
        },
      );

      test('a since token outside the token shape is never saved', () async {
        await setUpJoined();
        const bad = 's:9\u0001';
        var forge = true;
        rig.server.rewriteLive = (real) =>
            forge ? (real.deepCopy()..sinceToken = bad) : real;

        // 1. The first probe (no since token): not the anchor, and not the
        // token §4 rule 2 saves when the open walk ends.
        await rig.receiver.pullLive(c1);
        expect((await sync()).sinceToken, '');
        expect((await receiveRecord()).anchor, '');
        expect(rig.contexts.of(c1).endToken, isNull);

        forge = false;
        final token = await prime();

        // 2. The fast path: the batch is processed, the stored token is kept.
        await say(bobGroup(), 1);
        forge = true;
        await rig.receiver.pullLive(c1);
        expect((await row(mid(1)))!.state, StoredMessageState.visible);
        expect((await sync()).sinceToken, token);

        // 3. A gapped page (rule 2): its messages come through the open walk
        // and its token is not kept for the walk's end.
        await sayMany(2, 3, start: seconds(1));
        rig.server.livePageSize = 1;
        await rig.receiver.pullLive(c1);
        for (var i = 2; i <= 4; i++) {
          expect((await row(mid(i)))!.state, StoredMessageState.visible);
        }
        expect((await sync()).sinceToken, token);
        expect(rig.contexts.of(c1).endToken, isNull);
      });

      test('an orphan entry below its group\'s epoch reads as ended', () async {
        await setUpJoined();
        await bobSelfUpdate();
        expect(await rig.crypto.catchUp(c1), CatchUpResult.current);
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
        await putReceiveRecord(
          const ReceiveRecord(orphan: WalkEntry(pair: MlsPair(1, 1))),
        );
        rig.server.epochRequests.clear();

        await rig.receiver.pullLive(c1);

        expect(orderedTokens(const MlsPair(1, 1)), isEmpty);
        // The orphan check found (1, 2), the kept group's last epoch.
        expect(orderedTokens(const MlsPair(1, 2)), isNotEmpty);
      });

      test('the last epoch of an orphan generation is decrypted with its kept '
          'group after a later join, then the group is deleted', () async {
        await setUpJoined();
        final m1 = await say(bobGroup(), 1, at: seconds(-1));
        // Bob starts generation 2; this device joins it and keeps generation
        // 1 (its last epoch was never walked).
        await rig.offer(c1, bob, generation: 2);
        expect(await rig.crypto.processWelcomes(), [c1]);
        expect(await rig.device.vault.group(c1, 2), isNotNull);

        for (var i = 0; i < 3; i++) {
          await rig.receiver.pullLive(c1);
        }

        expect((await row(mid(1)))!.state, StoredMessageState.visible);
        expect(processedCount(m1.ciphertext), 1);
        expect(await rig.device.vault.group(c1, 1), isNull);
      });

      test(
        'an orphan walk runs from the pass with no commit arriving',
        () async {
          await setUpJoined();
          await say(bobGroup(), 1, at: seconds(-1));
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
          rig.server.calls.clear();

          await rig.receiver.pullLive(c1);

          expect(rig.server.calls, isNot(contains('listConversationCommits')));
          expect((await row(mid(1)))!.state, StoredMessageState.visible);
          expect(await rig.device.vault.group(c1, 1), isNull);
          expect((await receiveRecord()).orphan, isNull);
        },
      );
    });

    group('the order check (§3.3)', () {
      test('a page without the order echo is not processed and the walk '
          'stops', () async {
        await setUpJoined();
        await say(bobGroup(), 1);
        rig.server.epochOrderFallback = true;

        final out = await rig.receiver.pullLive(c1);

        expect(out.kind, ReceiveOutcomeKind.stopped);
        expect(rig.contexts.of(c1).orderMissing, 1);
        expect(await row(mid(1)), isNull);
        expect((await receiveRecord()).open!.end, isFalse);
        expect((await sync()).sinceToken, '');
        // The fallback page looks like an end; the commit still waits.
        await bobSelfUpdate();
        rig.contexts.of(c1).walkBackoffUntil = null;
        expect(await rig.crypto.catchUp(c1), CatchUpResult.interrupted);
        expect((await rig.device.vault.group(c1, 1))!.epoch, 1);
        expect(
          await rig.receiver.epochWalkDone(c1, const MlsPair(1, 1)),
          false,
        );
      });

      test('a page that is not strictly ascending is discarded, backs off and '
          'counts an order violation', () async {
        await setUpJoined();
        await sayMany(1, 3);
        rig.server.rewriteEpoch = (real) =>
            real.deepCopy()..messages.sort((x, y) => y.id.compareTo(x.id));

        final out = await rig.receiver.pullLive(c1);

        expect(out.kind, ReceiveOutcomeKind.stopped);
        expect(out.until, rig.clock.now().add(kWalkBackoff));
        expect(rig.contexts.of(c1).orderViolation, 1);
        expect(await row(mid(1)), isNull);
        // Backing off: no listing before the time.
        rig.server.calls.clear();
        expect(
          (await rig.receiver.pullLive(c1)).kind,
          ReceiveOutcomeKind.stopped,
        );
        expect(epochCalls(), 0);
        rig.server.rewriteEpoch = null;
        rig.clock.advance(kWalkBackoff);
        await rig.receiver.pullLive(c1);
        for (var i = 1; i <= 3; i++) {
          expect((await row(mid(i)))!.state, StoredMessageState.visible);
        }
      });

      test('a continuation page that starts at or before the last processed '
          'message is discarded', () async {
        await setUpJoined();
        final sent = await sayMany(1, 60, start: const Duration(minutes: -10));
        rig.server.rewriteEpoch = (real) {
          if (rig.server.epochRequests.last.token.isEmpty) return real;
          return real.deepCopy()..messages.insert(0, sent[49].deepCopy());
        };

        final out = await rig.receiver.pullLive(c1);

        expect(out.kind, ReceiveOutcomeKind.stopped);
        expect(rig.contexts.of(c1).orderViolation, 1);
        expect((await row(mid(50)))!.state, StoredMessageState.visible);
        expect(await row(mid(51)), isNull);
      });

      test('a listing-start page that starts at or before the settle floor is '
          'discarded', () async {
        await setUpJoined();
        final sent = await sayMany(1, 5, start: const Duration(minutes: -10));
        await prime();
        expect((await receiveRecord()).open!.f!.id, mid(5));
        await sayMany(6, 2);
        rig.server.livePageSize = 1;
        rig.server.rewriteEpoch = (real) =>
            real.deepCopy()..messages.insert(0, sent[4].deepCopy());

        final out = await rig.receiver.pullLive(c1);

        expect(out.kind, ReceiveOutcomeKind.stopped);
        expect(rig.contexts.of(c1).orderViolation, 1);
        expect(await row(mid(6)), isNull);
      });

      test(
        'a page with a malformed message id is refused as an order violation '
        'and never reaches the record',
        () async {
          await setUpJoined();
          final sent = await sayMany(
            1,
            60,
            start: const Duration(minutes: -10),
          );
          // Page 2 ends with an entry whose id is not 32 lower-case hex, after
          // every honest message (the order of the page is otherwise right).
          rig.server.rewriteEpoch = (real) {
            if (rig.server.epochRequests.last.token.isEmpty) return real;
            return real.deepCopy()
              ..messages.add(
                sent.last.deepCopy()
                  ..id = 'A' * 32
                  ..createdAt = ts.Timestamp.fromDateTime(t0),
              );
          };

          final out = await rig.receiver.pullLive(c1);

          expect(out.kind, ReceiveOutcomeKind.stopped);
          expect(rig.contexts.of(c1).orderViolation, 1);
          // Nothing of page 2 was processed or recorded.
          expect((await row(mid(50)))!.state, StoredMessageState.visible);
          expect(await row(mid(51)), isNull);
          final page2 = orderedTokens(const MlsPair(1, 1)).last;
          expect(page2, isNotEmpty);
          final bytes = await rig.device.vault.setting(
            ReceiveRecords.keyOf(c1),
          );
          final stored = ReceiveRecord.decode(bytes!);
          expect(stored.open!.t, page2);
          expect(stored.open!.l!.id, mid(50));

          // The next pass resumes from the old position.
          rig.server.rewriteEpoch = null;
          rig.server.epochRequests.clear();
          rig.clock.advance(kWalkBackoff);
          await rig.receiver.pullLive(c1);
          expect(orderedTokens(const MlsPair(1, 1)).first, page2);
          for (var i = 51; i <= 60; i++) {
            expect((await row(mid(i)))!.state, StoredMessageState.visible);
          }
        },
      );

      test("a page whose last message has a time past the record's range is "
          'refused and the stored record still decodes', () async {
        await setUpJoined();
        await sayMany(1, 60, start: const Duration(minutes: -10));
        // Page 2's last message has the largest time a timestamp can carry
        // within _micros' seconds bound: 9,007,199,254,999,999 µs, above 2^53.
        rig.server.rewriteEpoch = (real) {
          if (rig.server.epochRequests.last.token.isEmpty) return real;
          final out = real.deepCopy();
          out.messages.last.createdAt = ts.Timestamp()
            ..seconds = Int64(9007199254)
            ..nanos = 999999999;
          return out;
        };

        final out = await rig.receiver.pullLive(c1);

        expect(out.kind, ReceiveOutcomeKind.stopped);
        expect(rig.contexts.of(c1).orderViolation, 1);
        // Nothing of page 2 was processed or recorded.
        expect((await row(mid(50)))!.state, StoredMessageState.visible);
        expect(await row(mid(51)), isNull);
        final bytes = await rig.device.vault.setting(ReceiveRecords.keyOf(c1));
        final stored = ReceiveRecord.decode(bytes!);
        expect(stored.open!.l!.id, mid(50));
      });

      test('an empty page that carries a next token is refused', () async {
        await setUpJoined();
        await sayMany(1, 3);
        // Endless empty pages: each one names a next page.
        var n = 0;
        rig.server.rewriteEpoch = (real) => real.deepCopy()
          ..messages.clear()
          ..nextPageToken = 't:$c1:1:1:${++n}:${mid(n)}';

        final out = await rig.receiver.pullLive(c1);

        expect(out.kind, ReceiveOutcomeKind.stopped);
        expect(rig.contexts.of(c1).orderViolation, 1);
        expect(orderedTokens(const MlsPair(1, 1)), hasLength(1));
        expect((await receiveRecord()).open!.t, '');

        // A short page with a next token is refused the same way.
        rig.server.rewriteEpoch = (real) =>
            real.deepCopy()..nextPageToken = 't:$c1:1:1:1:${mid(1)}';
        rig.clock.advance(const Duration(hours: 1));
        expect(
          (await rig.receiver.pullLive(c1)).kind,
          ReceiveOutcomeKind.stopped,
        );
        expect(rig.contexts.of(c1).orderViolation, 2);
        expect(await row(mid(1)), isNull);
      });

      test('a page with more than 50 messages is refused', () async {
        await setUpJoined();
        final m = await say(bobGroup(), 1);
        rig.server.rewriteEpoch = (real) => real.deepCopy()
          ..messages.addAll([
            for (var i = 0; i < 50; i++)
              m.deepCopy()
                ..id = mid(100 + i)
                ..createdAt = ts.Timestamp.fromDateTime(t0.add(seconds(i + 1))),
          ]);

        final out = await rig.receiver.pullLive(c1);

        expect(out.kind, ReceiveOutcomeKind.stopped);
        expect(rig.contexts.of(c1).orderViolation, 1);
        expect(await row(mid(1)), isNull);
        expect(rig.device.engine.processed, isEmpty);
      });

      test('a ciphertext over 8192 bytes is not held and is an undecryptable '
          'row without an engine call', () async {
        await setUpJoined();
        rig.server.addMessage(
          pb.Message(
            id: mid(1),
            conversationId: c1,
            state: MessageState.MESSAGE_STATE_VISIBLE,
            createdAt: ts.Timestamp.fromDateTime(t0),
            ciphertext: List.filled(kMaxCiphertextBytes + 1, 1),
            reportCommitment: List.filled(32, 1),
            mlsGeneration: Int64(1),
            mlsEpoch: Int64(1),
          ),
        );
        await say(bobGroup(), 2, at: seconds(1));

        await rig.receiver.pullLive(c1);

        final m = (await row(mid(1)))!;
        expect(m.state, StoredMessageState.undecryptable);
        expect(m.mine, isFalse);
        expect(rig.device.engine.processed, hasLength(1));
        expect((await row(mid(2)))!.state, StoredMessageState.visible);
      });

      test('junk 8 KiB entries under fake ids in an epoch leave every honest '
          'message decryptable', () async {
        await setUpJoined();
        final honest = <pb.Message>[];
        for (var i = 0; i < 20; i++) {
          honest.add(await say(bobGroup(), 2 * i + 1, at: seconds(2 * i)));
          rig.server.addMessage(
            pb.Message(
              id: mid(2 * i + 2),
              conversationId: c1,
              state: MessageState.MESSAGE_STATE_VISIBLE,
              createdAt: ts.Timestamp.fromDateTime(t0.add(seconds(2 * i + 1))),
              ciphertext: List.filled(kMaxCiphertextBytes, i),
              reportCommitment: List.filled(32, 1),
              mlsGeneration: Int64(1),
              mlsEpoch: Int64(1),
            ),
          );
        }

        await rig.receiver.pullLive(c1);

        for (final m in honest) {
          expect((await row(m.id))!.state, StoredMessageState.visible);
        }
        for (var i = 0; i < 20; i++) {
          expect(
            (await row(mid(2 * i + 2)))!.state,
            StoredMessageState.undecryptable,
          );
        }
      });
    });

    group('walks that could never finish (step 2 carry-overs 3 to 5)', () {
      /// Out of range, not a date: 2^53 microseconds is about 9.0e9 s.
      final far = ts.Timestamp()..seconds = Int64(10) * Int64(1000000000000);

      /// Passes, each after the walk backoff of the one before, until [done]
      /// or [most] passes.
      Future<int> passUntil(
        Future<bool> Function() done, {
        int most = 20,
      }) async {
        for (var n = 1; n <= most; n++) {
          await rig.receiver.pullLive(c1);
          if (await done()) return n;
          final until = rig.contexts.of(c1).walkBackoffUntil;
          if (until != null && rig.clock.now().isBefore(until)) {
            rig.clock.value = until;
          }
        }
        return -1;
      }

      test('a message the live path stored at time 0 is skipped by id in its '
          'epoch walk, which ends, and the commit applies', () async {
        await setUpJoined();
        await prime();
        await say(bobGroup(), 1, at: seconds(1));
        final m2 = await say(bobGroup(), 2, at: seconds(2));
        // The server gives message 2 a time this client cannot hold, on every
        // listing.
        pb.ListMessagesResponse live(pb.ListMessagesResponse real) {
          final out = real.deepCopy();
          for (final m in out.messages) {
            if (m.id == mid(2) || m.id == mid(4)) m.createdAt = far;
          }
          return out;
        }

        pb.ListEpochMessagesResponse epoch(pb.ListEpochMessagesResponse real) {
          final out = real.deepCopy();
          for (final m in out.messages) {
            if (m.id == mid(2) || m.id == mid(4)) m.createdAt = far;
          }
          return out;
        }

        rig.server.rewriteLive = live;
        rig.server.rewriteEpoch = epoch;
        await rig.receiver.pullLive(c1);
        expect((await row(mid(2)))!.createdAtMicros, 0);
        expect((await row(mid(2)))!.state, StoredMessageState.visible);

        await bobSelfUpdate();
        expect(await rig.crypto.catchUp(c1), CatchUpResult.current);

        expect(rig.contexts.of(c1).orderViolation, 0);
        expect((await rig.device.vault.group(c1, 1))!.epoch, 2);
        expect(processedCount(m2.ciphertext), 1);
        // The walk's recorded position is one the record's decoder accepts.
        expect(rig.unexpected, isEmpty);

        // A message with such a time that has NO row is still refused (its
        // position could not be recorded): nothing of the page is processed.
        await say(bobGroup(), 3, at: seconds(3));
        await say(bobGroup(), 4, at: seconds(4));
        rig.server.rewriteLive = (r) => live(r)..gapPageToken = 'gap';
        await rig.receiver.pullLive(c1);
        expect(rig.contexts.of(c1).orderViolation, 1);
        expect(await row(mid(3)), isNull);
      });

      test('an undecryptable walk refused for hours in one run is abandoned: '
          'counted, reported once, no row invented, and the waiting commit '
          'applies', () async {
        await setUpJoined();
        // This device joins generation 2; generation 1's group is then gone
        // with its close walk of (1, 1) unfinished in mode u.
        final offer2 = await rig.offer(c1, bob, generation: 2);
        expect(await rig.crypto.processWelcomes(), [c1]);
        await sayMany(1, 5, start: const Duration(minutes: -10));
        await rig.device.vault.transaction((tx) => tx.deleteGroup(c1, 1));
        await putReceiveRecord(
          const ReceiveRecord(
            close: WalkEntry(pair: MlsPair(1, 1), mode: WalkMode.undecryptable),
          ),
        );
        // The server never serves (1, 1) in order.
        rig.server.rewriteEpoch = (real) =>
            rig.server.epochRequests.last.pair == const MlsPair(1, 1)
            ? (real.deepCopy()..clearOrder())
            : real;
        // Bob commits on generation 2: the commit waits behind (1, 1).
        final epoch = (await rig.device.vault.group(c1, 2))!.epoch;
        final at = rig.server.current(c1);
        final g2 = offer2.add.group;
        final c = await bob.engine.selfUpdate(bob.state, g2.state);
        g2.state = await bob.engine.confirmCommit(bob.state, c.groupState);
        rig.server.addCommit(c1, at, c.commit, fromUser: 'user-b');
        expect(await rig.crypto.catchUp(c1), CatchUpResult.interrupted);
        expect(await rig.receiver.abandonedWalks(c1), 0);

        final passes = await passUntil(
          () async => await rig.receiver.abandonedWalks(c1) > 0,
        );

        // In one run the refused pages come 1, 2, 4, 8, 16, 32 minutes and
        // then an hour apart. The first pass waits out the sink's backoff; the
        // refusal of the second is counted at once, the next five fall inside
        // its hour, and the four after them (each more than an hour after the
        // last counted one) make five: the tenth pass gives the walk up.
        expect(passes, 10);
        expect(await rig.receiver.abandonedWalks(c1), 1);
        expect(rig.unexpected, hasLength(1));
        final e = rig.unexpected.single as E2eePipelineError;
        expect(e.step, 'receive.walk.abandoned');
        rig.unexpected.clear();
        // No row for messages that were never listed.
        for (var i = 1; i <= 5; i++) {
          expect(await row(mid(i)), isNull);
        }
        // The commit that waited behind it applies, by passes alone (the slot
        // is free for its close walk).
        final n = await passUntil(
          () async => (await rig.device.vault.group(c1, 2))!.epoch == epoch + 1,
          most: 3,
        );
        expect(n, isNot(-1));
        // Neither the record's normalization nor the sink brings it back.
        expect((await receiveRecord()).close?.pair, isNot(const MlsPair(1, 1)));
        expect(await rig.receiver.abandonedWalks(c1), 1);
        expect(rig.unexpected, isEmpty);
      });

      test('an abandoned undecryptable walk with no final group left leaves no '
          'walk to list, and a decrypting walk is never abandoned', () async {
        await setUpJoined();
        await sayMany(1, 3, start: const Duration(minutes: -10));
        rig.server.rewriteEpoch = (real) => real.deepCopy()..clearOrder();

        // The open walk decrypts: however long the server refuses, it waits.
        final never = await passUntil(
          () async => await rig.receiver.abandonedWalks(c1) > 0,
          most: 16,
        );
        expect(never, -1);
        expect(rig.contexts.of(c1).walkBackoff, kWalkBackoffMax);
        expect(rig.unexpected, isEmpty);

        // The group goes (a reset) with an unfinished close walk in mode u.
        // The backoff is still at its maximum from the open walk's failures:
        // none of those count against this walk.
        await rig.device.vault.transaction((tx) => tx.deleteGroup(c1, 1));
        await putReceiveRecord(
          const ReceiveRecord(
            close: WalkEntry(pair: MlsPair(1, 1), mode: WalkMode.undecryptable),
          ),
        );
        // Nor does a call that fails (the network): eight of them in a row.
        rig.server.onCall = (c) async {
          if (c == 'listEpochMessages') throw const NetworkException('rig');
        };
        for (var i = 0; i < 8; i++) {
          rig.clock.advance(kWalkBackoffMax);
          await rig.receiver.pullLive(c1);
        }
        expect(await rig.receiver.abandonedWalks(c1), 0);
        // Nothing was counted against it: not the open walk's refusals, not
        // the failed calls.
        expect((await receiveRecord()).close!.mf, 0);
        rig.server.onCall = null;
        rig.clock.advance(kWalkBackoffMax);

        // Its own five refused pages, an hour apart, give it up.
        final passes = await passUntil(
          () async => await rig.receiver.abandonedWalks(c1) > 0,
        );

        expect(passes, kWalkGiveUpAfter);
        expect(rig.unexpected, hasLength(1));
        rig.unexpected.clear();
        // No walk is left. No since token was ever saved, so the reconcile
        // entry stays armed and the pass waits (never `complete`, never an
        // immediate next pass).
        rig.server.epochRequests.clear();
        final rest = await rig.receiver.pullLive(c1);
        expect(
          (rest.kind, rest.until),
          (ReceiveOutcomeKind.stopped, rig.clock.now().add(kWalkBackoff)),
        );
        expect(rig.server.epochRequests, isEmpty);
        expect((await receiveRecord()).close!.end, isTrue);
        expect(await rig.device.vault.messages(c1, limit: 10), isEmpty);
      });

      /// Generation 1's group is gone with its close walk of (1, 1)
      /// unfinished in mode u ([mf] refusals counted so far), and three
      /// messages of the pair on the server.
      Future<void> goneWithClose({
        int pageSize = kEpochPageSize,
        int mf = 0,
      }) async {
        await setUpJoined(pageSize: pageSize);
        await sayMany(1, 3, start: const Duration(minutes: -10));
        await rig.device.vault.transaction((tx) => tx.deleteGroup(c1, 1));
        await putReceiveRecord(
          ReceiveRecord(
            close: WalkEntry(
              pair: const MlsPair(1, 1),
              mode: WalkMode.undecryptable,
              mf: mf,
              mfAt: mf == 0 ? 0 : rig.clock.now().microsecondsSinceEpoch,
            ),
          ),
        );
      }

      test('an undecryptable walk refused across five app runs an hour apart '
          'is abandoned', () async {
        await goneWithClose();
        // The server never serves (1, 1) in order.
        rig.server.rewriteEpoch = (real) => real.deepCopy()..clearOrder();

        for (var run = 1; run <= kWalkGiveUpAfter; run++) {
          expect(await rig.receiver.abandonedWalks(c1), 0);
          // One pass per run: the walk backoff (memory) never passes its
          // first minute.
          await rig.receiver.pullLive(c1);
          if (run == kWalkGiveUpAfter) break;
          final close = (await receiveRecord()).close!;
          expect(close.mf, run);
          expect(close.end, isFalse);
          expect(rig.unexpected, isEmpty);
          await rig.restart();
          rig.clock.advance(kWalkRefusalSpacing);
        }

        expect(await rig.receiver.abandonedWalks(c1), 1);
        expect(rig.unexpected, hasLength(1));
        final e = rig.unexpected.single as E2eePipelineError;
        expect(e.step, 'receive.walk.abandoned');
        rig.unexpected.clear();
        final close = (await receiveRecord()).close!;
        expect((close.end, close.mf, close.mfAt), (true, 0, 0));
        // No row for messages that were never listed.
        expect(await rig.device.vault.messages(c1, limit: 10), isEmpty);
        // No walk is left; with no since token the reconcile entry stays
        // armed, so the pass waits instead of answering `complete`.
        rig.server.epochRequests.clear();
        final rest = await rig.receiver.pullLive(c1);
        expect(rest.kind, ReceiveOutcomeKind.stopped);
        expect(rig.server.epochRequests, isEmpty);
        expect(await rig.receiver.abandonedWalks(c1), 1);
      });

      test('refusals within the same hour count once', () async {
        await goneWithClose();
        rig.server.rewriteEpoch = (real) => real.deepCopy()..clearOrder();
        final start = rig.clock.now();

        // Four refused pages in the first quarter of an hour (the backoff of
        // 1, 2 and 4 minutes between them), and a restart in the middle.
        for (var n = 0; n < 4; n++) {
          await rig.receiver.pullLive(c1);
          final close = (await receiveRecord()).close!;
          expect(close.mf, 1);
          expect(close.mfAt, start.microsecondsSinceEpoch);
          if (n == 1) await rig.restart();
          rig.clock.value =
              rig.contexts.of(c1).walkBackoffUntil ??
              rig.clock.now().add(kWalkBackoff);
        }
        expect(rig.contexts.of(c1).orderMissing, greaterThan(1));
        expect(
          rig.clock.now().difference(start),
          lessThan(kWalkRefusalSpacing),
        );

        // One second short of the hour: still one.
        rig.clock.value = start.add(kWalkRefusalSpacing - seconds(1));
        await rig.receiver.pullLive(c1);
        expect((await receiveRecord()).close!.mf, 1);
        // A call that fails (the network) is no refusal, whenever it comes.
        rig.clock.value = start.add(kWalkRefusalSpacing * 2);
        rig.server.onCall = (c) async {
          if (c == 'listEpochMessages') throw const NetworkException('rig');
        };
        await rig.receiver.pullLive(c1);
        expect((await receiveRecord()).close!.mf, 1);
        rig.server.onCall = null;

        rig.clock.advance(kWalkBackoffMax);
        await rig.receiver.pullLive(c1);
        final close = (await receiveRecord()).close!;
        expect(close.mf, 2);
        expect(close.mfAt, rig.clock.now().microsecondsSinceEpoch);
        expect(await rig.receiver.abandonedWalks(c1), 0);
      });

      test('an applied page resets the abandonment count', () async {
        await goneWithClose(pageSize: 2, mf: kWalkGiveUpAfter - 1);
        expect((await receiveRecord()).close!.mf, kWalkGiveUpAfter - 1);
        // The first page is served, every later one is refused.
        var served = 0;
        rig.server.rewriteEpoch = (real) =>
            served++ == 0 ? real : (real.deepCopy()..clearOrder());

        await rig.receiver.pullLive(c1);

        // The applied page reset the count; the refused one after it is the
        // first of a new streak, not the fifth of the old one.
        final close = (await receiveRecord()).close!;
        expect(close.end, isFalse);
        expect(close.t, isNotEmpty);
        expect(close.mf, 1);
        expect(await rig.receiver.abandonedWalks(c1), 0);
        expect(rig.unexpected, isEmpty);
        expect((await row(mid(1)))!.state, StoredMessageState.undecryptable);
      });

      test('a walk whose generation has a provisional group is never '
          'abandoned', () async {
        await goneWithClose(mf: kWalkGiveUpAfter - 1);
        // An own init of generation 1 that has not settled: its group can
        // still become final.
        Future<void> putProvisional() => rig.device.vault.transaction(
          (tx) => tx.putGroup(
            GroupRecord(
              conversationId: c1,
              generation: 1,
              epoch: 1,
              state: Uint8List(1),
              provisional: true,
              provisionalCreatedAtMicros: rig.clock
                  .now()
                  .microsecondsSinceEpoch,
            ),
          ),
        );
        await putProvisional();
        rig.server.rewriteEpoch = (real) => real.deepCopy()..clearOrder();

        // Refused pages hours apart: none is counted, the walk is kept.
        for (var i = 0; i < 3; i++) {
          rig.clock.advance(kWalkRefusalSpacing + kWalkBackoffMax);
          await rig.receiver.pullLive(c1);
          final close = (await receiveRecord()).close!;
          expect((close.end, close.mf), (false, kWalkGiveUpAfter - 1));
        }
        expect(rig.contexts.of(c1).orderMissing, 3);
        expect(await rig.receiver.abandonedWalks(c1), 0);
        expect(rig.unexpected, isEmpty);

        // With the provisional group gone the next refused page is the fifth.
        await rig.device.vault.transaction((tx) => tx.deleteGroup(c1, 1));
        rig.clock.advance(kWalkRefusalSpacing + kWalkBackoffMax);
        await rig.receiver.pullLive(c1);
        expect(await rig.receiver.abandonedWalks(c1), 1);
        expect(rig.unexpected, hasLength(1));
        rig.unexpected.clear();
      });

      test('a complete pass between two fruitless catch-ups at one pair does '
          'not end the streak', () async {
        await setUpJoined();
        await prime();
        await say(bobGroup(), 1);
        noCommitMessage(2, 5, seconds(1));
        rig.server.livePageSize = 1;
        final first = await rig.receiver.pullLive(c1);
        expect(first.until, rig.clock.now().add(kWalkBackoff));
        // Nothing waits: a complete pass.
        expect(await rig.receiver.pullLive(c1), ReceiveOutcome.complete);

        rig.clock.advance(kWalkBackoff);
        await say(bobGroup(), 3, at: seconds(2));
        noCommitMessage(4, 6, seconds(3));
        final second = await rig.receiver.pullLive(c1);

        // The same pair: the second fruitless catch-up waits twice as long.
        expect(second.kind, ReceiveOutcomeKind.stopped);
        expect(second.until, rig.clock.now().add(kWalkBackoff * 2));
      });
    });
  }
}

/// A sink that returns without walking (a buggy sink): catch-up must not
/// apply the commit, since the receiver's record says the walk did not end.
class _NoWalkSink implements EpochMessageSink {
  _NoWalkSink(this.receiver);

  final MessageReceiver receiver;

  @override
  Future<void> completeEpoch(
    String conversationId,
    MlsPair pair, {
    required BudgetPriority priority,
  }) async {}

  @override
  Future<void> markEpochUndecryptable(
    String conversationId,
    MlsPair pair, {
    required BudgetPriority priority,
  }) async {}

  @override
  Future<bool> epochWalkDone(String conversationId, MlsPair pair) =>
      receiver.epochWalkDone(conversationId, pair);
}
