import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'speech_answers.dart';
import 'speech_engine.dart';
import 'speech_languages.dart';
import 'speech_pack_store.dart';
import 'speech_pack_store_web.dart' show privateFiles;
import 'speech_packs.dart';
import 'speech_worker_web.dart';

@JS('fetch')
external JSPromise<_Reply> _fetch(String url);

extension type _Reply._(JSObject _) implements JSObject {
  external int get status;
  external _Headers get headers;
  external _Body? get body;
}

extension type _Body._(JSObject _) implements JSObject {
  external JSPromise cancel();
}

extension type _Headers._(JSObject _) implements JSObject {
  external String? get(String name);
}

@JS('WebAssembly.validate')
external bool _validate(JSUint8Array module);

/// [SpeechEngine] in a browser: `web/asr_worker.js` with the same engine as
/// WebAssembly.
class WorkerSpeechEngine implements SpeechEngine {
  WorkerSpeechEngine(this._store, {this._idle = const Duration(minutes: 2)});

  final SpeechPackStore _store;
  final Duration _idle;
  final _worker = SpeechWorker();
  Timer? _rest;

  /// The end of the last work that was asked for: the next one waits for it.
  Future<void> _last = Future.value();
  int _waiting = 0;

  Future<bool>? _supported;

  @override
  Future<bool> supported() => _supported ??= _starts();

  /// A module with one SIMD instruction, which the engine is full of.
  static final _simd = Uint8List.fromList([
    0, 97, 115, 109, 1, 0, 0, 0, 1, 5, 1, 96, 0, 1, 123, 3, //
    2, 1, 0, 10, 10, 1, 8, 0, 65, 0, 253, 15, 253, 98, 11,
  ]);

  /// The files need a place of their own, which a private window may refuse,
  /// and the engine must be part of this build: the host answers for a missing
  /// file with the app's page.
  Future<bool> _starts() async {
    try {
      return await _found();
    } on Object {
      _supported = null; // asked again another time
      throw const SpeechEngineException();
    }
  }

  Future<bool> _found() async {
    if (!globalContext.has('DecompressionStream') ||
        !_validate(_simd.toJS) ||
        !await privateFiles()) {
      return false;
    }
    // Only what kind of file it is, not the file.
    final reply = await _fetch('asr/dz_asr.wasm').toDart;
    unawaited(reply.body?.cancel().toDart.then((_) {}, onError: (_) {}));
    if (reply.status >= 500) throw const SpeechEngineException();
    return reply.status == 200 &&
        (reply.headers.get('content-type') ?? '').contains('wasm');
  }

  /// WebAssembly on one thread takes about a third of the time of the speech
  /// on a fast computer and more than all of it on a slow one.
  @override
  bool get canFollow => false;

  @override
  Future<SpeechHeard> listen(Float32List pcm) async => heardOf(
    await _inTurn(
      () async => {
        'op': 'listen',
        'vad': await _name(kSpeechFinder),
        'lid': await _name(kLanguageFinder),
        'pcm': pcm.toJS,
      },
    ).first,
  );

  @override
  Stream<SpeechProgress> transcribe(
    Float32List pcm,
    SpeechLanguage language,
  ) async* {
    final words = <SpeechWord>[];
    var done = 0.0;
    final pieces = _inTurn(
      () async => {
        'op': 'write',
        'asr': await _name(speechPackOf(language)),
        'vad': await _name(kSpeechFinder),
        'par': await _name(kParagraphFinder),
        'language': language.modelCode,
        'pcm': pcm.toJS,
      },
    );
    yield* pieces.map((json) {
      final piece = pieceOf(json);
      words.addAll(piece.words);
      return (done: done = piece.done, words: List.unmodifiable(words));
    });
    // The recording may end in silence, or be nothing else.
    if (done < 1) yield (done: 1, words: List.unmodifiable(words));
  }

  @override
  Stream<SpeechLive> follow(Stream<Float32List> mic, SpeechLanguage language) =>
      Stream.error(const SpeechEngineException());

  Future<String> _name(SpeechPack pack) async =>
      await _store.locate(pack) ?? (throw const SpeechEngineException());

  /// Does [work] when everything asked for before is over, and gives its
  /// answers.
  Stream<String> _inTurn(Future<Map<String, Object?>> Function() work) {
    final out = StreamController<String>();
    SpeechWorkerJob? job;
    var gone = false;

    Future<void> run() async {
      final before = _last;
      final finished = Completer<void>();
      _last = finished.future;
      _waiting++;
      _rest?.cancel();
      await before;
      try {
        if (gone) return;
        final asked = await work();
        if (gone) return;
        final started = job = _worker.ask(asked);
        await for (final answer in started.answers) {
          if (answer.text case final text? when !gone) out.add(text);
        }
      } on Object {
        if (!gone) out.addError(const SpeechEngineException());
      } finally {
        _waiting--;
        finished.complete();
        if (_waiting == 0) _rest = Timer(_idle, release);
        unawaited(out.close());
      }
    }

    out
      ..onListen = run
      ..onCancel = () {
        gone = true;
        job?.stop();
      };
    return out.stream;
  }

  @override
  Future<void> release() async {
    _rest?.cancel();
    _worker.close();
  }
}
