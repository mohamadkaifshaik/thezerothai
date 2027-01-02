import 'package:dzeroth/core/speech/speech_languages.dart';
import 'package:dzeroth/core/translation/translation_languages.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mlkit_translation/google_mlkit_translation.dart';

void main() {
  test('they are exactly those of ML Kit', () {
    expect(kTranslationLanguages, hasLength(59));
    expect(
      {for (final l in kTranslationLanguages) l.code},
      {for (final l in TranslateLanguage.values) l.bcpCode},
    );
    expect({for (final l in kTranslationLanguages) l.name}, hasLength(59));
  });

  test('a tag of the detector or the device finds its language', () {
    for (final (tag, code) in const [
      ('hi', 'hi'),
      ('en-IN', 'en'),
      ('pt_BR', 'pt'),
      ('zh', 'zh'),
      ('zh-Hans', 'zh'),
      ('zh-Hant', 'zh'),
      ('zh-Hant-HK', 'zh'),
      ('tl', 'tl'),
      ('fil-PH', 'tl'),
      ('no', 'no'),
      ('no-Bokmål', 'no'),
      ('nb-NO', 'no'),
      ('nn', 'no'),
      ('iw', 'he'),
      ('in', 'id'),
    ]) {
      expect(translationLanguageOf(tag)?.code, code, reason: tag);
    }
  });

  test('one it does not have is none, not its neighbour', () {
    for (final tag in const ['yue', 'yue-HK', 'ku-Sorani', 'ne', '', 'x']) {
      expect(translationLanguageOf(tag), isNull, reason: tag);
    }
  });

  test('which of the languages that can be written stay untranslated', () {
    expect(
      {
        for (final l in kSpeechLanguages)
          if (translationLanguageOf(l.code) == null) l.code,
      },
      {'or', 'ml', 'pa', 'as', 'yue', 'lo', 'az', 'am'},
    );
  });

  test('a language has the same name here as where it is heard', () {
    for (final heard in kSpeechLanguages) {
      final language = translationLanguageOf(heard.code);
      if (language == null || language.code == 'zh') continue;
      expect(language.name, heard.name);
      expect(language.ownName, heard.ownName);
      expect(language.rightToLeft, heard.rightToLeft);
    }
    expect(translationLanguageOf('he')!.rightToLeft, isTrue);
  });
}
