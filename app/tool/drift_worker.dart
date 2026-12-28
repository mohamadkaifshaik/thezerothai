// The entry point of app/web/drift_worker.js, drift's web worker (shared and
// dedicated). Compiled with dart2js against the drift and sqlite3 versions in
// pubspec.lock by `make drift-worker` (tool/build_drift_worker.dart); not an
// app entry point and not something to `dart run`. See web/DRIFT_WEB_SETUP.md.
import 'dart:async';

import 'package:drift/wasm.dart';

void main() => runZoned(
  WasmDatabase.workerMainForOpen,
  zoneSpecification: ZoneSpecification(print: _printFileWorkerErrors),
);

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
