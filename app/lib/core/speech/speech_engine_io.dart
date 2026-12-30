import 'dart:async';
import 'dart:ffi';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

import 'speech_answers.dart';
import 'speech_engine.dart';
import 'speech_languages.dart';
import 'speech_pack_store.dart';
import 'speech_packs.dart';

/// How many threads write a recording down. One, until a phone was measured:
/// the engine is slower with more when a slow core joins in
/// (`app/rust_asr/README.md`, "Measure on a phone").
const kSpeechThreads = 1;

/// [SpeechEngine] over `libdz_asr.so`, in an isolate of its own, so that the UI
/// never waits for it. The isolate starts with the first work and ends after
/// `idle` without any.
class IsolateSpeechEngine implements SpeechEngine {
  /// [library]: its name or path; null where there is none.
  IsolateSpeechEngine(
    this._store, {
    required String? library,
    this._idle = const Duration(minutes: 2),
  }) : _library = library;

  final SpeechPackStore _store;
  final String? _library;
  final Duration _idle;

  _Worker? _worker;
  Timer? _rest;

  /// The end of the last work that was asked for: the next one waits for it.
  Future<void> _last = Future.value();
  int _waiting = 0;

  bool? _supported;

  @visibleForTesting
  bool get running => _worker != null;

  @override
  Future<bool> supported() async => _supported ??= _opens();

  bool _opens() {
    final library = _library;
    if (library == null) return false;
    try {
      return DynamicLibrary.open(library).providesSymbol('dz_asr_listen');
    } on ArgumentError {
      return false; // built without it
    }
  }

  @override
  bool get canFollow => true;

