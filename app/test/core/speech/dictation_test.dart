import 'dart:async';
import 'dart:typed_data';

import 'package:dzeroth/core/speech/dictation.dart';
import 'package:dzeroth/core/speech/mic_samples.dart';
import 'package:dzeroth/core/speech/speech_languages.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes/fake_speech.dart';

void main() {
  final hindi = speechLanguageOf('hi')!;
  late FakeSpeech speech;
  late TextEditingController field;
  late Dictation dictation;
  late List<String> changed;
  late List<String> ended;

  Dictation make({bool stopAtPause = false}) => Dictation(
    speech.service,
    field: field,
    onChanged: changed.add,
    stopAtPause: stopAtPause,
    onEnd: ended.add,
  );

  setUp(() {
    speech = FakeSpeech(here: packsFor(['hi']));
    field = TextEditingController();
    changed = [];
    ended = [];
    dictation = make();
  });

  Future<void> hear(
    WidgetTester tester, {
    String finished = '',
    String open = '',
  }) async {
    speech.engine.live!.add((
      finished: finished.isEmpty ? const [] : wordsOf(finished),
      open: open,
    ));
    await tester.pump();
  }

  Future<void> start(WidgetTester tester) async {
    unawaited(dictation.start(hindi));
    await tester.pump();
    await tester.pump();
  }

  testWidgets('what is said goes in at the cursor; words still open are '
      'replaced, finished ones stay', (tester) async {
    addTearDown(() => dictation.dispose());
    field.value = const TextEditingValue(
      text: 'before after',
      selection: TextSelection.collapsed(offset: 7),
    );
    await start(tester);
    expect(dictation.listening, hindi);
    expect(speech.engine.followed, [hindi]);
    expect(speech.mic.on, isTrue);
    await hear(tester, open: 'nam');
    expect(field.text, 'before nam after');
    await hear(tester, finished: 'नमस्ते', open: 'as');
    expect(field.text, 'before नमस्ते as after');
    expect(field.selection.baseOffset, 'before नमस्ते as'.length);
    await hear(tester, finished: 'आशा');
    expect(field.text, 'before नमस्ते आशा after');
    expect(changed.last, field.text);
    await dictation.stop();
    await tester.pump();
    expect(speech.mic.on, isFalse);
    expect(dictation.listening, isNull);
    expect(ended, ['before नमस्ते आशा after']);
  });

  testWidgets('typing or sending meanwhile ends it, and the text is the '
      "person's", (tester) async {
    addTearDown(() => dictation.dispose());
    await start(tester);
    await hear(tester, finished: 'नमस्ते');
    field.clear();
    await tester.pump();
    expect(dictation.listening, isNull);
    expect(speech.mic.on, isFalse);
    expect(speech.engine.live!.hasListener, isFalse);
    expect(field.text, '');
    expect(ended, isEmpty);
  });

  testWidgets('a search ends by itself after a pause; anything else after a '
      'long silence', (tester) async {
    addTearDown(() => dictation.dispose());
    await start(tester);
    await hear(tester, finished: 'नमस्ते');
    await tester.pump(const Duration(seconds: 5));
    expect(dictation.listening, isNotNull);
    await tester.pump(const Duration(seconds: 30));
    expect(dictation.listening, isNull);

    field.clear();
    dictation.dispose();
    dictation = make(stopAtPause: true);
    await start(tester);
    await tester.pump(const Duration(seconds: 5));
    expect(dictation.listening, isNotNull, reason: 'nothing was said yet');
    await hear(tester, finished: 'आशा');
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(dictation.listening, isNull);
    expect(ended.last, 'आशा');
  });

  testWidgets('in the background the microphone is off', (tester) async {
    addTearDown(() => dictation.dispose());
    await start(tester);
    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pump();
    expect(speech.mic.on, isFalse);
    for (final s in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
  });

  testWidgets('a microphone that is refused, or an engine that fails, is '
      'said', (tester) async {
    addTearDown(() => dictation.dispose());
    speech.mic.answer = MicStart.denied;
    await start(tester);
    expect(dictation.listening, isNull);
    expect(dictation.problem, DictationProblem.denied);
    speech.mic.answer = MicStart.listening;
    await start(tester);
    expect(dictation.problem, isNull);
    speech.engine.live!.addError(StateError('broken'));
    await tester.pump();
    expect(dictation.problem, DictationProblem.failed);
    expect(speech.mic.on, isFalse);
  });

  testWidgets('closed while the microphone starts, it does not stay on', (
    tester,
  ) async {
    speech.mic.asking = Completer();
    unawaited(dictation.start(hindi));
    await tester.pump();
    dictation.dispose();
    speech.mic.asking!.complete();
    await tester.pump();
    expect(speech.mic.started, 1);
    expect(speech.mic.on, isFalse);
  });

  test(
    'what the microphone hears before anybody listens is not lost',
    () async {
      // As `record` gives it: whoever does not listen yet misses it.
      final live = StreamController<Uint8List>.broadcast();
      final sound = samplesOf(live.stream);
      live.add(Uint8List.fromList([0, 64]));
      await Future<void>.delayed(const Duration(milliseconds: 5));
      final heard = sound.toList();
      live.add(Uint8List.fromList([0, 192]));
      unawaited(live.close());
      expect([for (final s in await heard) ...s], [0.5, -0.5]);
    },
  );

  test('the microphone is let go of when nobody wants the sound', () async {
    final live = StreamController<Uint8List>.broadcast();
    await samplesOf(live.stream).listen((_) {}).cancel();
    expect(live.hasListener, isFalse);
  });

  test('16-bit samples in odd pieces are put together', () async {
    final pieces = [
      Uint8List.fromList([0, 64, 0]),
      Uint8List.fromList([192]),
      Uint8List.fromList([0, 0]),
    ];
    final sound = await samplesOf(Stream.fromIterable(pieces)).toList();
    expect([for (final s in sound) ...s], [0.5, -0.5, 0]);
  });
}
