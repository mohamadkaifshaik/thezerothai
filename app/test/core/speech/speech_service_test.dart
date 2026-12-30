import 'package:dzeroth/core/speech/speech_languages.dart';
import 'package:dzeroth/core/speech/speech_packs.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes/fake_speech.dart';

void main() {
  final hindi = speechPackOf(speechLanguageOf('hi')!);
  final tamil = speechPackOf(speechLanguageOf('ta')!);

  test(
    'what is kept is told by language, and files of an older app go',
    () async {
      final speech = FakeSpeech(here: packsFor(['hi', 'ta']));
      speech.packs.kept['hi-mr-ur-00000000'] = 5;
      final stored = await speech.service.stored();
      expect(stored.bytes, speech.packs.kept.values.reduce((a, b) => a + b));
      expect(
        [for (final pack in stored.packs) pack.pack.id],
        [hindi.id, tamil.id],
      );
      expect([
        for (final l in stored.packs.first.languages) l.code,
      ], containsAll(['hi', 'mr', 'ur']));
      expect(speech.packs.kept, isNot(contains('hi-mr-ur-00000000')));
    },
  );

  test('a deleted pack leaves the others; the last one takes the helpers with '
      'it', () async {
    final speech = FakeSpeech(here: packsFor(['hi', 'ta']));
    await speech.service.delete(hindi);
    expect(speech.packs.kept, isNot(contains(hindi.key)));
    expect(await speech.service.ready(), isTrue);
    expect(speech.engine.released, 1, reason: 'it may have the file open');
    await speech.service.delete(tamil);
    expect(speech.packs.kept, isEmpty);
    expect((await speech.service.stored()).bytes, 0);
  });
}
