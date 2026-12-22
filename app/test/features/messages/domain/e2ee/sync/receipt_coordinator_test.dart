import 'package:dzeroth/core/vault/vault_session.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sync/receipt_coordinator.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sync/vault_receipt_store.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../support/rigs/vault_session_rig.dart';

void main() {
  test('ReceiptCoordinator batches bursts and respects read-receipts privacy toggle', () {
    fakeAsync((async) {
      var readEnabled = true;
      final sent = <({String convId, pb.MessageReceiptKind kind, List<String> ids, int wm})>[];

      final coord = ReceiptCoordinator(
        sendReceipt: (convId, kind, ids, wm) async {
          sent.add((convId: convId, kind: kind, ids: ids, wm: wm));
          return true;
        },
        isReadReceiptsEnabled: (_) => readEnabled,
        debounce: const Duration(milliseconds: 500),
      );

      // Burst of 3 delivered messages coalesces into 1 batch.
      coord.noteDelivered('c1', messageId: 'm1', createdAtUnixMs: 1000);
      coord.noteDelivered('c1', messageId: 'm2', createdAtUnixMs: 2000);
      coord.noteDelivered('c1', messageId: 'm3', createdAtUnixMs: 1500);

      async.elapse(const Duration(milliseconds: 600));
      async.flushMicrotasks();

      expect(sent, hasLength(1));
      expect(sent.single.kind, pb.MessageReceiptKind.MESSAGE_RECEIPT_KIND_DELIVERED);
      expect(sent.single.ids, containsAll(['m1', 'm2', 'm3']));
      expect(sent.single.wm, 2000);

      // Disable read receipts: READ is suppressed, DELIVERED still works.
      readEnabled = false;
      coord.noteRead('c1', messageId: 'm3', watermarkUnixMs: 2000);
      async.elapse(const Duration(milliseconds: 600));
      async.flushMicrotasks();
      expect(sent, hasLength(1));

      // Re-enable read receipts: READ fires.
      readEnabled = true;
      coord.noteRead('c1', messageId: 'm3', watermarkUnixMs: 2000);
      async.elapse(const Duration(milliseconds: 600));
      async.flushMicrotasks();
      expect(sent, hasLength(2));
      expect(sent.last.kind, pb.MessageReceiptKind.MESSAGE_RECEIPT_KIND_READ);
      expect(sent.last.wm, 2000);

      coord.dispose();
    });
  });

  group('across an app restart', () {
    late VaultSession session;
    setUp(() async => (session, _) = await openVaultSession());
    tearDown(() => session.close());

    const read = pb.MessageReceiptKind.MESSAGE_RECEIPT_KIND_READ;
    const delivered = pb.MessageReceiptKind.MESSAGE_RECEIPT_KIND_DELIVERED;

    ReceiptCoordinator launch(
      List<(String, pb.MessageReceiptKind, List<String>, int)> sent, {
      bool Function()? takes,
      Duration debounce = const Duration(milliseconds: 1),
    }) => ReceiptCoordinator(
      store: VaultReceiptStore(session),
      debounce: debounce,
      isReadReceiptsEnabled: (_) => true,
      sendReceipt: (id, kind, ids, wm) async {
        if (!(takes?.call() ?? true)) return false;
        sent.add((id, kind, ids, wm));
        return true;
      },
    );
    Future<void> settle() =>
        Future<void>.delayed(const Duration(milliseconds: 40));

    test('one noted and not queued is sent by the next launch, once', () async {
      final sent = <(String, pb.MessageReceiptKind, List<String>, int)>[];
      final killed = launch(sent, debounce: const Duration(hours: 1))
        ..noteDelivered('c1', messageId: 'm1', createdAtUnixMs: 1000)
        ..noteDelivered('c1', messageId: 'm2', createdAtUnixMs: 2000)
        ..noteRead('c1', messageId: 'm2', watermarkUnixMs: 2000);
      await settle();
      killed.dispose();
      expect(sent, isEmpty);

      final next = launch(sent);
      await next.restore();
      await settle();
      expect(sent.map((s) => (s.$1, s.$2, s.$3.join(','), s.$4)).toSet(), {
        ('c1', delivered, 'm1,m2', 2000),
        ('c1', read, 'm2', 2000),
      });
      next.dispose();

      final third = launch(sent);
      await third.restore();
      await settle();
      expect(sent, hasLength(2), reason: 'nothing is owed any more');
      third.dispose();
    });

    test('one that could not be queued is kept, and goes with the next', () async {
      final sent = <(String, pb.MessageReceiptKind, List<String>, int)>[];
      var takes = false;
      final coordinator = launch(sent, takes: () => takes)
        ..noteDelivered('c1', messageId: 'm1', createdAtUnixMs: 1000);
      await settle();
      expect((await VaultReceiptStore(session).readAll())['c1'], hasLength(1));
      takes = true;
      coordinator.noteDelivered('c1', messageId: 'm2', createdAtUnixMs: 2000);
      await settle();
      expect(sent.single.$3, ['m1', 'm2']);
      expect(await VaultReceiptStore(session).readAll(), isEmpty);
      coordinator.dispose();
    });

    test('a long burst names the newest ids only; the watermark covers the '
        'rest', () async {
      final sent = <(String, pb.MessageReceiptKind, List<String>, int)>[];
      final coordinator = launch(sent);
      for (var i = 1; i <= 300; i++) {
        coordinator.noteDelivered('c1', messageId: 'm$i', createdAtUnixMs: i);
      }
      await settle();
      expect(sent.single.$3, hasLength(kReceiptIdsMax));
      expect(sent.single.$3.last, 'm300');
      expect(sent.single.$4, 300);
      coordinator.dispose();
    });
  });
}
