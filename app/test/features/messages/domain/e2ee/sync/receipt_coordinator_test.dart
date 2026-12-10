import 'package:dzeroth/features/messages/domain/e2ee/sync/receipt_coordinator.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ReceiptCoordinator batches bursts and respects read-receipts privacy toggle', () {
    fakeAsync((async) {
      var readEnabled = true;
      final sent =
          <
            ({
              String convId,
              pb.MessageReceiptKind kind,
              List<String> ids,
              int wm,
            })
          >[];

      final coord = ReceiptCoordinator(
        sendReceipt: (convId, kind, ids, wm) async {
          sent.add((convId: convId, kind: kind, ids: ids, wm: wm));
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
      expect(
        sent.single.kind,
        pb.MessageReceiptKind.MESSAGE_RECEIPT_KIND_DELIVERED,
      );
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
}
