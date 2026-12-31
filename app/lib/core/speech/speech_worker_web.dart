import 'dart:async';
import 'dart:js_interop';

/// The script `web/asr_worker.js`, which says what goes in and what comes out.
/// Change the number with it: a page that is still open must not meet a newer
/// worker.
const _script = 'asr_worker.js?v=1';

@JS('Worker')
extension type _Worker._(JSObject _) implements JSObject {
  external factory _Worker(String url);
  external void postMessage(JSObject message, JSArray<JSObject> transfer);
  external set onmessage(JSFunction handler);
  external set onerror(JSFunction handler);
  external void terminate();
}

extension type _Event._(JSObject _) implements JSObject {
  external SpeechAnswer get data;
}

/// One answer of the worker.
extension type SpeechAnswer._(JSObject _) implements JSObject {
  external int get id;
  external String? get text;
  external JSObject? get files;
  external bool? get ack;
  external bool? get done;
  external String? get failed;
}

/// Why the worker could not do it: `engine`, `space`, `damaged` or `stopped`.
class SpeechWorkerException implements Exception {
  const SpeechWorkerException(this.why);
  final String why;

  @override
  String toString() => 'SpeechWorkerException($why)';
}

/// A worker, which starts with the first work. [close] is the only way to get
/// its memory back.
class SpeechWorker {
  _Worker? _worker;
  final _jobs = <int, StreamController<SpeechAnswer>>{};
  int _next = 0;

  _Worker _started() => _worker ??= _Worker(_script)
    ..onmessage = ((_Event event) {
      final answer = event.data;
      final job = _jobs[answer.id];
      if (job == null) return;
      if (answer.failed case final why?) {
        job.addError(SpeechWorkerException(why));
      } else if (answer.done != true) {
        return job.add(answer);
      }
      _jobs.remove(answer.id);
      unawaited(job.close());
    }).toJS
    ..onerror = ((JSObject _) => close()).toJS;

  /// Asks for [what] and gives its answers, up to the last. Cancelling them
  /// stops the work; [SpeechWorkerJob.end] tells when it is over.
  SpeechWorkerJob ask(
    Map<String, Object?> what, {
    List<JSObject> transfer = const [],
  }) {
    final id = _next++;
    final answers = _jobs[id] = StreamController<SpeechAnswer>();
    _post(id, what, transfer);
    return SpeechWorkerJob._(this, id, answers);
  }

  void _post(int id, Map<String, Object?> what, List<JSObject> transfer) =>
      _started().postMessage(
        {...what, 'id': id}.jsify()! as JSObject,
        transfer.toJS,
      );

  void close() {
    _worker?.terminate();
    _worker = null;
    final jobs = [..._jobs.values];
    _jobs.clear();
    for (final job in jobs) {
      job.addError(const SpeechWorkerException('engine'));
      unawaited(job.close());
    }
  }
}

class SpeechWorkerJob {
  SpeechWorkerJob._(this._worker, this._id, this._answers);

  final SpeechWorker _worker;
  final int _id;
  final StreamController<SpeechAnswer> _answers;

  Stream<SpeechAnswer> get answers => _answers.stream;

  /// More for the same work.
  void add(Map<String, Object?> what) {
    if (_worker._jobs.containsKey(_id)) _worker._post(_id, what, const []);
  }

  /// Nobody wants it any more. It still answers that it is over.
  void stop() => add(const {'op': 'stop'});
}
