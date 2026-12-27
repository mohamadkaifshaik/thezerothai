// The entry point of app/web/drift_worker.js, drift's web worker (shared and
// dedicated). Compiled with dart2js against the drift and sqlite3 versions in
// pubspec.lock by `make drift-worker` (tool/build_drift_worker.dart); not an
// app entry point and not something to `dart run`. See web/DRIFT_WEB_SETUP.md.
import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:drift/wasm.dart';

void main() {
  _recheckAtomicsWait();
  runZoned(
    WasmDatabase.workerMainForOpen,
    zoneSpecification: ZoneSpecification(print: _printFileWorkerErrors),
  );
}

@JS('Atomics')
extension type _Atomics._(JSObject _) implements JSObject {
  external static JSFunction get wait;
  external static set wait(JSFunction value);
  external static int load(JSInt32Array view, int index);
}

/// Makes `Atomics.wait` in this worker return only when the value changed or
/// the time ran out, not on a wake-up alone.
///
/// With `opfsLocks`, sqlite's worker and its file worker (both run this
/// script) hand each other requests with store + notify + wait. A side that is
/// preempted between its store and its notify wakes the other one late, when
/// that already waits for the next value. sqlite3 3.5.2 waits once and takes
/// any return for a value: the file worker then answers a request nobody made
/// with code 1 ("SQL logic error"), or sqlite reads a missing response, and
/// from there the two are out of step. sqlite3 3.9.2 re-checks the value
/// itself (sync_channel.dart): remove this once pubspec.lock is there.
///
/// A re-wait starts the full [timeout] again, as sqlite3 3.9.2 does; it only
/// says when the file worker counts as idle.
void _recheckAtomicsWait() {
  // Older browsers have none, and then no `opfsLocks` either: the worker must
  // still start for the other storages.
  if (!globalContext.has('Atomics')) return;
  final nativeWait = _Atomics.wait;
  _Atomics.wait = (JSInt32Array view, int index, int value, [int? timeout]) {
    while (true) {
      // No timeout has to stay absent: null would be read as 0.
      final result = timeout == null
          ? nativeWait.callAsFunction(null, view, index.toJS, value.toJS)
          : nativeWait.callAsFunction(
              null,
              view,
              index.toJS,
              value.toJS,
              timeout.toJS,
            );
      if ((result as JSString).toDart != 'ok' ||
          _Atomics.load(view, index) != value) {
        return result;
      }
    }
  }.toJS;
}

/// The worker is built with sqlite3's `sqlite3.wasm.worker.debug`, the only
/// place its file worker names the browser exception it turns into a bare
/// result code. Those lines get the prefix the test driver looks for. They
/// name the exception and the file operation: no database name, SQL, key or
/// row. The flag also prints two lines for nearly every statement, which are
/// dropped. Anything else, such as sqlite's own log (it can quote SQL), is
/// printed as before, without the prefix, so the driver leaves it out.
void _printFileWorkerErrors(
  Zone self,
  ZoneDelegate parent,
  Zone zone,
  String line,
) {
  if (line.startsWith('Acquired implicit lock for ') ||
      line.startsWith('Closing sync handle for ')) {
    return;
  }
  final fromFileWorker =
      line.startsWith('Caught ') ||
      line.startsWith('Could not delete entry: ') ||
      line.startsWith('Could not obtain sync handle ') ||
      line.startsWith('Ignoring error during close');
  parent.print(zone, fromFileWorker ? '[drift worker] $line' : line);
}
