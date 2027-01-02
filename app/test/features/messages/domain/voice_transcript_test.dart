import 'dart:convert';
import 'dart:typed_data';

import 'package:dzeroth/core/speech/speech_engine.dart';
import 'package:dzeroth/features/messages/domain/voice_transcript.dart';
import 'package:flutter_test/flutter_test.dart';

SpeechWord _word(String text, int at, {bool join = false}) =>
    (text: text, startMs: at, endMs: at + 300, join: join);

void main() {
  test('it comes back as it was: language, words, times', () {
    final kept = VoiceTranscript(
      languageCode: 'hi',
      words: [
        _word('नमस्ते', 0),
        _word('"Asha",', 400),
        _word('\n', 700, join: true),
        _word('आओ।', 900),
      ],
    );
    final back = VoiceTranscript.decode(kept.encode())!;
    expect(back.languageCode, 'hi');
    expect(back.words, kept.words);
    expect(back.text, 'नमस्ते "Asha",\nआओ।');
  });

  test('what cannot be read is no transcript', () {
    for (final bytes in [
      <int>[],
      utf8.encode('no json'),
      utf8.encode('[]'),
      utf8.encode('{"v":2,"l":"hi","w":[]}'),
      utf8.encode('{"v":1,"l":"hi"}'),
      utf8.encode('{"v":1,"l":"hi","w":[["x"]]}'),
      [0xff, 0xfe],
    ]) {
      expect(VoiceTranscript.decode(Uint8List.fromList(bytes)), isNull);
    }
  });

  test('a very long one is cut between two words', () {
    final long = VoiceTranscript(
      languageCode: 'ta',
      words: [for (var i = 0; i < 9000; i++) _word('வணக்கம்', i * 10)],
    );
    final back = VoiceTranscript.decode(long.encode())!;
    expect(back.text.length, lessThanOrEqualTo(VoiceTranscript.maxText));
    expect(back.text.length, greaterThan(VoiceTranscript.maxText - 20));
    expect(back.words.last.text, 'வணக்கம்');
  });

  test('a search finds the typed text first, then the spoken one', () {
    final said = VoiceTranscript(
      languageCode: 'en',
      words: [_word('See', 0), _word('You', 400)],
    ).encode();
    expect(textWith('you', typed: 'For you', transcript: said), 'For you');
    expect(textWith('see you', typed: 'For you', transcript: said), 'See You');
    expect(textWith('nobody', typed: 'For you', transcript: said), isNull);
    expect(textWith('see', typed: '', transcript: null), isNull);
  });

  test('it does not say what is in it', () {
    final t = VoiceTranscript(languageCode: 'en', words: [_word('secret', 0)]);
    expect('$t', isNot(contains('secret')));
  });

  group('translations', () {
    VoiceTranscript said() => VoiceTranscript(
      languageCode: 'hi',
      words: [_word('नमस्ते।', 0), _word('आओ।', 400)],
    );

    test('come back by language, and the words stay as they were', () {
      final back = VoiceTranscript.decode(
        said().withTranslation('en', ['Hello.', 'Come.']).encode(),
      )!;
      expect(back.translations, {
        'en': ['Hello.', 'Come.'],
      });
      expect(back.words, said().words);
      expect(said().translations, isEmpty);
    });

    test('one without any is written as before', () {
      expect(utf8.decode(said().encode()), isNot(contains('"t"')));
    });

    test('the last three languages are kept', () {
      var now = said();
      for (final target in ['en', 'ta', 'fr', 'en', 'de']) {
        now = now.withTranslation(target, [target]);
      }
      expect(VoiceTranscript.decode(now.encode())!.translations, {
        'fr': ['fr'],
        'en': ['en'],
        'de': ['de'],
      });
    });

    test('one longer than a transcript may be is not kept', () {
      final long = said().withTranslation('en', [
        'x' * VoiceTranscript.maxText,
        'y',
      ]);
      expect(long.translations, isEmpty);
    });

    test('damaged ones cost only themselves', () {
      for (final bad in ['7', '{"en":7}', '{"en":[7]}', '[]']) {
        final back = VoiceTranscript.decode(
          utf8.encode('{"v":1,"l":"hi","w":[["a",0,1,false]],"t":$bad}'),
        );
        expect(back?.text, 'a', reason: bad);
        expect(back?.translations, isEmpty, reason: bad);
      }
    });

    test('a search does not look into them', () {
      final kept = said().withTranslation('en', ['Hello.', 'Come.']).encode();
      expect(textWith('hello', typed: '', transcript: kept), isNull);
    });
  });
}
