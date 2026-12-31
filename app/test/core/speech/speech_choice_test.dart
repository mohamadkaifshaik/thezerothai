import 'package:dzeroth/core/speech/speech_choice.dart';
import 'package:dzeroth/core/speech/speech_languages.dart';
import 'package:flutter_test/flutter_test.dart';

SpeechLanguage _l(String code) => speechLanguageOf(code)!;

void main() {
  // What the detector really said about a Punjabi clip.
  const unsure = [
    (detectorCode: 'hi', confidence: 0.42),
    (detectorCode: 'pa', confidence: 0.26),
  ];

  String? used(SpeechChoice c) => c is UseLanguage ? c.language.code : null;

  test('an unsure guess never picks a language by itself', () {
    final choice = chooseSpeechLanguage(
      guesses: unsure,
      chatLanguage: null,
      spoken: [_l('en'), _l('pa')],
    );
    expect((choice as AskLanguage).suggestions.map((l) => l.code), [
      'en',
      'pa',
      'hi',
    ]);
  });

  test('an unsure guess gives way to the language of the chat', () {
    expect(
      used(
        chooseSpeechLanguage(
          guesses: unsure,
          chatLanguage: _l('pa'),
          spoken: [_l('en'), _l('hi')],
        ),
      ),
      'pa',
    );
  });

  test('who hears one language only is not asked', () {
    expect(
      used(
        chooseSpeechLanguage(
          guesses: unsure,
          chatLanguage: null,
          spoken: [_l('pa')],
        ),
      ),
      'pa',
    );
  });

  test('a sure guess wins over the language of the chat', () {
    expect(
      used(
        chooseSpeechLanguage(
          guesses: const [(detectorCode: 'hi', confidence: 0.93)],
          chatLanguage: _l('pa'),
          spoken: [_l('pa')],
        ),
      ),
      'hi',
    );
  });

  test('a language with no pack is named, not guessed', () {
    final choice = chooseSpeechLanguage(
      guesses: const [(detectorCode: 'ne', confidence: 0.9)],
      chatLanguage: _l('hi'),
      spoken: [_l('hi')],
    );
    expect((choice as LanguageUnsupported).name, 'Nepali');
  });

  test('"other" is no answer, and nothing heard asks', () {
    for (final guesses in const [
      [(detectorCode: 'other', confidence: 0.9)],
      <SpeechGuess>[],
    ]) {
      final choice = chooseSpeechLanguage(
        guesses: guesses,
        chatLanguage: null,
        spoken: [_l('hi'), _l('en')],
      );
      expect((choice as AskLanguage).suggestions.map((l) => l.code), [
        'hi',
        'en',
      ]);
    }
  });

  test('at most four languages are suggested, each once', () {
    final choice = chooseSpeechLanguage(
      guesses: const [
        (detectorCode: 'hi', confidence: 0.3),
        (detectorCode: 'ne', confidence: 0.2),
        (detectorCode: 'gu', confidence: 0.2),
        (detectorCode: 'ta', confidence: 0.1),
      ],
      chatLanguage: null,
      spoken: [_l('en'), _l('hi'), _l('te')],
    );
    expect((choice as AskLanguage).suggestions.map((l) => l.code), [
      'en',
      'hi',
      'te',
      'gu',
    ]);
  });

  test('Chinese is written the way the person reads it', () {
    const guesses = [(detectorCode: 'zh', confidence: 0.95)];
    String? chosen(List<SpeechLanguage> spoken) => used(
      chooseSpeechLanguage(
        guesses: guesses,
        chatLanguage: null,
        spoken: spoken,
      ),
    );
    expect(chosen([_l('en')]), 'zh-Hans');
    expect(chosen([_l('en'), _l('zh-Hant')]), 'zh-Hant');
  });

  test('the one language of a device is taken only when the detector does not '
      'speak against it', () {
    final english = speechLanguageOf('en')!;
    SpeechChoice hears(String code) => chooseSpeechLanguage(
      guesses: [(detectorCode: code, confidence: 0.6)],
      chatLanguage: null,
      spoken: [english],
    );
    expect(hears('en'), isA<UseLanguage>());
    // An English phone gets Punjabi messages too: written as English, they
    // would be nonsense nobody asked for.
    final asked = hears('pa') as AskLanguage;
    expect([for (final l in asked.suggestions) l.code], ['en', 'pa']);
  });
}
