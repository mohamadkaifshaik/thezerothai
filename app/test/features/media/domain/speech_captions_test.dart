import 'package:dzeroth/core/speech/speech_engine.dart';
import 'package:dzeroth/features/media/domain/speech_captions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  SpeechWord word(String text, int start, int end, {bool join = false}) =>
      (text: text, startMs: start, endMs: end, join: join);
  Duration ms(int ms) => Duration(milliseconds: ms);
  List<String> lines(List<SpeechWord> words) => [
    for (final cue in captionsOf(words)) cue.text,
  ];

  test('words that follow each other are one line, with its times', () {
    expect(captionsOf([word('See', 100, 400), word('you', 450, 900)]), [
      (start: ms(100), end: ms(900), text: 'See you'),
    ]);
    expect(captionsOf(const []), isEmpty);
  });

  test('a pause of more than a second begins a new line', () {
    expect(lines([word('one', 0, 500), word('two', 1500, 1900)]), ['one two']);
    expect(lines([word('one', 0, 500), word('two', 1501, 1900)]), [
      'one',
      'two',
    ]);
  });

  test('no line is longer than five seconds or 100 characters', () {
    final slow = [
      for (var i = 0; i < 12; i++) word('word', i * 1000, i * 1000 + 900),
    ];
    for (final cue in captionsOf(slow)) {
      expect(cue.end - cue.start, lessThanOrEqualTo(ms(5000)));
    }
    final fast = [
      for (var i = 0; i < 60; i++) word('letters', i * 60, i * 60 + 50),
    ];
    for (final line in lines(fast)) {
      expect(line.length, inInclusiveRange(50, 100));
    }
    expect(lines(fast).join(' '), List.filled(60, 'letters').join(' '));
  });

  test('a sentence ends its line, in every script', () {
    for (final end in ['.', '?', '!', '।', '۔', '。', '？', '！']) {
      expect(lines([word('a$end', 0, 400), word('b', 450, 800)]), [
        'a$end',
        'b',
      ], reason: end);
    }
    expect(lines([word('3.5', 0, 400), word('km', 450, 800)]), ['3.5 km']);
  });

  test('scripts without spaces get none, and a paragraph ends a line', () {
    expect(
      lines([
        word('你', 0, 200),
        word('好', 200, 400, join: true),
        word('\n', 400, 400, join: true),
        word('再', 450, 600, join: true),
      ]),
      ['你好', '再'],
    );
  });

  test('in a part of a video the times are those of the whole one, and none '
      'is after the end of the part', () {
    expect(
      captionsOf(
        [word('on', 0, 500), word('time', 600, 5000), word('late', 9000, 9500)],
        offset: ms(20000),
        end: ms(24000),
      ),
      [(start: ms(20000), end: ms(24000), text: 'on time')],
    );
  });

  test('a word without a length still shows', () {
    final cue = captionsOf([word('Ha', 300, 300)]).single;
    expect(cue.end, greaterThan(cue.start));
  });
}
