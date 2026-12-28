import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:drift/drift.dart';
import 'package:drift/wasm.dart';
import 'package:dzeroth/core/storage/app_database.dart';

@JS()
external bool get crossOriginIsolated;

@JS('SharedArrayBuffer')
extension type _SharedBuffer._(JSObject _) implements JSObject {
  external factory _SharedBuffer(int length);
}

@JS('Int32Array')
extension type _Int32View._(JSObject _) implements JSObject {
  external factory _Int32View(_SharedBuffer buffer);
}

@JS('Atomics')
extension type _Atomics._(JSObject _) implements JSObject {
  external static int load(_Int32View view, int index);
  external static int store(_Int32View view, int index, int value);
  external static int notify(_Int32View view, int index);
}

@JS('Worker')
extension type _Worker._(JSObject _) implements JSObject {
  external factory _Worker(String url);
  external set onmessage(JSFunction listener);
  external void postMessage(JSAny? message);
  external void terminate();
}

@JS('Blob')
extension type _Blob._(JSObject _) implements JSObject {
  external factory _Blob(JSArray<JSString> parts, JSObject options);
}

@JS('URL.createObjectURL')
external String _createObjectUrl(_Blob blob);

@JS('navigator.storage.getDirectory')
external JSPromise<_Directory> _opfsRoot();

extension type _Directory._(JSObject _) implements JSObject {
  external JSPromise<JSAny?> removeEntry(String name, JSObject options);
}

/// "No value yet" in both slots (sqlite3's sync_channel.dart).
const int _nothing = -1;

/// The URL of a script that runs [before], then the checked-in drift worker.
String _driftWorkerScript({required String before}) {
  final script = Uri.base.resolveUri(AppDatabase.driftWorkerUri);
  return _createObjectUrl(
    _Blob(
      ['$before\nimportScripts("$script");'.toJS].toJS,
      JSObject()..['type'] = 'text/javascript'.toJS,
    ),
  );
}

/// Notifies slot [index] until somebody was waiting on it.
Future<void> _wake(_Int32View view, int index) async {
  final deadline = DateTime.now().add(const Duration(seconds: 10));
  while (_Atomics.notify(view, index) == 0) {
    if (DateTime.now().isAfter(deadline)) {
      throw TimeoutException('nobody waits on slot $index');
    }
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

/// A drift database on `opfsLocks` whose two workers are woken all the time
/// without a request or a response, for five seconds from the open on. The
/// workers are the checked-in ones; only the notifies are added.
QueryExecutor openWithEmptyWakeUps(String name) {
  const wake = """
    onmessage = (event) => {
      const view = new Int32Array(event.data);
      const end = Date.now() + 5000;
      while (Date.now() < end) {
        Atomics.notify(view, 0);
        Atomics.notify(view, 1);
      }
      close();
    };
  """;
  final script = _driftWorkerScript(
    before:
        '''
      if (self.Worker) {
        const RealWorker = self.Worker;
        self.Worker = class extends RealWorker {
          postMessage(message, transfer) {
            const shared = message?.payload?.synchronizationBuffer;
            if (shared) {
              const waker = new RealWorker(
                URL.createObjectURL(new Blob([`$wake`])));
              waker.postMessage(shared);
            }
            super.postMessage(message, transfer);
          }
        };
      }
    ''',
  );
  return DatabaseConnection.delayed(
    Future(() async {
      final probed = await WasmDatabase.probe(
        sqlite3Uri: Uri.base.resolveUri(AppDatabase.sqlite3WasmUri),
        driftWorkerUri: Uri.parse(script),
        databaseName: name,
      );
      return probed.open(WasmStorageImplementation.opfsLocks, name);
    }),
  );
}

/// The drift worker hosting a throwaway OPFS directory, with this page in the
/// place of sqlite3's `WasmVfs` (sqlite3's sync_channel.dart: slot 0 is the
/// request, slot 1 the response).
class FileWorkerChannel {
  FileWorkerChannel._(this._worker, this._root, this._view);

  /// Indexes into sqlite3's `WorkerOperation`.
  static const int xUnlock = 11;
  static const int stopServer = 12;

  static const int _request = 0;
  static const int _response = 1;

  final _Worker _worker;
  final String _root;
  final _Int32View _view;

  /// What the worker printed to its console.
  final List<String> printed = [];

  static Future<FileWorkerChannel> start() async {
    final sync = _SharedBuffer(8);
    final view = _Int32View(sync);
    _Atomics.store(view, _request, _nothing);
    final root = 'dz_channel_test_${DateTime.now().microsecondsSinceEpoch}';
    final worker = _Worker(
      _driftWorkerScript(
        // Still printed too: the driver shows these lines after the run.
        before: '''
        const print = console.log.bind(console);
        console.log = (line) => { print(line); postMessage(String(line)); };
      ''',
      ),
    );
    final channel = FileWorkerChannel._(worker, root, view);
    final ready = Completer<void>();
    worker.onmessage = (JSObject event) {
      final data = event['data'];
      if (data.isA<JSString>()) {
        channel.printed.add((data as JSString).toDart);
      } else if (!ready.isCompleted) {
        ready.complete();
      }
    }.toJS;
    final options = JSObject()
      ..['clientVersion'] = 2.toJS
      ..['root'] = root.toJS
      ..['synchronizationBuffer'] = sync
      ..['communicationBuffer'] = _SharedBuffer(64 * 1024 + 2048);
    worker.postMessage(
      JSObject()
        ..['type'] = 'StartFileSystemServer'.toJS
        ..['payload'] = options,
    );
    await ready.future.timeout(const Duration(seconds: 10));
    return channel;
  }

  /// The response code, or null while there is none.
  int? get response {
    final value = _Atomics.load(_view, _response);
    return value == _nothing ? null : value;
  }

  void clearResponse() => _Atomics.store(_view, _response, _nothing);

  /// The late `notify` of a request that was already served.
  Future<void> wakeWithoutRequest() => _wake(_view, _request);

  Future<int> request(int opcode) async {
    clearResponse();
    _Atomics.store(_view, _request, opcode);
    _Atomics.notify(_view, _request);
    final deadline = DateTime.now().add(const Duration(seconds: 10));
    while (true) {
      if (response case final code?) return code;
      if (DateTime.now().isAfter(deadline)) {
        throw TimeoutException('no response to operation $opcode');
      }
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  Future<void> dispose() async {
    _worker.terminate();
    try {
      final root = await _opfsRoot().toDart;
      await root
          .removeEntry(_root, JSObject()..['recursive'] = true.toJS)
          .toDart;
    } catch (_) {
      // A leftover empty directory in a throwaway profile.
    }
  }
}
