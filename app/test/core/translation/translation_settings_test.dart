import 'dart:ui' show Locale;

import 'package:dzeroth/core/translation/translation_languages.dart';
import 'package:dzeroth/core/translation/translation_settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final kept = <String, String>{};
  setUp(kept.clear);

  TranslationPreferences open([List<Locale> device = const [Locale('hi')]]) =>
      TranslationPreferences(
        read: (key) async => kept[key],
        write: (key, value) async => kept[key] = value,
        device: () => device,
      );

  test('off at first, for the language of the device', () async {
    final settings = open(const [Locale('ml', 'IN'), Locale('hi', 'IN')]);
    await settings.load();
    expect(settings.value.mode, SpeechMode.sttOnly);
    expect(settings.value.isTranslationEnabled, isFalse);
    expect(settings.value.showSourceText, isTrue);
    expect(settings.value.targetLanguage.code, 'hi', reason: 'no Malayalam');
    expect(open(const [Locale('ml')]).value.targetLanguage.code, 'en');
  });

  test('the three modes are two flags', () {
    final settings = open().value;
    for (final (mode, on, source) in const [
      (SpeechMode.sttOnly, false, true),
      (SpeechMode.dual, true, true),
      (SpeechMode.translationOnly, true, false),
    ]) {
      final now = settings.copyWith(mode: mode, noticeAccepted: true);
      expect(now.mode, mode);
      expect((now.isTranslationEnabled, now.showSourceText), (on, source));
    }
  });

  test('a choice is kept for the next start', () async {
    final settings = open();
    await settings.load();
    await settings.change(
      settings.value.copyWith(
        mode: SpeechMode.translationOnly,
        targetLanguage: translationLanguageOf('ta'),
        noticeAccepted: true,
      ),
    );
    final next = open();
    await next.load();
    expect(next.value.mode, SpeechMode.translationOnly);
    expect(next.value.targetLanguage.code, 'ta');
    expect(next.value.noticeAccepted, isTrue);
  });

  test('it is never on before the person was told what Google gets', () async {
    final settings = open();
    await settings.change(settings.value.copyWith(mode: SpeechMode.dual));
    expect(settings.value.mode, SpeechMode.sttOnly);
    kept[TranslationPreferences.readingKey] =
        '{"on":true,"source":true,"target":"en","notice":0}';
    final next = open();
    await next.load();
    expect(next.value.mode, SpeechMode.sttOnly);
  });

  test('a choice made while it loads is not lost', () async {
    kept[TranslationPreferences.readingKey] =
        '{"on":false,"source":true,"target":"en","notice":1}';
    final settings = open();
    final loading = settings.load();
    await settings.change(
      settings.value.copyWith(mode: SpeechMode.dual, noticeAccepted: true),
    );
    await loading;
    expect(settings.value.mode, SpeechMode.dual);
  });

  test('what cannot be read or kept is the start again, without an '
      'error', () async {
    for (final text in ['', 'no json', '[]', '{"on":1}', '{"target":"xx"}']) {
      kept[TranslationPreferences.readingKey] = text;
      final settings = open();
      await settings.load();
      expect(settings.value.mode, SpeechMode.sttOnly, reason: text);
      expect(settings.value.targetLanguage.code, 'hi', reason: text);
    }
    final broken = TranslationPreferences(
      read: (_) async => throw StateError('disk'),
      write: (_, _) async => throw StateError('disk'),
      device: () => const [],
    );
    await broken.load();
    await broken.change(
      broken.value.copyWith(mode: SpeechMode.dual, noticeAccepted: true),
    );
    expect(broken.value.mode, SpeechMode.dual, reason: 'for this session');
  });

  group('for dictation', () {
    TranslationPreferences speaking(List<Locale> device) =>
        TranslationPreferences(
          key: TranslationPreferences.dictationKey,
          read: (key) async => kept[key],
          write: (key, value) async => kept[key] = value,
          device: () => device,
        );

    test('a person speaks their language and wants another one', () {
      for (final (device, target) in const [
        ([Locale('hi', 'IN'), Locale('en')], 'en'),
        ([Locale('ml')], 'en'),
        ([Locale('en', 'IN'), Locale('hi', 'IN')], 'hi'),
        ([Locale('en', 'IN'), Locale('pa'), Locale('ta')], 'ta'),
        ([Locale('en')], 'en'),
        (<Locale>[], 'en'),
      ]) {
        expect(
          speaking(device).value.targetLanguage.code,
          target,
          reason: '$device',
        );
      }
    });

    test('is kept apart from reading', () async {
      final reading = open();
      final dictation = speaking(const [Locale('hi')]);
      await dictation.change(
        dictation.value.copyWith(mode: SpeechMode.dual, noticeAccepted: true),
      );
      await reading.load();
      expect(reading.value.mode, SpeechMode.sttOnly);
      final next = speaking(const [Locale('hi')]);
      await next.load();
      expect(next.value.mode, SpeechMode.dual);
    });
  });
}
