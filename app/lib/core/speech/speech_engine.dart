import 'dart:typed_data';

import 'speech_choice.dart';
import 'speech_engine_factory_io.dart'
    if (dart.library.js_interop) 'speech_engine_factory_web.dart'
    as impl;
import 'speech_languages.dart';
import 'speech_pack_store.dart';

/// A word as it was said. [join]: written without a space before it, like a
/// Chinese character or a line break.
typedef SpeechWord = ({String text, int startMs, int endMs, bool join});

/// What a recording has in it: how much speech, and in which languages it may
/// be, the likeliest first. None without speech.
typedef SpeechHeard = ({int speechMs, List<SpeechGuess> guesses});

/// How far a recording is written down, 0 to 1, and its words so far.
typedef SpeechProgress = ({double done, List<SpeechWord> words});

/// Speech as it is said: the words [finished] since the last answer, which
/// never change again, and the text still [open], which replaces the last one.
typedef SpeechLive = ({List<SpeechWord> finished, String open});

/// Turns speech into text on this device. Nothing it hears or writes is sent,
/// stored or logged.
///
/// Sound is always mono at [kSpeechSampleRate], from -1 to 1. One thing runs at
/// a time; what is asked meanwhile waits for its turn. After a while without
/// work it lets go of its memory (about 100 MB) by itself.
abstract interface class SpeechEngine {
  /// Whether this device can do it at all. False where the library is missing
  /// (iOS, a build without the engine) and in a browser that lacks what it needs;
  /// no speech UI shows then. Fails when it cannot be found out now.
  Future<bool> supported();

  /// Finds speech and its language. Needs the helper packs only, so a recording
  /// of music costs nobody a download.
  Future<SpeechHeard> listen(Float32List pcm);

  /// Writes a recording down in [language], whose pack must be here. The last
  /// answer has all the words. Cancelling the subscription stops it.
  Stream<SpeechProgress> transcribe(Float32List pcm, SpeechLanguage language);

  /// Whether [follow] keeps up with a person here.
  bool get canFollow;

  /// Writes down what [mic] hears while it is said. Ends after [mic] ends, with
  /// the last words. Cancelling the subscription drops them.
  Stream<SpeechLive> follow(Stream<Float32List> mic, SpeechLanguage language);

  /// Stops everything and lets go of the memory. It can be used again.
  Future<void> release();
}

const kSpeechSampleRate = 16000;

/// The engine could not do it. Says no more, and never what was heard.
class SpeechEngineException implements Exception {
  const SpeechEngineException();

  @override
  String toString() => 'SpeechEngineException';
}

/// The engine of this platform, with the packs of [store].
SpeechEngine createSpeechEngine(SpeechPackStore store) =>
    impl.createPlatformSpeechEngine(store);

/// [words] as one text.
String speechText(Iterable<SpeechWord> words) => placedWords(words).text;

/// [words] as one text, and where in it each of them starts.
({String text, List<int> starts}) placedWords(Iterable<SpeechWord> words) {
  final out = StringBuffer();
  final starts = <int>[];
  var last = '';
  for (final word in words) {
    if (!word.join && last.isNotEmpty && !last.endsWith('\n')) out.write(' ');
    starts.add(out.length);
    out.write(word.text);
    if (word.text.isNotEmpty) last = word.text;
  }
  return (text: out.toString(), starts: starts);
}
