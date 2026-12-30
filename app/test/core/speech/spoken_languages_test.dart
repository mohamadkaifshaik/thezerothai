import 'dart:ui' show Locale;

import 'package:dzeroth/core/speech/speech_languages.dart';
import 'package:dzeroth/core/speech/spoken_languages.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final kept = <String, String>{};
  setUp(kept.clear);

  SpokenLanguages spoken(List<Locale> device) => SpokenLanguages(
    read: (key) async => kept[key],
    write: (key, value) async => kept[key] = value,
    device: () => device,
  );
  Future<List<String>> codes(SpokenLanguages s) async => [
    for (final l in await s.read()) l.code,
  ];

  test('starts with the languages of the device that can be written', () async {
    expect(
      await codes(spoken(const [Locale('ta', 'IN'), Locale('en', 'IN')])),
      ['ta', 'en'],
    );
    expect(
      await codes(
        spoken(const [
          Locale('en', 'US'),
          Locale('en', 'GB'),
          Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
        ]),
      ),
      ['en', 'zh-Hant'],
    );
  });

  test('starts with English when the device speaks none of them', () async {
    expect(await codes(spoken(const [Locale('ne', 'NP')])), ['en']);
    expect(await codes(spoken(const [])), ['en']);
  });

  test('a choice is kept, and an empty one goes back to the device', () async {
    final s = spoken(const [Locale('en')]);
    await s.write([speechLanguageOf('pa')!, speechLanguageOf('hi')!]);
    expect(await codes(s), ['pa', 'hi']);
    await s.write(const []);
    expect(await codes(s), ['en']);
  });

  test('what is no longer offered is left out', () async {
    kept[SpokenLanguages.key] = 'xx,ta,';
    expect(await codes(spoken(const [Locale('en')])), ['ta']);
  });

  test('a storage that fails still answers', () async {
    final s = SpokenLanguages(
      read: (_) async => throw StateError('disk'),
      write: (_, _) async => throw StateError('disk'),
      device: () => const [Locale('hi')],
    );
    expect(await codes(s), ['hi']);
    await s.write([speechLanguageOf('ta')!]);
    expect(await codes(s), ['ta'], reason: 'for this session');
  });
}
