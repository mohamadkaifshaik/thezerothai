import 'package:dzeroth/core/speech/speech_languages.dart';
import 'package:dzeroth/core/speech/speech_packs.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every language has a pack, and the twelve Indian ones are there', () {
    final packs = {for (final p in kSpeechPacks) p.id};
    expect(kSpeechLanguages.map((l) => l.packId), everyElement(isIn(packs)));
    expect(
      {for (final l in kSpeechLanguages) l.code},
      containsAll([
        ...['hi', 'bn', 'mr', 'te', 'ta', 'gu'],
        ...['ur', 'kn', 'or', 'ml', 'pa', 'as'],
      ]),
    );
    expect(kSpeechLanguages, hasLength(44));
    expect({for (final l in kSpeechLanguages) l.code}, hasLength(44));
    expect(packs, hasLength(20));
    expect(
      {for (final l in kSpeechLanguages) l.packId},
      packs,
      reason: 'no pack without a language',
    );
  });

  test('a pack is named by a hash of its own, so a new one replaces it', () {
    final all = [...kSpeechPacks, ...kSpeechHelpers];
    expect(
      all.map((p) => p.sha256),
      everyElement(matches(RegExp(r'^[0-9a-f]{64}$'))),
    );
    expect({for (final p in all) p.sha256}, hasLength(23));
    final hindi = speechPackOf(speechLanguageOf('hi')!);
    expect(hindi.key, 'hi-mr-ur-e3e961db');
    expect(hindi.bytes, 31845582);
    expect(kSpeechHelpers.fold(0, (sum, p) => sum + p.bytes), 6529683);
  });

  test('a language tag finds its language, whatever comes after it', () {
    for (final (tag, code) in const [
      ('en-US', 'en'),
      ('en-IN', 'en'),
      ('en_IN', 'en'),
      ('hi-IN', 'hi'),
      ('te-IN', 'te'),
      ('ta-IN', 'ta'),
      ('es-ES', 'es'),
      ('fr-FR', 'fr'),
      ('pt-BR', 'pt'),
      ('nb-NO', 'no'),
      ('zh', 'zh-Hans'),
      ('zh-CN', 'zh-Hans'),
      ('zh-TW', 'zh-Hant'),
      ('zh-Hant-HK', 'zh-Hant'),
      ('yue-HK', 'yue'),
    ]) {
      expect(speechLanguageOf(tag)?.code, code, reason: tag);
    }
    for (final tag in const ['ne-NP', 'sw', '', 'x']) {
      expect(speechLanguageOf(tag), isNull, reason: tag);
    }
  });

  test('a language that can be heard but not written has a name', () {
    expect(kUnsupportedSpeech['ne'], 'Nepali');
    expect(kUnsupportedSpeech['sw'], 'Swahili');
    final written = {for (final l in kSpeechLanguages) l.detectorCode};
    expect(kUnsupportedSpeech.keys.toSet().intersection(written), isEmpty);
    // The 79 classes of tinylid: ours, those without a pack, and "other".
    expect(written.length + kUnsupportedSpeech.length + 1, 79);
  });
}
