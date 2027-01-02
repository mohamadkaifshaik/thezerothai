import 'dart:convert';
import 'dart:typed_data';

import '../../../core/speech/speech_engine.dart';

/// What is said in a voice message or a video of a chat, as it is kept in the
/// vault beside the message (`vault_transcripts`). Made on this device from the
/// opened sound; nobody else has it. Holds text: no `toString`.
class VoiceTranscript {
  const VoiceTranscript({
    required this.languageCode,
    required this.words,
    this.translations = const {},
  });

  /// The `SpeechLanguage.code` it was written in.
  final String languageCode;
  final List<SpeechWord> words;

  /// What it says in other languages, by `TranslationLanguage.code`, the newest
  /// last: a text for each segment of [words]. Made here as well, so that it is
  /// not translated again each time it shows. An older app does not see them.
  final Map<String, List<String>> translations;

  String get text => speechText(words);

  /// How much text is kept, in UTF-16 units: several times what anybody says in
  /// the five minutes a voice message or a video can last. A search block holds
  /// one of these beyond its own limit (`DriftVaultTx`).
  static const maxText = 40000;

  static const _version = 1;

  /// A person reads in one language, or in a few.
  static const _mostTranslations = 3;

  /// This one with [texts] as its translation into [target]. Without it when
  /// they are longer than a transcript may be.
  VoiceTranscript withTranslation(String target, List<String> texts) {
    final length = texts.fold(0, (sum, text) => sum + text.length);
    final all = [
      for (final MapEntry(:key, :value) in translations.entries)
        if (key != target) (key, value),
      if (length <= maxText) (target, texts),
    ];
    final tooMany = all.length - _mostTranslations;
    return VoiceTranscript(
      languageCode: languageCode,
      words: words,
      translations: {
        for (final (key, value) in all.skip(tooMany > 0 ? tooMany : 0))
          key: value,
      },
    );
  }

  /// `{"v":1,"l":"hi","w":[["…",0,320,false]],"t":{"en":["…"]}}` with the words
  /// of the first [maxText] of text, and `t` only when there is one.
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
          if (translations.isNotEmpty) 't': translations,
        }),
      ),
    );
  }

  /// Null when [bytes] are damaged or of a later version: it is written down
  /// again then.
  static VoiceTranscript? decode(Uint8List bytes) {
    try {
      final kept = jsonDecode(utf8.decode(bytes));
      if (kept case {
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
          translations: _translationsOf(kept['t']),
        );
      }
    } on Object {
      // Falls through: no transcript.
    }
    return null;
  }

  /// None when they are damaged: they are made again then.
  static Map<String, List<String>> _translationsOf(Object? kept) {
    if (kept is! Map<String, dynamic>) return const {};
    final out = <String, List<String>>{};
    for (final MapEntry(:key, :value) in kept.entries) {
      if (value is! List || value.any((text) => text is! String)) {
        return const {};
      }
      out[key] = value.cast<String>();
    }
    return out;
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
