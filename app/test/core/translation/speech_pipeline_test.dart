import 'dart:async';

import 'package:dzeroth/core/speech/speech_flow.dart';
import 'package:dzeroth/core/speech/speech_languages.dart';
import 'package:dzeroth/core/speech/speech_segment.dart';
import 'package:dzeroth/core/speech/speech_source.dart';
import 'package:dzeroth/core/translation/speech_pipeline.dart';
import 'package:dzeroth/core/translation/translation_engine.dart';
import 'package:dzeroth/core/translation/translation_languages.dart';
import 'package:dzeroth/core/translation/translation_settings.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes/fake_speech.dart';
import '../../support/fakes/fake_translation.dart';

/// Somebody at the microphone: says what it is told to, and never has a whole
/// text.
class _Live extends ChangeNotifier implements SpeechSource {
  final feed = SegmentFeed();

  /// [finished] sentences, and what is still said.
  void say(List<String> finished, [String open = '']) {
    feed.tell([
      for (final (i, text) in [...finished, if (open.isNotEmpty) open].indexed)
        SpeechSegment(
          id: '$take-$i',
          words: wordsOf(text),
          detectedLang: 'hi',
          isFinal: i < finished.length,
        ),
    ]);
    notifyListeners();
  }

  @override
  int get take => feed.take;
  @override
  List<SpeechSegment> get said => feed.said;
  @override
  Stream<SpeechSegment> get segments => feed.segments;
  @override
  SpeechDone? get done => null;
}

class _Cache implements TranslationCache {
  final kept = <String, List<String>>{};
  int reads = 0;

  @override
  Future<List<String>?> read(TranslationLanguage target) async {
    reads++;
    return kept[target.code];
  }

  @override
  Future<void> keep(
    SpeechDone of,
    TranslationLanguage target,
    List<String> texts,
  ) async => kept[target.code] = texts;
}

