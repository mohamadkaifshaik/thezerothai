import '../../../core/speech/dictation.dart' show DictationProblem;
import '../../../core/speech/speech_flow.dart';
import '../../../core/speech/speech_languages.dart';

/// What the app says while it turns speech into text, wherever that is.
abstract final class SpeechCopy {
  static const transcribe = 'Transcribe';
  static const cancel = 'Cancel';
  static const download = 'Download';
  static const retry = 'Try again';
  static const change = 'Change';
  static const more = 'More';
  static const another = 'Another language';

  static const asks = 'Which language is this?';
  static const nothing = 'No speech found.';
  static const onMobileData = "You're on mobile data.";

  static const setupTitle = 'Turn speech into text';
  static const setupNote =
      'This device writes down what is said. The sound and the text stay on '
      'it, and after one download it works offline.';
  static const setupLanguage = 'Which language do you hear most?';
  static const languages = 'Language';
  static const findLanguage = 'Find a language';

  static const unclear =
      "Couldn't get ready. Check your connection and try again.";

  static const dictate = 'Speak to type';
  static const stopDictating = 'Stop listening';
  static const micDenied =
      "DZEROTH can't use the microphone. Allow it in your device's settings.";
  static const micUnavailable = "Couldn't use the microphone. Try again.";

  static String listening(SpeechLanguage language) =>
      'Listening in ${language.name}';

  static String dictation(DictationProblem problem) => switch (problem) {
    DictationProblem.denied => micDenied,
    DictationProblem.unavailable => micUnavailable,
    DictationProblem.failed => "Couldn't go on listening. Try again.",
  };

  static String working(double done) => switch ((done * 100).floor()) {
    0 => 'Transcribing\u2026',
    final percent => 'Transcribing\u2026 $percent%',
  };

  static String downloading(SpeechLanguage language, double done) =>
      'Downloading ${language.name}\u2026 ${(done * 100).floor()}%';

  static String needs(SpeechLanguage language, int bytes) =>
      '${language.name} needs a ${size(bytes)} download.';

  static String downloadSize(int bytes) => 'Download ${size(bytes)}';

  static String cannot(String name) => "$name isn't supported yet.";

  static String failed(SpeechFailure problem) => switch (problem) {
    SpeechFailure.offline =>
      "Couldn't download it. Check your connection and try again.",
    SpeechFailure.noSpace => 'Not enough space on this device.',
    SpeechFailure.other => "Couldn't transcribe it. Try again.",
  };

  /// Megabytes as shops count them, never "0 MB".
  static String size(int bytes) {
    final megabytes = (bytes / 1000000).round();
    return '${megabytes < 1 ? 1 : megabytes} MB';
  }
}
