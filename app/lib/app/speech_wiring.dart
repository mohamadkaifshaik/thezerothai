import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:http/http.dart' as http;

import '../core/speech/mic_samples.dart';
import '../core/speech/speech_audio.dart';
import '../core/speech/speech_engine.dart';
import '../core/speech/speech_pack_downloader.dart';
import '../core/speech/speech_pack_store_factory_io.dart'
    if (dart.library.js_interop) '../core/speech/speech_pack_store_factory_web.dart';
import '../core/speech/speech_packs.dart';
import '../core/speech/speech_service.dart';
import '../core/speech/spoken_languages.dart';
import '../core/storage/app_database.dart';
import '../core/translation/translation_engine.dart';
import '../core/translation/translation_service.dart';
import '../core/translation/translation_settings.dart';
import '../core/vault/vault_session.dart';
import '../core/vault/vault_status.dart';
import '../features/messages/data/vault_transcript_store.dart';
import '../features/messages/domain/chat_images.dart';
import '../features/messages/domain/chat_transcripts.dart';

/// Where the models are: a folder per revision in a bucket of the project
/// (`infra/terraform/modules/speech-models`), so an older app goes on finding
/// its own.
Uri speechModelsUri(String projectId) => Uri.https(
  'storage.googleapis.com',
  '/$projectId-speech-models/${kSpeechModelsFrom.substring(0, 8)}/',
);

/// Speech to text on this device, for the app's lifetime. Building it loads
/// nothing; the engine starts with its first work.
SpeechService buildSpeech({
  required AppDatabase database,
  required String projectId,
}) {
  final store = createPlatformSpeechPackStore();
  return SpeechService(
    engine: createSpeechEngine(store),
    audio: createSpeechAudio(),
    mic: DeviceMicSamples(),
    store: store,
    downloader: SpeechPackDownloader(
      store: store,
      base: speechModelsUri(projectId),
      client: http.Client(),
    ),
    spoken: SpokenLanguages(
      read: database.readSetting,
      write: database.writeSetting,
      device: () => PlatformDispatcher.instance.locales,
    ),
  );
}

/// The translation of what was written down, for the app's lifetime. Building it
/// asks nothing of ML Kit; a translator opens with the first text of somebody
/// who turned it on.
TranslationService buildTranslation({required AppDatabase database}) {
  TranslationPreferences preferences(String key) => TranslationPreferences(
    key: key,
    read: database.readSetting,
    write: database.writeSetting,
    device: () => PlatformDispatcher.instance.locales,
  );
  return TranslationService(
    createTranslationEngine(),
    preferences(TranslationPreferences.readingKey),
    dictation: preferences(TranslationPreferences.dictationKey),
  );
}

/// The transcripts of voice messages, where there are encrypted chats. Nothing
/// that was said stays in memory once the vault is closed.
ChatTranscripts buildChatTranscripts({
  required SpeechService speech,
  required TranslationService translation,
  required ChatImages images,
  required VaultSession vaultSession,
}) {
  final transcripts = ChatTranscripts(
    speech: speech,
    images: images,
    store: VaultTranscriptStore(vaultSession),
  );
  vaultSession.status.addListener(() {
    if (vaultSession.status.value != VaultStatus.ready) {
      transcripts.clearSession();
      unawaited(translation.close());
    }
  });
  return transcripts;
}