void main() {
  late FakeSpeech speech;
  late FakeTranslation fake;
  late FakeTranslationEngine engine;
  late SpeechFlow flow;
  late SpeechPipeline pipeline;
  late _Cache cache;

  void open({
    SpeechMode mode = SpeechMode.dual,
    List<String> here = const ['hi', 'en', 'ta'],
    String says = 'एक। दो। तीन',
  }) {
    speech = FakeSpeech(here: packsFor(const ['hi', 'pa', 'en']));
    speech.engine.says = says;
    flow = SpeechFlow(
      speech.service,
      sound: (_) => speech.audio.ofBytes(Uint8List(1), 'audio/aac'),
      memory: FakeSpeechMemory(),
    );
    fake = FakeTranslation(here: here, mode: mode);
    engine = fake.engine;
    cache = _Cache();
    pipeline = SpeechPipeline(flow, service: fake.service, cache: cache);
    addTearDown(flow.dispose);
    addTearDown(() => pipeline.dispose());
  }

  Future<void> change({SpeechMode? mode, String? target}) async {
    await fake.settings.change(
      fake.settings.value.copyWith(
        mode: mode,
        targetLanguage: target == null ? null : translationLanguageOf(target),
      ),
    );
    await pumpEventQueue();
  }

  /// The text of each segment, and its translation.
  List<(String, String?)> shown() => [
    for (final s in pipeline.value.segments) (s.sourceText, s.translatedText),
  ];

  Future<void> start() async {
    await flow.start();
    await pumpEventQueue();
  }

  test('speech to text only: the text, and nothing asked of ML Kit', () async {
    open(mode: SpeechMode.sttOnly);
    await start();
    expect(shown(), [('एक।', null), ('दो।', null), ('तीन', null)]);
    expect(pipeline.value.mode, SpeechMode.sttOnly);
    expect(pipeline.value.stage, isA<TranslationOff>());
    expect(engine.untouched, isTrue);
    expect(cache.reads, 0);
  });

  test('both: the text at once, a translation only of what is final', () async {
    open(says: 'एक दो।');
    speech.engine.hold = Completer();
    unawaited(flow.start());
    await pumpEventQueue();
    expect(shown(), [('एक', null)], reason: 'the open one shows');
    expect(pipeline.value.segments.single.isFinal, isFalse);
    expect(engine.translated, isEmpty, reason: 'and is not translated');
    speech.engine.hold!.complete();
    await pumpEventQueue();
    expect(shown(), [('एक दो।', 'en:एक दो।')]);
    expect(engine.translated, ['एक दो।']);
    expect(pipeline.value.stage, isA<TranslationRunning>());
  });

  test('a translation takes the place of its segment, whatever came after '
      'it', () async {
    open();
    engine.hold = Completer();
    await start();
    expect(shown(), [('एक।', null), ('दो।', null), ('तीन', null)]);
    final ids = [for (final s in pipeline.value.segments) s.id];
    engine.hold!.complete();
    await pumpEventQueue();
    expect(shown(), [('एक।', 'en:एक।'), ('दो।', 'en:दो।'), ('तीन', 'en:तीन')]);
    expect([for (final s in pipeline.value.segments) s.id], ids);
  });

  test('each segment is translated once', () async {
    open();
    await start();
    await change(mode: SpeechMode.translationOnly);
    await change(mode: SpeechMode.dual);
    expect(engine.translated, ['एक।', 'दो।', 'तीन']);
  });

  test('turned on for a text that is there already', () async {
    open(mode: SpeechMode.sttOnly);
    await start();
    await change(mode: SpeechMode.translationOnly);
    expect(pipeline.value.mode, SpeechMode.translationOnly);
    expect(shown().first, ('एक।', 'en:एक।'));
  });

  test('turned off: closed, and the translations are gone from the '
      'view', () async {
    open();
    await start();
    await change(mode: SpeechMode.sttOnly);
    expect(engine.open, isEmpty);
    expect(shown().first, ('एक।', null));
    expect(pipeline.value.stage, isA<TranslationOff>());
  });

  test('another target language translates again, into that one', () async {
    open();
    await start();
    await change(target: 'ta');
    expect(shown().first, ('एक।', 'ta:एक।'));
    expect([for (final t in engine.open) t.to], ['ta']);
  });

  test('changed in the middle, no old answer comes through', () async {
    open();
    engine.hold = Completer();
    await start();
    unawaited(change(target: 'ta'));
    await pumpEventQueue();
    engine.hold!.complete();
    await pumpEventQueue();
    expect(
      [for (final (_, text) in shown()) text],
      ['ta:एक।', 'ta:दो।', 'ta:तीन'],
    );
  });

  test('in the language of the person already: nothing to do', () async {
    open();
    speech.engine.heard = (
      speechMs: 4000,
      guesses: const [(detectorCode: 'en', confidence: 0.95)],
    );
    await start();
    expect(pipeline.value.stage, isA<TranslationOff>());
    expect(engine.untouched, isTrue);
  });

  test('a language ML Kit does not have is named', () async {
    open();
    speech.engine.heard = (
      speechMs: 4000,
      guesses: const [(detectorCode: 'pa', confidence: 0.95)],
    );
    await start();
    final stage = pipeline.value.stage as TranslationUnsupported;
    expect(stage.language.name, 'Punjabi');
    expect(engine.untouched, isTrue);
  });

  group('a missing model', () {
    test('is asked for, and downloaded only when the person says so', () async {
      open(here: const ['en']);
      await start();
      final stage = pipeline.value.stage as TranslationNeedsModels;
      expect([for (final l in stage.languages) l.code], ['hi']);
      expect(engine.downloaded, isEmpty);
      engine.downloading = Completer();
      unawaited(pipeline.download());
      await pumpEventQueue();
      expect(pipeline.value.stage, isA<TranslationDownloading>());
      engine.downloading!.complete();
      await pumpEventQueue();
      expect(shown().first, ('एक।', 'en:एक।'));
      expect(pipeline.value.stage, isA<TranslationRunning>());
    });

    test('downloaded for another message, it goes on here too', () async {
      open(here: const ['en']);
      await start();
      await fake.service.download([translationLanguageOf('hi')!]);
      await pumpEventQueue();
      expect(shown().first, ('एक।', 'en:एक।'));
    });

    test('that could not be downloaded can be tried again', () async {
      open(here: const ['en']);
      engine.downloadFails = true;
      await start();
      await pipeline.download();
      await pumpEventQueue();
      final stage = pipeline.value.stage as TranslationFailed;
      expect(stage.problem, TranslationProblem.download);
      engine.downloadFails = false;
      await pipeline.retry();
      await pumpEventQueue();
      expect(shown().first, ('एक।', 'en:एक।'));
    });

    test('deleted in between, is asked for again', () async {
      open();
      engine.hold = Completer();
      await start();
      await fake.service.delete(translationLanguageOf('hi')!);
      await pumpEventQueue();
      expect(pipeline.value.stage, isA<TranslationNeedsModels>());
    });
  });

  test('one that fails is said; the others show, and it can be tried '
      'again', () async {
    open();
    engine.fails.add('दो।');
    await start();
    expect(shown(), [('एक।', 'en:एक।'), ('दो।', null), ('तीन', 'en:तीन')]);
    final stage = pipeline.value.stage as TranslationFailed;
    expect(stage.problem, TranslationProblem.failed);
    expect(cache.kept, isEmpty, reason: 'it is not complete');
    engine.fails.clear();
    await pipeline.retry();
    await pumpEventQueue();
    expect(shown()[1], ('दो।', 'en:दो।'));
    expect(pipeline.value.stage, isA<TranslationRunning>());
    expect(engine.translated, ['एक।', 'दो।', 'तीन', 'दो।']);
  });

  group('kept', () {
    void show() => flow.show(speechLanguageOf('hi')!, wordsOf('एक। दो।'));

    test('once all of it is translated', () async {
      open();
      await start();
      expect(cache.kept, {
        'en': ['en:एक।', 'en:दो।', 'en:तीन'],
      });
    });

    test('it shows again without ML Kit, even with no model here', () async {
      open(here: const []);
      cache.kept['en'] = ['One.', 'Two.'];
      show();
      await pumpEventQueue();
      expect(shown(), [('एक।', 'One.'), ('दो।', 'Two.')]);
      expect(engine.untouched, isTrue);
      expect(pipeline.value.stage, isA<TranslationRunning>());
    });

    test(
      'for another language, or cut another way, it is made again',
      () async {
        open();
        cache.kept['ta'] = ['ஒன்று.', 'இரண்டு.'];
        cache.kept['en'] = ['One and two.'];
        show();
        await pumpEventQueue();
        expect(shown(), [('एक।', 'en:एक।'), ('दो।', 'en:दो।')]);
        expect(cache.kept['en'], ['en:एक।', 'en:दो।']);
        await change(target: 'ta');
        expect(shown().first, ('एक।', 'ஒன்று.'));
      },
    );
  });

  test('written down again in another language, nothing of the old '
      'stays', () async {
    open(here: const ['hi', 'en', 'ta']);
    await start();
    speech.engine.hold = Completer();
    speech.engine.says = 'ਸਤ। ਸ੍ਰੀ';
    unawaited(flow.start(speechLanguageOf('pa')));
    await pumpEventQueue();
    expect(shown(), [('ਸਤ।', null)]);
    expect(pipeline.value.stage, isA<TranslationUnsupported>());
    speech.engine.hold!.complete();
    await pumpEventQueue();
    expect(shown(), [('ਸਤ।', null), ('ਸ੍ਰੀ', null)]);
  });

  test('segments of the old text that are still on their way are left '
      'out', () async {
    open(mode: SpeechMode.sttOnly);
    await pumpEventQueue();
    flow.show(speechLanguageOf('hi')!, wordsOf('एक। दो।'));
    flow.show(speechLanguageOf('pa')!, wordsOf('ਸਤ।'));
    await pumpEventQueue();
    expect(shown(), [('ਸਤ।', null)]);
  });

  test('the vault closed: nothing that was said stays', () async {
    open();
    await start();
    flow.reset();
    await pumpEventQueue();
    expect(shown(), isEmpty);
  });

  test('gone from the screen, it asks for nothing more', () async {
    open();
    engine.hold = Completer();
    final other = SpeechPipeline(flow, service: fake.service, cache: cache);
    await start();
    other.dispose();
    engine.hold!.complete();
    await pumpEventQueue();
    expect(
      engine.translated.length,
      lessThanOrEqualTo(4),
      reason: 'three, and the one that was at work',
    );
  });

  test('what ML Kit has no words for stays as it was said', () async {
    open(mode: SpeechMode.translationOnly);
    engine.empties.add('दो।');
    await start();
    expect(shown()[1], ('दो।', 'दो।'));
    expect(cache.kept['en']![1], 'दो।');
  });

  test('from the first moment it says that it is at work', () async {
    open();
    final stages = <Type>[];
    pipeline.addListener(() => stages.add(pipeline.value.stage.runtimeType));
    await start();
    final segments = stages.indexOf(TranslationRunning);
    expect(stages.skip(segments), everyElement(TranslationRunning));
  });

  test('tried again while others still wait, only the failed one is asked '
      'for twice', () async {
    open();
    engine.fails.add('एक।');
    final failed = Completer<void>();
    pipeline.addListener(() {
      if (pipeline.value.stage is TranslationFailed && !failed.isCompleted) {
        engine.hold = Completer();
        failed.complete();
      }
    });
    await flow.start();
    await failed.future;
    engine.fails.clear();
    unawaited(pipeline.retry());
    await pumpEventQueue();
    engine.hold!.complete();
    await pumpEventQueue();
    expect([...engine.translated]..sort(), ['एक।', 'एक।', 'तीन', 'दो।']);
  });

  test('the translator is closed with the last one who shows something, not '
      'before', () async {
    open();
    final other = SpeechPipeline(flow, service: fake.service, cache: cache);
    await start();
    expect(engine.open, hasLength(1));
    other.dispose();
    expect(engine.open, hasLength(1));
    final last = SpeechPipeline(flow, service: fake.service, cache: cache);
    pipeline.dispose();
    expect(engine.open, hasLength(1));
    last.dispose();
    expect(engine.open, isEmpty);
    pipeline = SpeechPipeline(flow, service: fake.service, cache: cache);
  });

  test('where there is no ML Kit, the text shows and nothing else '
      'happens', () async {
    open();
    engine.supported = false;
    await start();
    expect(shown().first, ('एक।', null));
    expect(pipeline.value.stage, isA<TranslationOff>());
    expect(engine.untouched, isTrue);
  });

  group('live', () {
    late _Live live;
    late SpeechPipeline speaking;

    /// Reading stays off: only the setting of who speaks is on.
    Future<void> listen({
      SpeechMode mode = SpeechMode.dual,
      List<String> here = const ['hi', 'en'],
    }) async {
      open(mode: SpeechMode.sttOnly, here: here);
      fake.dictation.value = fake.dictation.value.copyWith(
        mode: mode,
        noticeAccepted: true,
      );
      live = _Live();
      speaking = SpeechPipeline(
        live,
        service: fake.service,
        settings: fake.dictation,
      );
      addTearDown(speaking.dispose);
      addTearDown(live.dispose);
    }

    List<(String, String?)> seen() => [
      for (final s in speaking.value.segments) (s.sourceText, s.translatedText),
    ];

    test('follows the setting it was given, not that of reading', () async {
      await listen();
      live.say(['एक।'], 'दो');
      await pumpEventQueue();
      expect(seen(), [('एक।', 'en:एक।'), ('दो', null)]);
      await fake.dictation.change(
        fake.dictation.value.copyWith(mode: SpeechMode.sttOnly),
      );
      await pumpEventQueue();
      expect(engine.open, isEmpty);
      expect(speaking.value.stage, isA<TranslationOff>());
    });

    test('words the engine takes back are gone', () async {
      await listen();
      live.say([], 'दो');
      await pumpEventQueue();
      expect(seen(), [('दो', null)]);
      live.say([]);
      await pumpEventQueue();
      expect(seen(), isEmpty);
    });

    test('what failed can go as it was said; the others are still '
        'translated', () async {
      await listen();
      engine.fails.add('एक।');
      live.say(['एक।', 'दो।']);
      await pumpEventQueue();
      expect(seen(), [('एक।', null), ('दो।', 'en:दो।')]);
      speaking.takeAsSaid();
      expect(seen().first, ('एक।', 'एक।'));
      expect(speaking.value.stage, isA<TranslationRunning>());
      live.say(['एक।', 'दो।', 'तीन।']);
      await pumpEventQueue();
      expect(seen().last, ('तीन।', 'en:तीन।'));
    });

    test('with no model, all that is final goes as it was said', () async {
      await listen(here: const ['en']);
      live.say(['एक।'], 'दो');
      await pumpEventQueue();
      expect(speaking.value.stage, isA<TranslationNeedsModels>());
      speaking.takeAsSaid();
      expect(seen(), [('एक।', 'एक।'), ('दो', null)]);
      expect(speaking.value.stage, isA<TranslationNeedsModels>());
    });
  });
}
