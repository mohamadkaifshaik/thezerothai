import 'dart:convert';
import 'dart:typed_data';

import '../../../core/speech/speech_engine.dart';

/// What is said in a voice message or a video of a chat, as it is kept in the
/// vault beside the message (`vault_transcripts`). Made on this device from the
/// opened sound; nobody else has it. Holds text: no `toString`.
class VoiceTranscript {
  const VoiceTranscript({required this.languageCode, required this.words});

  /// The `SpeechLanguage.code` it was written in.
  final String languageCode;
  final List<SpeechWord> words;

  String get text => speechText(words);

  /// How much text is kept, in UTF-16 units: several times what anybody says in
  /// the five minutes a voice message or a video can last. A search block holds
  /// one of these beyond its own limit (`DriftVaultTx`).
  static const maxText = 40000;

  static const _version = 1;

  /// `{"v":1,"l":"hi","w":[["…",0,320,false]]}` with the words of the first
  /// [maxText] of text.
  Uint8List encode() {
    var length = 0;
    return Uint8List.fromList(
      utf8.encode(
        jsonEncode({
          'v': _version,
          'l': languageCode,
          'w': [
            for (final w in words.takeWhile(
              (w) => (length += w.text.length + 1) <= maxText,
            ))
              [w.text, w.startMs, w.endMs, w.join],
          ],
        }),
      ),
    );
  }

  /// Null when [bytes] are damaged or of a later version: it is written down
  /// again then.
  static VoiceTranscript? decode(Uint8List bytes) {
    try {
      if (jsonDecode(utf8.decode(bytes)) case {
        'v': _version,
        'l': final String language,
        'w': final List<dynamic> words,
      }) {
        return VoiceTranscript(
          languageCode: language,
          words: [
            for (final w in words.cast<List<dynamic>>())
              (
                text: w[0] as String,
                startMs: w[1] as int,
                endMs: w[2] as int,
                join: w[3] as bool,
              ),
          ],
        );
      }
    } on Object {
      // Falls through: no transcript.
    }
    return null;
  }
}

/// The text of a message that contains [needle] (lower-cased): what was
/// [typed], or else what was said in it. Null when neither does.
String? textWith(
  String needle, {
  required String typed,
  required Uint8List? transcript,
}) {
  if (typed.toLowerCase().contains(needle)) return typed;
  final said = transcript == null
      ? null
      : VoiceTranscript.decode(transcript)?.text;
  return said != null && said.toLowerCase().contains(needle) ? said : null;
}
