import 'dart:convert';

import 'speech_engine.dart';

// The JSON that app/rust_asr answers with, the same on Android and on the web.
// Its shapes are described in app/rust_asr/src/lib.rs.

/// The answer of `dz_asr_listen`.
SpeechHeard heardOf(String json) {
  final answer = jsonDecode(json) as Map<String, dynamic>;
  return (
    speechMs: answer['ms'] as int,
    guesses: [
      for (final guess in (answer['g'] as List).cast<List<dynamic>>())
        (
          detectorCode: guess[0] as String,
          confidence: (guess[1] as num).toDouble(),
        ),
    ],
  );
}

/// The answer of `dz_asr_file_next`: the words of this piece only.
SpeechProgress pieceOf(String json) {
  final answer = jsonDecode(json) as Map<String, dynamic>;
  return (done: (answer['p'] as num).toDouble(), words: _words(answer));
}

/// The answer of `dz_asr_live_push` and `dz_asr_live_finish`.
SpeechLive liveOf(String json) {
  final answer = jsonDecode(json) as Map<String, dynamic>;
  return (finished: _words(answer), open: answer['open'] as String);
}

List<SpeechWord> _words(Map<String, dynamic> answer) => [
  for (final word in (answer['w'] as List).cast<List<dynamic>>())
    (
      text: word[0] as String,
      startMs: word[1] as int,
      endMs: word[2] as int,
      join: word[3] as bool,
    ),
];
