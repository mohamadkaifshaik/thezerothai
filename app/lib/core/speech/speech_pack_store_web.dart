import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'speech_pack_store.dart';
import 'speech_packs.dart';
import 'speech_worker_web.dart';

@JS('navigator.storage')
external _Storage? get _storage;

extension type _Storage._(JSObject _) implements JSObject {
  external JSPromise<JSObject> getDirectory();
  external JSPromise<JSBoolean> persist();
}

/// Whether this window has files of its own. A private one may not.
Future<bool> privateFiles() async {
  try {
    await _storage!.getDirectory().toDart;
    return true;
  } on Object {
    return false;
  }
}

/// [SpeechPackStore] in the browser's private file system, which only a worker
/// may write to everywhere. The worker unzips.
class PrivateFilesSpeechPackStore implements SpeechPackStore {
  /// Not the engine's: that one is ended to give its memory back, and a download
  /// goes on.
  final _worker = SpeechWorker();

  @override
  Future<Map<String, int>> installed() async {
    if (!await privateFiles()) return const {};
    try {
      final answer = await _worker.ask({'op': 'files'}).answers.first;
      final files = answer.files.dartify()! as Map<Object?, Object?>;
      return {
        for (final MapEntry(:key, :value) in files.entries)
          key! as String: (value! as num).toInt(),
      };
    } on SpeechWorkerException {
      return const {};
    }
  }

  @override
  Future<String?> locate(SpeechPack pack) async =>
      (await installed()).containsKey(pack.key) ? pack.key : null;

  @override
  Future<void> delete(String key) =>
      _worker.ask({'op': 'delete', 'name': key}).answers.drain<void>();

  @override
  Future<void> write(SpeechPack pack, Stream<List<int>> gzipped) async {
    final job = _worker.ask({'op': 'keep', 'name': pack.key});
    final answers = StreamIterator(job.answers);
    try {
      await for (final bytes in gzipped) {
        job.add({'op': 'chunk', 'bytes': Uint8List.fromList(bytes).toJS});
        // One at a time, so that a slow disk does not fill the memory.
        await answers.moveNext();
      }
      job.add(const {'op': 'end'});
      while (await answers.moveNext()) {}
    } on SpeechWorkerException catch (e) {
      throw SpeechPackException(switch (e.why) {
        'space' => SpeechPackProblem.noSpace,
        'stopped' => SpeechPackProblem.stopped,
        _ => SpeechPackProblem.damaged,
      });
    } on Object {
      // The download failed, not the file: nothing of it stays.
      job.stop();
      try {
        while (await answers.moveNext()) {}
      } on SpeechWorkerException {
        // As it was told to.
      }
      rethrow;
    }
    // So that the browser does not throw it away when it needs room. It may ask
    // the person, or say no; the pack works either way.
    unawaited(_storage?.persist().toDart.then((_) {}, onError: (Object _) {}));
  }
}
