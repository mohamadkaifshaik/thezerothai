import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' show Locale;

import 'package:dzeroth/core/speech/mic_samples.dart';
import 'package:dzeroth/core/speech/speech_audio.dart';
import 'package:dzeroth/core/speech/speech_engine.dart';
import 'package:dzeroth/core/speech/speech_flow.dart';
import 'package:dzeroth/core/speech/speech_languages.dart';
import 'package:dzeroth/core/speech/speech_pack_downloader.dart';
import 'package:dzeroth/core/speech/speech_pack_store.dart';
import 'package:dzeroth/core/speech/speech_packs.dart';
import 'package:dzeroth/core/speech/speech_service.dart';
import 'package:dzeroth/core/speech/spoken_languages.dart';

/// [text] as words, one every 500 ms.
List<SpeechWord> wordsOf(String text) => [
  for (final (i, word) in text.split(' ').indexed)
    (text: word, startMs: i * 500, endMs: i * 500 + 400, join: false),
];

/// An engine that hears what it is told to.
class FakeSpeechEngine implements SpeechEngine {
  bool isSupported = true;

  /// It cannot be found out now: no connection to the engine's file.
  bool unclear = false;

  /// What [listen] answers.
  SpeechHeard heard = (
    speechMs: 4000,
    guesses: [(detectorCode: 'hi', confidence: 0.95)],
  );

  /// What [transcribe] writes.
  String says = 'नमस्ते आशा';

  /// Set: [transcribe] gives its first word and waits for this.
  Completer<void>? hold;
  bool fails = false;

  /// [transcribe] fails after its first word.
  bool breaks = false;

  final listened = <Float32List>[];
  final transcribed = <SpeechLanguage>[];
  int stopped = 0;
  int released = 0;

  @override
  Future<bool> supported() async =>
      unclear ? throw const SpeechEngineException() : isSupported;

  @override
  bool canFollow = true;

  @override
  Future<SpeechHeard> listen(Float32List pcm) async {
    listened.add(pcm);
    return heard;
  }

  @override
  Stream<SpeechProgress> transcribe(
    Float32List pcm,
    SpeechLanguage language,
  ) async* {
    transcribed.add(language);
    if (fails) throw const SpeechEngineException();
    final words = says.isEmpty ? <SpeechWord>[] : wordsOf(says);
    var finished = false;
    try {
      yield (done: 0.4, words: words.take(1).toList());
      await hold?.future;
      if (breaks) throw const SpeechEngineException();
      yield (done: 1, words: words);
      finished = true;
    } finally {
      if (!finished) stopped++;
    }
  }

  /// What is heard live; add to it.
  StreamController<SpeechLive>? live;
  final followed = <SpeechLanguage>[];

  @override
  Stream<SpeechLive> follow(Stream<Float32List> mic, SpeechLanguage language) {
    followed.add(language);
    final out = live = StreamController<SpeechLive>();
    final hearing = mic.listen(
      (_) {},
      onDone: () {
        if (!out.isClosed) unawaited(out.close());
      },
    );
    // Not its future: that one ends outside the clock of a widget test.
    out.onCancel = () {
      unawaited(hearing.cancel());
    };
    return out.stream;
  }

  @override
  Future<void> release() async => released++;
}

class FakeSpeechAudio implements SpeechAudio {
  bool fails = false;
  int decoded = 0;

  /// What [ofSource] was asked for: the source, from where, how much.
  final sources = <(String, Duration, Duration)>[];

  Float32List _sound() {
    if (fails) throw const SpeechAudioException();
    decoded++;
    return Float32List(16000);
  }

  @override
  Future<Float32List> ofBytes(Uint8List sound, String mimeType) async =>
      _sound();

  @override
  Future<Float32List> ofSource(
    String source, {
    required Duration start,
    required Duration length,
    Future<void>? cancelled,
  }) async {
    sources.add((source, start, length));
    return _sound();
  }
}