  @override
  Future<SpeechHeard> listen(Float32List pcm) async => heardOf(
    await _inTurn(
      () async => _Listen(
        await _path(kSpeechFinder),
        await _path(kLanguageFinder),
        _sent(pcm),
      ),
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
      () async =>
          _Write(await _model(language), language.modelCode, _sent(pcm)),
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
      _inTurn(
        () async => _Follow(await _model(language), language.modelCode),
        mic: mic,
      ).map(liveOf);

  Future<_Model> _model(SpeechLanguage language) async => (
    asr: await _path(speechPackOf(language)),
    vad: await _path(kSpeechFinder),
    par: await _path(kParagraphFinder),
  );

  Future<String> _path(SpeechPack pack) async =>
      await _store.locate(pack) ?? (throw const SpeechEngineException());

  static TransferableTypedData _sent(Float32List pcm) =>
      TransferableTypedData.fromList([pcm]);

  /// Does [work] when everything asked for before is done, and gives its
  /// answers. [mic]: what a live session goes on hearing.
  Stream<String> _inTurn(
    Future<_Work> Function() work, {
    Stream<Float32List>? mic,
  }) {
    final out = StreamController<String>();
    _Job? job;
    StreamSubscription<Float32List>? hearing;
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
        if (_worker?.dead ?? true) _worker = _Worker(_library!);
        final started = job = _worker!.start(asked);
        if (gone) started.stop();
        hearing = mic?.listen(
          (pcm) => started.hear(_sent(pcm)),
          onDone: started.end,
          onError: (Object _) => started.end(),
        );
        await for (final answer in started.answers) {
          if (!gone) out.add(answer);
        }
      } on Object {
        if (!gone) out.addError(const SpeechEngineException());
      } finally {
        await hearing?.cancel();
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
    final worker = _worker;
    _worker = null;
    await worker?.close();
  }
}

typedef _Model = ({String asr, String vad, String par});

// What is asked of the isolate.
sealed class _Work {
  const _Work();
}

class _Listen extends _Work {
  const _Listen(this.vad, this.lid, this.pcm);
  final String vad;
  final String lid;
  final TransferableTypedData pcm;
}

class _Write extends _Work {
  const _Write(this.model, this.language, this.pcm);
  final _Model model;
  final String language;
  final TransferableTypedData pcm;
}

class _Follow extends _Work {
  const _Follow(this.model, this.language);
  final _Model model;
  final String language;
}

// What goes in: a job with its work, what a live job hears, its end, _Close.
//   ({int job, _Work work})
//   ({int job, TransferableTypedData pcm})
//   ({int job, bool drop})

/// An answer of a job; without text it was the last.
typedef _Answer = ({int job, String? text, bool failed});

/// The isolate, seen from outside.
class _Worker {
  _Worker(String library) {
    _answers.listen((message) {
      if (message is SendPort) return _port.complete(message);
      // An error the isolate did not catch, or its end (also one it never
      // began: no library, no memory).
      if (message is! _Answer) return _lost();
      final job = _jobs[message.job];
      if (message.text case final text?) return job?._answers.add(text);
      if (message.failed) {
        job?._answers.addError(const SpeechEngineException());
      }
      unawaited(_jobs.remove(message.job)?._answers.close());
    });
    Isolate.spawn(
      _work,
      (library: library, answers: _answers.sendPort),
      onError: _answers.sendPort,
      onExit: _answers.sendPort,
      debugName: 'speech',
    ).ignore();
  }

  final _answers = ReceivePort();
  final _port = Completer<SendPort>();
  final _ended = Completer<void>();
  final _jobs = <int, _Job>{};
  int _next = 0;

  /// It ended by itself: the next work needs a new one.
  bool get dead => _ended.isCompleted;

  _Job start(_Work work) {
    final job = _Job(this, _next++);
    _jobs[job._id] = job;
    send((job: job._id, work: work));
    return job;
  }

  void send(Object message) =>
      unawaited(_port.future.then((port) => port.send(message)));

  /// Lets go of the memory and ends.
  Future<void> close() {
    send(const _Close());
    return _ended.future;
  }

  void _lost() {
    if (dead) return;
    _ended.complete();
    _answers.close();
    for (final job in _jobs.values) {
      job._answers.addError(const SpeechEngineException());
      unawaited(job._answers.close());
    }
    _jobs.clear();
  }
}

class _Job {
  _Job(this._worker, this._id);
  final _Worker _worker;
  final int _id;
  final _answers = StreamController<String>();

  Stream<String> get answers => _answers.stream;

  void hear(TransferableTypedData pcm) => _worker.send((job: _id, pcm: pcm));

  /// Nothing more is said: the last words, please.
  void end() => _worker.send((job: _id, drop: false));

  /// Nobody wants the answers any more.
  void stop() => _worker.send((job: _id, drop: true));
}

class _Close {
  const _Close();
}

// ---- Inside the isolate --------------------------------------------------

Future<void> _work(({String library, SendPort answers}) start) async {
  final orders = ReceivePort();
  final native = _Native(DynamicLibrary.open(start.library));
  final ended = <int>{};
  ({int job, Pointer<Void> live})? live;

  void answer(int job, String? text, {bool failed = false}) =>
      start.answers.send((job: job, text: text, failed: failed));

  Future<void> begin(int job, _Work work) async {
    switch (work) {
      case _Listen():
        native.listen(work, (json) => answer(job, json));
      case _Write():
        final file = native.newFile(work);
        try {
          while (!ended.contains(job)) {
            final json = native.next(file);
            if (json.isEmpty) break;
            answer(job, json);
            // Hears a stop between two pieces.
            await Future<void>.delayed(Duration.zero);
          }
        } finally {
          native.freeFile(file);
        }
      case _Follow():
        live = (job: job, live: native.newLive(work));
        return; // goes on with what is heard
    }
    ended.remove(job);
    answer(job, null);
  }

  void endLive(int job, {required bool drop}) {
    final session = live!.live;
    live = null;
    try {
      if (!drop) answer(job, native.finishLive(session));
    } finally {
      native.freeLive(session);
    }
    answer(job, null);
  }

  orders.listen((message) async {
    switch (message) {
      case (job: final int job, work: final _Work work):
        try {
          await begin(job, work);
        } on Object {
          answer(job, null, failed: true);
        }
      case (job: final int job, pcm: final TransferableTypedData pcm):
        if (live?.job != job) return;
        final sound = pcm.materialize().asFloat32List();
        if (native.hear(live!.live, sound) case final json?) answer(job, json);
      case (job: final int job, drop: final bool drop):
        if (live?.job == job) {
          endLive(job, drop: drop);
        } else {
          ended.add(job);
        }
      case _Close():
        orders.close();
        if (live case final session?) native.freeLive(session.live);
        native.close();
    }
  });
  start.answers.send(orders.sendPort);
}

typedef _Open2 = Pointer<Void> Function(Pointer<Utf8>, Pointer<Utf8>);
typedef _Sound = Pointer<Utf8> Function(Pointer<Void>, Pointer<Float>, int);
typedef _SoundC = Pointer<Utf8> Function(Pointer<Void>, Pointer<Float>, Size);
typedef _Said = Pointer<Utf8> Function(Pointer<Void>);
typedef _Free = void Function(Pointer<Void>);
typedef _FreeC = Void Function(Pointer<Void>);

/// The functions of `app/rust_asr/src/lib.rs`, and the models that are open.
class _Native {
  _Native(DynamicLibrary lib)
    : _openHelpers = lib.lookupFunction<_Open2, _Open2>('dz_asr_helpers_open'),
      _listen = lib.lookupFunction<_SoundC, _Sound>('dz_asr_listen'),
      _closeHelpers = lib.lookupFunction<_FreeC, _Free>('dz_asr_helpers_close'),
      _openModel = lib
          .lookupFunction<
            Pointer<Void> Function(
              Pointer<Utf8>,
              Pointer<Utf8>,
              Pointer<Utf8>,
              Uint32,
            ),
            Pointer<Void> Function(
              Pointer<Utf8>,
              Pointer<Utf8>,
              Pointer<Utf8>,
              int,
            )
          >('dz_asr_model_open'),
      _closeModel = lib.lookupFunction<_FreeC, _Free>('dz_asr_model_close'),
      _newFile = lib
          .lookupFunction<
            Pointer<Void> Function(
              Pointer<Void>,
              Pointer<Float>,
              Size,
              Pointer<Utf8>,
            ),
            Pointer<Void> Function(
              Pointer<Void>,
              Pointer<Float>,
              int,
              Pointer<Utf8>,
            )
          >('dz_asr_file_new'),
      _next = lib.lookupFunction<_Said, _Said>('dz_asr_file_next'),
      freeFile = lib.lookupFunction<_FreeC, _Free>('dz_asr_file_free'),
      _newLive = lib
          .lookupFunction<
            Pointer<Void> Function(Pointer<Void>, Pointer<Utf8>),
            Pointer<Void> Function(Pointer<Void>, Pointer<Utf8>)
          >('dz_asr_live_new'),
      _push = lib.lookupFunction<_SoundC, _Sound>('dz_asr_live_push'),
      _finish = lib.lookupFunction<_Said, _Said>('dz_asr_live_finish'),
      freeLive = lib.lookupFunction<_FreeC, _Free>('dz_asr_live_free');

  final _Open2 _openHelpers;
  final _Sound _listen;
  final _Free _closeHelpers;
  final Pointer<Void> Function(Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>, int)
  _openModel;
  final _Free _closeModel;
  final Pointer<Void> Function(
    Pointer<Void>,
    Pointer<Float>,
    int,
    Pointer<Utf8>,
  )
  _newFile;
  final _Said _next;
  final _Free freeFile;
  final Pointer<Void> Function(Pointer<Void>, Pointer<Utf8>) _newLive;
  final _Sound _push;
  final _Said _finish;
  final _Free freeLive;

  Pointer<Void> _helpers = nullptr;
  Pointer<Void> _model = nullptr;

  /// Which pack [_model] is.
  String _asr = '';

  static Pointer<Void> _made(Pointer<Void> object) =>
      object == nullptr ? throw const SpeechEngineException() : object;

  static String? _text(Pointer<Utf8> json) =>
      json == nullptr ? null : json.toDartString();

  static T _withSound<T>(
    Float32List pcm,
    T Function(Pointer<Float> at, int n) use,
  ) {
    final at = malloc<Float>(pcm.isEmpty ? 1 : pcm.length);
    try {
      at.asTypedList(pcm.length).setAll(0, pcm);
      return use(at, pcm.length);
    } finally {
      malloc.free(at);
    }
  }

  void listen(_Listen work, void Function(String json) answer) =>
      using((arena) {
        if (_helpers == nullptr) {
          _helpers = _made(
            _openHelpers(
              work.vad.toNativeUtf8(allocator: arena),
              work.lid.toNativeUtf8(allocator: arena),
            ),
          );
        }
        final json = _withSound(
          work.pcm.materialize().asFloat32List(),
          (at, n) => _text(_listen(_helpers, at, n)),
        );
        if (json == null) throw const SpeechEngineException();
        answer(json);
      });

  /// The model of [paths]; another one is let go of first, so that there is
  /// never more than one in memory.
  Pointer<Void> _open(_Model paths, Arena arena) {
    if (_asr == paths.asr) return _model;
    _closeModel(_model);
    _model = nullptr;
    _asr = '';
    _model = _made(
      _openModel(
        paths.asr.toNativeUtf8(allocator: arena),
        paths.vad.toNativeUtf8(allocator: arena),
        paths.par.toNativeUtf8(allocator: arena),
        kSpeechThreads,
      ),
    );
    _asr = paths.asr;
    return _model;
  }

  Pointer<Void> newFile(_Write work) => using((arena) {
    final model = _open(work.model, arena);
    final language = work.language.toNativeUtf8(allocator: arena);
    return _made(
      _withSound(
        work.pcm.materialize().asFloat32List(),
        (at, n) => _newFile(model, at, n, language),
      ),
    );
  });

  /// The next words; empty at the end.
  String next(Pointer<Void> file) =>
      _text(_next(file)) ?? (throw const SpeechEngineException());

  Pointer<Void> newLive(_Follow work) => using(
    (arena) => _made(
      _newLive(
        _open(work.model, arena),
        work.language.toNativeUtf8(allocator: arena),
      ),
    ),
  );

  String? hear(Pointer<Void> live, Float32List pcm) =>
      _withSound(pcm, (at, n) => _text(_push(live, at, n)));

  String? finishLive(Pointer<Void> live) => _text(_finish(live));

  void close() {
    _closeModel(_model);
    _closeHelpers(_helpers);
  }
}
