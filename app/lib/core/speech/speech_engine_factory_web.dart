import 'speech_engine.dart';
import 'speech_engine_web.dart';
import 'speech_pack_store.dart';

SpeechEngine createPlatformSpeechEngine(SpeechPackStore store) =>
    WorkerSpeechEngine(store);
