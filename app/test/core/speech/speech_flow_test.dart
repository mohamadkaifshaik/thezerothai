import 'dart:async';
import 'dart:typed_data';

import 'package:dzeroth/core/speech/speech_audio.dart';
import 'package:dzeroth/core/speech/speech_engine.dart';
import 'package:dzeroth/core/speech/speech_flow.dart';
import 'package:dzeroth/core/speech/speech_languages.dart';
import 'package:dzeroth/core/speech/speech_pack_store.dart';
import 'package:dzeroth/core/speech/speech_packs.dart';
import 'package:dzeroth/core/speech/speech_segment.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes/fake_speech.dart';

SpeechLanguage _l(String code) => speechLanguageOf(code)!;

void main() {
  late FakeSpeech speech;
  late FakeSpeechMemory memory;
  late SpeechFlow flow;
  late List<SpeechFlowState> states;

  void open({List<String> here = const ['hi', 'pa', 'en']}) {
    speech = FakeSpeech(here: here.isEmpty ? const [] : packsFor(here));
    memory = FakeSpeechMemory();
    flow = SpeechFlow(
      speech.service,
      sound: (_) => speech.audio.ofBytes(Uint8List(1), 'audio/aac'),
      memory: memory,
    );
    states = [];
    flow.addListener(() => states.add(flow.value));
    addTearDown(flow.dispose);
  }

  test(
    'a language it is sure of, whose pack is here: just the words',
    () async {
      open();
      await flow.start();
      final done = flow.value as SpeechDone;
      expect(done.language.code, 'hi');
      expect(speechText(done.words), 'नमस्ते आशा');
      expect(states.first, isA<SpeechWorking>());
      expect(states.whereType<SpeechWorking>().last.done, greaterThan(0));
      expect(memory.said.single.$2, 'नमस्ते आशा');
      expect(speech.packs.asked, isEmpty);
      expect(memory.kept, isNull, reason: 'the person chose nothing');
    },
  );

  test('music or silence: no language, no download', () async {
    open(here: const ['en']);
    speech.engine.heard = (speechMs: 200, guesses: const []);
    await flow.start();
    expect(flow.value, isA<SpeechNothing>());
    expect(speech.packs.asked, isEmpty);
    expect(speech.engine.transcribed, isEmpty);
  });

  test('speech the engine makes no words of is nothing either', () async {
    open();
    speech.engine.says = '';
    await flow.start();
    expect(flow.value, isA<SpeechNothing>());
    expect(memory.said, isEmpty);
  });

  test('not sure: it asks, and remembers the answer for the chat', () async {
    open();
    speech.engine.heard = (
      speechMs: 4000,
      guesses: const [
        (detectorCode: 'hi', confidence: 0.42),
        (detectorCode: 'pa', confidence: 0.26),
      ],
    );
    await flow.start();
    expect((flow.value as SpeechAsks).suggestions.map((l) => l.code), [
      'en',
      'hi',
      'pa',
    ]);
    await flow.start(_l('pa'));
    expect((flow.value as SpeechDone).language.code, 'pa');
    expect(memory.kept!.code, 'pa');
    // The next one of the chat.
    await flow.start();
    expect((flow.value as SpeechDone).language.code, 'pa');
    expect(speech.audio.decoded, 1, reason: 'the sound is read once');
  });

  test('a language with no pack at all is named', () async {
    open();
    speech.engine.heard = (
      speechMs: 4000,
      guesses: const [(detectorCode: 'ne', confidence: 0.9)],
    );
    await flow.start();
    expect((flow.value as SpeechCannot).name, 'Nepali');
    expect(speech.packs.asked, isEmpty);
  });

  test(
    'a missing language is downloaded only when the person says so',
    () async {
      open(here: const ['en']);
      await flow.start();
      final needs = flow.value as SpeechNeedsPack;
      expect(needs.language.code, 'hi');
      expect(needs.bytes, speechPackOf(_l('hi')).bytes);
      expect(speech.packs.asked, isEmpty);
      await flow.download();
      expect(speech.packs.asked, ['hi-mr-ur']);
      expect(states.whereType<SpeechDownloading>(), isNotEmpty);
      expect((flow.value as SpeechDone).language.code, 'hi');
      expect(
        speech.engine.listened,
        hasLength(1),
        reason: 'it was heard before',
      );
    },
  );

  test('the first time: the helpers and one language in one download, '
      'measured together', () async {
    open(here: const []);
    expect(await speech.service.ready(), isFalse);
    await flow.setUp(_l('hi'));
    expect(speech.packs.asked, ['vad', 'lid', 'par', 'hi-mr-ur']);
    final parts = [
      for (final s in states.whereType<SpeechDownloading>()) s.done,
    ];
    expect(parts, orderedEquals([...parts]..sort()));
    expect(parts.last, 1);
    expect(flow.value, isA<SpeechDone>());
    expect((await speech.service.spoken.read()).first.code, 'hi');
    expect(await speech.service.ready(), isTrue);
  });

  test('a download that fails can be tried again', () async {
    for (final (problem, failure) in const [
      (SpeechPackProblem.offline, SpeechFailure.offline),
      (SpeechPackProblem.damaged, SpeechFailure.offline),
      (SpeechPackProblem.noSpace, SpeechFailure.noSpace),
    ]) {
      open(here: const ['en']);
      speech.packs.problem = problem;
      await flow.start();
      await flow.download();
      expect((flow.value as SpeechFailed).problem, failure);
      speech.packs.problem = null;
      await flow.retry();
      expect(flow.value, isA<SpeechDone>());
    }
  });

  test('a download the person stops leaves things as they were', () async {
    open(here: const ['en']);
    await flow.start();
    speech.packs.hold = Completer();
    final downloading = flow.download();
    await pumpEventQueue();
    expect(flow.value, isA<SpeechDownloading>());
    flow.cancel();
    expect(flow.value, isA<SpeechIdle>());
    await downloading;
    expect(speech.packs.stopped, ['hi-mr-ur']);
    expect(flow.value, isA<SpeechIdle>());
  });

  test('stopped while it writes: the engine stops, nothing is kept', () async {
    open();
    speech.engine.hold = Completer();
    final writing = flow.start();
    await pumpEventQueue();
    expect((flow.value as SpeechWorking).done, 0.4);
    flow.cancel();
    expect(flow.value, isA<SpeechIdle>());
    speech.engine.hold!.complete();
    await writing;
    await pumpEventQueue();
    expect(speech.engine.stopped, 1);
    expect(memory.said, isEmpty);
    expect(flow.value, isA<SpeechIdle>());
  });

  test('a message that went meanwhile shows nothing', () async {
    open();
    memory.stillThere = false;
    await flow.start();
    expect(flow.value, isA<SpeechGone>());
  });

  test('sound that cannot be read, or an engine that fails, says so', () async {
    open();
    speech.audio.fails = true;
    await flow.start();
    expect((flow.value as SpeechFailed).problem, SpeechFailure.other);
    speech.audio.fails = false;
    speech.engine.fails = true;
    await flow.retry();
    expect((flow.value as SpeechFailed).problem, SpeechFailure.other);
    speech.engine.fails = false;
    await flow.retry();
    expect(flow.value, isA<SpeechDone>());
  });

  test('another language writes it again', () async {
    open();
    await flow.start();
    await flow.start(_l('en'));
    expect((flow.value as SpeechDone).language.code, 'en');
    expect(memory.said.map((s) => s.$1.code), ['hi', 'en']);
  });

  test('what was kept shows at once', () {
    open();
    flow.show(_l('ta'), wordsOf('வணக்கம்'));
    expect((flow.value as SpeechDone).language.code, 'ta');
  });

  test('it asks nothing of a flow that is closed', () async {
    open();
    speech.engine.hold = Completer();
    final own = SpeechFlow(
      speech.service,
      sound: (_) async => Float32List(1),
      memory: memory,
    );
    final writing = own.start();
    await pumpEventQueue();
    own.dispose();
    speech.engine.hold!.complete();
    await writing; // no error: a disposed notifier is not touched
    expect(memory.said, isEmpty);
  });

  test('every failure is one of ours', () {
    expect(const SpeechAudioException().toString(), 'SpeechAudioException');
    expect(kSpeechHelpers, hasLength(3));
  });

  group('segments', () {
    /// Everything [flow] tells from now on, and what it has already.
    List<SpeechSegment> heard() {
      final out = <SpeechSegment>[];
      final sub = flow.segments.listen(out.add);
      addTearDown(sub.cancel);
      return out;
    }

    test('come while it is written: the open one first, then final', () async {
      open();
      speech.engine.says = 'मैं यहाँ हूँ। आओ';
      speech.engine.hold = Completer();
      final out = heard();
      final running = flow.start();
      await pumpEventQueue();
      expect(
        [for (final s in out) (s.sourceText, s.isFinal)],
        [('मैं', false)],
      );
      speech.engine.hold!.complete();
      await running;
      await pumpEventQueue();
      expect(
        [for (final s in out.skip(1)) (s.sourceText, s.isFinal)],
        [('मैं यहाँ हूँ।', true), ('आओ', false), ('आओ', true)],
      );
      expect(out[0].id, out[1].id, reason: 'the same one, further on');
      expect({for (final s in out) s.detectedLang}, {'hi'});
    });

    test('who listens later gets all of them, each once', () async {
      open();
      speech.engine.says = 'एक। दो।';
      await flow.start();
      final out = heard();
      await pumpEventQueue();
      expect(
        [for (final s in out) (s.sourceText, s.isFinal)],
        [('एक।', true), ('दो।', true)],
      );
    });

    test('a text kept before is told like a new one', () async {
      open();
      final out = heard();
      flow.show(_l('hi'), wordsOf('एक। दो'));
      await pumpEventQueue();
      expect(
        [for (final s in out) (s.sourceText, s.isFinal)],
        [('एक।', true), ('दो', true)],
      );
    });

    test('another language is another take, with new ids', () async {
      open();
      await flow.start();
      final before = flow.take;
      final first = heard();
      await pumpEventQueue();
      await flow.start(_l('pa'));
      await pumpEventQueue();
      expect(flow.take, isNot(before));
      expect(first.last.detectedLang, 'pa');
      expect(first.last.id, isNot(first.first.id));
      final late = heard();
      await pumpEventQueue();
      expect({for (final s in late) s.detectedLang}, {'pa'});
    });

    test('nothing stays when it is reset, stopped or its message is '
        'gone', () async {
      open();
      await flow.start();
      flow.reset();
      var out = heard();
      await pumpEventQueue();
      expect(out, isEmpty, reason: 'reset');

      speech.engine.hold = Completer();
      unawaited(flow.start());
      await pumpEventQueue();
      flow.cancel();
      out = heard();
      await pumpEventQueue();
      expect(out, isEmpty, reason: 'stopped');

      speech.engine.hold = null;
      memory.stillThere = false;
      await flow.start();
      out = heard();
      await pumpEventQueue();
      expect(flow.value, isA<SpeechGone>());
      expect(out, isEmpty, reason: 'gone');
    });

    test('a failure half-way leaves nothing', () async {
      open();
      speech.engine.breaks = true;
      await flow.start();
      expect(flow.value, isA<SpeechFailed>());
      final out = heard();
      await pumpEventQueue();
      expect(out, isEmpty);
    });

    test('the old text is over as soon as it listens again', () async {
      open();
      await flow.start();
      final old = flow.take;
      final takes = <int>[];
      flow.addListener(() => takes.add(flow.take));
      await flow.start();
      expect(takes, everyElement(isNot(old)));
    });
  });
}
