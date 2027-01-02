import '../../../core/speech/speech_languages.dart';
import 'chat_images.dart' show ChatScope;
import 'voice_transcript.dart';

/// Where transcripts are kept, and which language a chat is in. All of it lives
/// and goes with the user's vault. Nothing fails: what cannot be read is not
/// there, what cannot be kept is made again the next time.
abstract interface class TranscriptStore {
  Future<VoiceTranscript?> read(ChatScope scope, String messageId);

  /// Keeps [transcript] with its message. False when it was not kept, because
  /// the message is gone meanwhile: then it must not be shown either.
  Future<bool> keep(
    ChatScope scope,
    String messageId,
    VoiceTranscript transcript,
  );

  /// Keeps [texts], one for each segment, as the translation of the transcript
  /// [of] into [target]. Nothing when other words were written down meanwhile,
  /// or the message is gone.
  Future<void> keepTranslation(
    ChatScope scope,
    String messageId, {
    required VoiceTranscript of,
    required String target,
    required List<String> texts,
  });

  /// The language the person last chose for a recording of this chat.
  Future<SpeechLanguage?> chatLanguage(ChatScope scope);

  Future<void> setChatLanguage(ChatScope scope, SpeechLanguage language);
}