/// A microphone that is only switched on and off.
class FakeMicSamples implements MicSamples {
  MicStart answer = MicStart.listening;

  /// [start] waits for it.
  Completer<void>? asking;
  int started = 0;
  StreamController<Float32List>? sound;
  bool get on => sound != null;

  @override
  Future<(MicStart, Stream<Float32List>)> start() async {
    await asking?.future;
    if (answer != MicStart.listening) {
      return (answer, const Stream<Float32List>.empty());
    }
    started++;
    sound = StreamController<Float32List>();
    return (answer, sound!.stream);
  }

  @override
  Future<void> stop() async {
    final sound = this.sound;
    this.sound = null;
    if (sound != null) unawaited(sound.close());
  }
}

/// Packs that are only names.
class FakeSpeechPacks implements SpeechPackStore, SpeechPackDownloader {
  /// [here]: what is on the device already.
  FakeSpeechPacks({Iterable<SpeechPack> here = const []}) {
    for (final pack in here) {
      kept[pack.key] = pack.bytes;
    }
  }

  final kept = <String, int>{};
  final asked = <String>[];
  final stopped = <String>[];

  /// Set: a download stays half-way until this is done.
  Completer<void>? hold;
  SpeechPackProblem? problem;

  @override
  Future<Map<String, int>> installed() async => {...kept};

  @override
  Future<String?> locate(SpeechPack pack) async =>
      kept.containsKey(pack.key) ? pack.key : null;

  @override
  Future<void> delete(String key) async => kept.remove(key);

  @override
  Future<void> write(SpeechPack pack, Stream<List<int>> gzipped) =>
      throw UnimplementedError();

  @override
  bool running(SpeechPack pack) => false;

  @override
  Stream<double> install(SpeechPack pack) async* {
    asked.add(pack.id);
    yield 0.5;
    await hold?.future;
    if (stopped.contains(pack.id)) {
      throw const SpeechPackException(SpeechPackProblem.stopped);
    }
    if (problem case final problem?) throw SpeechPackException(problem);
    kept[pack.key] = pack.bytes;
    yield 1;
  }

  @override
  void stop(SpeechPack pack) {
    stopped.add(pack.id);
    if (hold case final hold? when !hold.isCompleted) hold.complete();
  }
}

/// Everything of a recording's surroundings, in memory.
class FakeSpeechMemory implements SpeechMemory {
  SpeechLanguage? kept;

  /// False: the message is gone when the words arrive.
  bool stillThere = true;
  final said = <(SpeechLanguage, String)>[];

  @override
  Future<SpeechLanguage?> language() async => kept;

  @override
  Future<void> setLanguage(SpeechLanguage language) async => kept = language;

  @override
  Future<bool> keep(SpeechLanguage language, List<SpeechWord> words) async {
    if (stillThere) said.add((language, speechText(words)));
    return stillThere;
  }
}

/// The languages of [codes] on the device, helpers included.
List<SpeechPack> packsFor(List<String> codes) => [
  ...kSpeechHelpers,
  for (final code in codes) speechPackOf(speechLanguageOf(code)!),
];

/// A [SpeechService] of fakes. [spoken]: the languages of the device.
class FakeSpeech {
  FakeSpeech({
    Iterable<SpeechPack> here = const [],
    List<Locale> spoken = const [Locale('en'), Locale('hi')],
  }) : packs = FakeSpeechPacks(here: here) {
    service = SpeechService(
      engine: engine,
      audio: audio,
      mic: mic,
      store: packs,
      downloader: packs,
      spoken: SpokenLanguages(
        read: (key) async => settings[key],
        write: (key, value) async => settings[key] = value,
        device: () => spoken,
      ),
    );
  }

  final engine = FakeSpeechEngine();
  final audio = FakeSpeechAudio();
  final mic = FakeMicSamples();
  final FakeSpeechPacks packs;
  final settings = <String, String>{};
  late final SpeechService service;
}
