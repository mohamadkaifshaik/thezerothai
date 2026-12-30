import 'package:dzeroth/core/speech/speech_answers.dart';
import 'package:dzeroth/core/speech/speech_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('what was heard: how much speech, and the languages it may be', () {
    final heard = heardOf('{"ms":4120,"g":[["hi",0.817],["mr",0.056]]}');
    expect(heard.speechMs, 4120);
    expect(heard.guesses, [
      (detectorCode: 'hi', confidence: 0.817),
      (detectorCode: 'mr', confidence: 0.056),
    ]);
    expect(heardOf('{"ms":0,"g":[]}').guesses, isEmpty);
  });

  test('a piece: how much is done, and its words with their times', () {
    final piece = pieceOf('{"p":1,"w":[["\\"ना\\"",320,760,false]]}');
    expect(piece.done, 1);
    expect(piece.words, [
      (text: '"ना"', startMs: 320, endMs: 760, join: false),
    ]);
  });

  test('live speech: finished words, and what may still change', () {
    final live = liveOf('{"w":[["yes.",0,300,false]],"open":"and then"}');
    expect(live.finished.single.text, 'yes.');
    expect(live.open, 'and then');
  });

  test('words are put together with spaces, except where they join', () {
    SpeechWord word(String text, {bool join = false}) =>
        (text: text, startMs: 0, endMs: 1, join: join);
    expect(speechText([word('Hello,'), word('you.')]), 'Hello, you.');
    expect(speechText([word('你'), word('好', join: true)]), '你好');
    expect(
      speechText([
        word('One.'),
        word('\n\n', join: true),
        word('Two.', join: true),
      ]),
      'One.\n\nTwo.',
    );
    expect(
      speechText([word('One.'), word('\n', join: true), word('Two.')]),
      'One.\nTwo.',
      reason: 'no space at the start of a line',
    );
    expect(speechText(const []), '');
  });
}
