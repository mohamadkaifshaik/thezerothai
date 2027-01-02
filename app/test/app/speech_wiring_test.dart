import 'dart:io';

import 'package:dzeroth/app/speech_wiring.dart';
import 'package:dzeroth/core/session/session_end.dart';
import 'package:dzeroth/core/speech/speech_packs.dart';
import 'package:dzeroth/core/translation/translation_languages.dart';
import 'package:dzeroth/core/translation/translation_settings.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes/fake_chat_media.dart';
import '../support/fakes/fake_speech.dart';
import '../support/fakes/fake_translation.dart';
import '../support/rigs/vault_session_rig.dart';

void main() {
  test('the models come from the bucket that Terraform makes and the script '
      'fills', () {
    final uri = speechModelsUri('dzeroth-dev');
    expect(
      '$uri',
      'https://storage.googleapis.com/dzeroth-dev-speech-models/0b8ad96c/',
    );
    expect(
      '${uri.resolve(kSpeechFinder.file)}',
      endsWith('/0b8ad96c/silero_vad.onnx.gz'),
    );
    final bucket = File('../infra/terraform/modules/speech-models/main.tf')
        .readAsStringSync();
    expect(bucket, contains(r'"${var.project_id}-speech-models"'));
    final script = File('../scripts/asr/publish-models.sh').readAsStringSync();
    expect(script, contains(r'gs://$1/${revision:0:8}'));
  });

  test('with the vault the translator closes as well', () async {
    final (session, _) = await openVaultSession();
    final speech = FakeSpeech();
    final fake = FakeTranslation(here: ['hi', 'en'], mode: SpeechMode.dual);
    buildChatTranscripts(
      speech: speech.service,
      translation: fake.service,
      images: FakeChatMedia().images,
      vaultSession: session,
    );
    await fake.service.translate(
      'एक',
      from: translationLanguageOf('hi')!,
      to: translationLanguageOf('en')!,
      wanted: () => true,
    );
    expect(fake.engine.open, hasLength(1));
    await session.onSessionEnded('alice-uid', SessionEnd.sessionLost);
    await pumpEventQueue();
    expect(fake.engine.open, isEmpty);
    expect(speech.engine.released, 1);
  });
}
