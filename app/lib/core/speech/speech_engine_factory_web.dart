import 'dart:typed_data';

import 'speech_engine.dart';
import 'speech_languages.dart';
import 'speech_pack_store.dart';

/// The browser's engine comes with the web release.
SpeechEngine createPlatformSpeechEngine(SpeechPackStore store) =>
    const _NoEngine();

class _NoEngine implements SpeechEngine {
  const _NoEngine();

  @override
  Future<bool> supported() async => false;

  @override
  bool get canFollow => false;

  @override
  Future<SpeechHeard> listen(Float32List pcm) =>
      throw const SpeechEngineException();

  @override
  Stream<SpeechProgress> transcribe(Float32List pcm, SpeechLanguage language) =>
      Stream.error(const SpeechEngineException());

  @override
  Stream<SpeechLive> follow(Stream<Float32List> mic, SpeechLanguage language) =>
      Stream.error(const SpeechEngineException());

  @override
  Future<void> release() async {}
}
