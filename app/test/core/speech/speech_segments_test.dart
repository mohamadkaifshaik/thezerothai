import 'dart:math';

import 'package:dzeroth/core/speech/speech_engine.dart';
import 'package:dzeroth/core/speech/speech_segment.dart';
import 'package:dzeroth/core/speech/speech_segments.dart';
import 'package:flutter_test/flutter_test.dart';

SpeechWord _word(String text, int start, int end, {bool join = false}) =>
    (text: text, startMs: start, endMs: end, join: join);

/// Words one after the other, 400 ms each.
List<SpeechWord> _say(String text) => [
  for (final (i, word) in text.split(' ').indexed)
    _word(word, i * 500, i * 500 + 400),
];

List<SpeechSegment> _segments(List<SpeechWord> words, {bool done = false}) =>
    segmentsOf(words, take: 1, language: 'hi', done: done);

void main() {
  test('a finished sentence is final; what is still said is not', () {
    final segments = _segments(_say('I am here. The train is'));
    expect(
      [for (final s in segments) s.sourceText],
      ['I am here.', 'The train is'],
    );
    expect([for (final s in segments) s.isFinal], [true, false]);
    expect([for (final s in segments) s.id], ['1-0', '1-1']);
    expect(segments.first.detectedLang, 'hi');
    expect((segments.last.startMs, segments.last.endMs), (1500, 2900));
    expect(segments.first.translatedText, isNull);
  });

  test('at the end of the recording the last one is final too', () {
    final segments = _segments(_say('The train is'), done: true);
    expect(segments.single.isFinal, isTrue);
    expect(_segments(const [], done: true), isEmpty);
  });

  test('a pause and a paragraph end one, without a full stop', () {
    expect(
      [
        for (final s in _segments([
          _word('one', 0, 400),
          _word('two', 1500, 1900),
          _word('\n', 1900, 1900, join: true),
          _word('three', 2000, 2400),
        ]))
          s.sourceText,
      ],
      ['one', 'two', 'three'],
    );
  });

  test('a speaker who never stops is cut, and no word is lost', () {
    final words = _say(List.filled(400, 'letters').join(' '));
    final segments = _segments(words, done: true);
    expect(segments.length, greaterThan(1));
    for (final s in segments) {
      expect(s.sourceText.length, lessThanOrEqualTo(kSentenceLimits.length));
      expect(
        s.endMs - s.startMs,
        lessThanOrEqualTo(kSentenceLimits.time.inMilliseconds),
      );
    }
    expect([for (final s in segments) ...s.words], words);
  });

  test('a final one never changes again, whatever is said after it', () {
    final random = Random(7);
    const ends = ['', '', '', '.', '।', '?', '。'];
    var at = 0;
    final words = [
      for (var i = 0; i < 300; i++)
        if (random.nextInt(25) == 0)
          _word('\n', at, at, join: true)
        else
          _word(
            'w$i${ends[random.nextInt(ends.length)]}',
            at += random.nextInt(12) == 0 ? 1600 : 50,
            at += 300,
          ),
    ];
    final whole = _segments(words, done: true);
    for (var n = 0; n <= words.length; n++) {
      final closed = [
        for (final s in _segments(words.take(n).toList()))
          if (s.isFinal) s,
      ];
      expect(closed, whole.take(closed.length), reason: '$n words');
    }
  });

  test('a translation makes a new segment with the same id', () {
    final segment = _segments(_say('I am here.')).single;
    final translated = segment.withTranslation('मैं यहाँ हूँ।');
    expect(segment.translatedText, isNull);
    expect(translated.id, segment.id);
    expect(translated.translatedText, 'मैं यहाँ हूँ।');
    expect(translated.sourceText, segment.sourceText);
    expect(translated, isNot(segment));
  });

  test('it prints nothing that was said', () {
    final segment = _segments(_say('secret words.')).single
        .withTranslation('geheim');
    expect('$segment', isNot(contains('secret')));
    expect('$segment', isNot(contains('geheim')));
  });
}
