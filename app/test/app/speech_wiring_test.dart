import 'dart:io';

import 'package:dzeroth/app/speech_wiring.dart';
import 'package:dzeroth/core/speech/speech_packs.dart';
import 'package:flutter_test/flutter_test.dart';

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
}
