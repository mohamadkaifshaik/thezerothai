import 'dart:io';

import 'speech_engine.dart';
import 'speech_engine_io.dart';
import 'speech_pack_store.dart';

/// Android has the library. Elsewhere [SpeechEngine.supported] answers false.
SpeechEngine createPlatformSpeechEngine(SpeechPackStore store) =>
    IsolateSpeechEngine(
      store,
      library: Platform.isAndroid ? 'libdz_asr.so' : null,
    );
