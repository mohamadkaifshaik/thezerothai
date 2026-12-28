// Web only, and only with --wasm: Flutter's web server sends the cross-origin
// isolation headers there, which `opfsLocks` (and SharedArrayBuffer) needs.
//   cd app && flutter drive --driver=test_driver/integration_test.dart
//     --target=integration_test/drift_worker_channel_test.dart -d web-server
//     --browser-name=chrome --driver-port=<port> --headless --wasm
//
// With `opfsLocks`, sqlite runs in one worker and its files in another. They
// talk through a SharedArrayBuffer: store a value, `Atomics.notify`, and the
// other side returns from `Atomics.wait`. A thread that is preempted between
// the store and the notify wakes the other side late, when it is already
// waiting for the NEXT value. sqlite3 before 3.9.2 took that wake-up for a
// request (or a response) and the statement failed with "SQL logic error
// (code 1)".
// These tests send that late wake-up on purpose, to the checked-in
// web/drift_worker.js. See web/DRIFT_WEB_SETUP.md.
import 'package:dzeroth/core/storage/app_database.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'support/drift_worker_channel.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  group('drift worker file channel', skip: !kIsWeb || !kIsWasm, () {
    testWidgets('the page is cross-origin isolated (else nothing below is '
        'checked)', (tester) async {
      expect(crossOriginIsolated, isTrue);
    });

    testWidgets('the file worker does not answer a wake-up that carries no '
        'request', (tester) async {
      final channel = await FileWorkerChannel.start();
      addTearDown(channel.dispose);
      for (var i = 0; i < 5; i++) {
        channel.clearResponse();
        await channel.wakeWithoutRequest();
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(channel.response, isNull, reason: 'answered with no request');
      }
      // It still answers a real one.
      expect(await channel.request(FileWorkerChannel.stopServer), 0);
    });

    testWidgets('the cache database opens and keeps rows while both sides are '
        'woken with nothing to read', (tester) async {
      final db = AppDatabase(
        openWithEmptyWakeUps(
          'dz_wakeups_${DateTime.now().microsecondsSinceEpoch}',
        ),
      );
      addTearDown(db.close);
      for (var i = 0; i < 20; i++) {
        await db.writeSetting('wake-up-$i', '$i');
      }
      for (var i = 0; i < 20; i++) {
        expect(await db.readSetting('wake-up-$i'), '$i');
      }
    });

    testWidgets('an error the file worker turns into code 1 is printed, with '
        'the operation', (tester) async {
      final channel = await FileWorkerChannel.start();
      addTearDown(channel.dispose);
      // File 0 was never opened: not a VfsException, so sqlite sees only 1.
      expect(await channel.request(FileWorkerChannel.xUnlock), 1);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(
        channel.printed,
        contains(
          allOf(
            startsWith('[drift worker] Caught '),
            contains('WorkerOperation.xUnlock'),
          ),
        ),
      );
    });
  });
}
