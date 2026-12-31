import 'speech_pack_store.dart';
import 'speech_pack_store_web.dart';

SpeechPackStore createPlatformSpeechPackStore() =>
    PrivateFilesSpeechPackStore();
