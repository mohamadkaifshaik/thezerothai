import 'package:dzeroth/core/speech/speech_languages.dart';
import 'package:dzeroth/features/messages/domain/chat_images.dart';
import 'package:dzeroth/features/messages/domain/transcript_store.dart';
import 'package:dzeroth/features/messages/domain/voice_transcript.dart';

/// The transcripts of a vault, in memory.
class FakeTranscriptStore implements TranscriptStore {
  final kept = <(ChatScope, String), VoiceTranscript>{};
  final languages = <ChatScope, SpeechLanguage>{};

  /// Messages that are gone: nothing is kept for them.
  final gone = <String>{};

  @override
  Future<VoiceTranscript?> read(ChatScope scope, String messageId) async =>
      kept[(scope, messageId)];

  @override
  Future<bool> keep(
    ChatScope scope,
    String messageId,
    VoiceTranscript transcript,
  ) async {
    if (gone.contains(messageId)) return false;
    kept[(scope, messageId)] = transcript;
    return true;
  }

  @override
  Future<SpeechLanguage?> chatLanguage(ChatScope scope) async =>
      languages[scope];

  @override
  Future<void> setChatLanguage(ChatScope scope, SpeechLanguage language) async {
    languages[scope] = language;
  }
}
