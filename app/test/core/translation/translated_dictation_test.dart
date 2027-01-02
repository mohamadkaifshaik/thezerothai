import 'dart:async';

import 'package:dzeroth/core/speech/field_dictation.dart';
import 'package:dzeroth/core/speech/mic_samples.dart';
import 'package:dzeroth/core/speech/speech_languages.dart';
import 'package:dzeroth/core/translation/translated_dictation.dart';
import 'package:dzeroth/core/translation/speech_pipeline.dart';
import 'package:dzeroth/core/translation/translation_settings.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes/fake_speech.dart';
import '../../support/fakes/fake_translation.dart';

/// Hindi at the microphone, English in the field.
void main() {
  final hindi = speechLanguageOf('hi')!;
  late FakeSpeech speech;
  late FakeTranslation fake;
  late FakeTranslationEngine engine;
  late TextEditingController field;
  late TranslatedDictation dictation;
  late List<String> changed;

  setUp(() {
    speech = FakeSpeech(here: packsFor(['hi']));
    fake = FakeTranslation(here: ['hi', 'en']);
    fake.dictation.value = fake.dictation.value.copyWith(
      mode: SpeechMode.dual,
      noticeAccepted: true,
    );
    engine = fake.engine;
    field = TextEditingController();
    changed = [];
    dictation = TranslatedDictation(
      speech.service,
      translation: fake.service,
      field: field,
      onChanged: changed.add,
    );
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump();
    }
  }

  Future<void> start(WidgetTester tester) async {
    addTearDown(() => dictation.dispose());
    unawaited(dictation.start(hindi));
    await settle(tester);
  }

  Future<void> hear(
    WidgetTester tester, {
    String finished = '',
    String open = '',
  }) async {
    speech.engine.live!.add((
      finished: finished.isEmpty ? const [] : wordsOf(finished),
      open: open,
    ));
    await settle(tester);
  }

  /// What the pill shows: said, and not in the field yet.
  String waiting() =>
      [for (final s in dictation.waiting) s.sourceText].join('|');

  testWidgets('what is still said is only in the pill; a finished sentence '
      'goes into the field, translated, at the cursor', (tester) async {
    field.value = const TextEditingValue(
      text: 'before after',
      selection: TextSelection.collapsed(offset: 7),
    );
    await start(tester);
    expect(dictation.listening, hindi);
    expect(speech.mic.on, isTrue);
    await hear(tester, open: 'मैं यहाँ');
    expect(field.text, 'before after');
    expect(waiting(), 'मैं यहाँ');
    expect(engine.translated, isEmpty);
    await hear(tester, finished: 'मैं यहाँ हूँ।', open: 'आओ');
    expect(field.text, 'before en:मैं यहाँ हूँ। after');
    expect(field.selection.baseOffset, 'before en:मैं यहाँ हूँ।'.length);
    expect(waiting(), 'आओ');
    await hear(tester, finished: 'आओ।');
    expect(field.text, 'before en:मैं यहाँ हूँ। en:आओ। after');
    expect(changed, hasLength(2), reason: 'one for each sentence');
    expect(engine.translated, ['मैं यहाँ हूँ।', 'आओ।']);
  });

  testWidgets('typing between two sentences is the person\'s, and does not '
      'end it', (tester) async {
    await start(tester);
    await hear(tester, finished: 'एक।');
    field.value = const TextEditingValue(
      text: 'Hi! en:एक।',
      selection: TextSelection.collapsed(offset: 3),
    );
    await settle(tester);
    expect(dictation.listening, hindi);
    await tester.pump(const Duration(seconds: 1));
    await hear(tester, finished: 'दो।');
    expect(field.text, 'Hi! en:दो। en:एक।');
  });

  testWidgets('no sentence goes in between two keystrokes', (tester) async {
    await start(tester);
    field.text = 'Hel';
    await settle(tester);
    await hear(tester, finished: 'एक।');
    expect(field.text, 'Hel');
    expect(waiting(), 'एक।');
    field.value = const TextEditingValue(
      text: 'Hello',
      selection: TextSelection.collapsed(offset: 5),
    );
    await tester.pump(const Duration(milliseconds: 500));
    expect(field.text, 'Hello');
    await tester.pump(const Duration(milliseconds: 500));
    expect(field.text, 'Hello en:एक।');
  });

  testWidgets('a cursor that is only moved is no typing', (tester) async {
    field.text = 'one two';
    await start(tester);
    field.selection = const TextSelection.collapsed(offset: 3);
    await hear(tester, finished: 'एक।');
    expect(field.text, 'one en:एक। two');
  });

  testWidgets('sent or cleared: it ends, and no late sentence comes', (
    tester,
  ) async {
    await start(tester);
    await hear(tester, finished: 'एक।');
    engine.hold = Completer();
    await hear(tester, finished: 'दो।', open: 'तीन');
    field.clear();
    await settle(tester);
    expect(dictation.open, isFalse);
    expect(speech.mic.on, isFalse);
    expect(engine.open, isEmpty);
    engine.hold!.complete();
    await settle(tester);
    expect(field.text, '');
  });

  testWidgets('who clears the field because of the first sentence does not '
      'get the second one', (tester) async {
    dictation.dispose();
    dictation = TranslatedDictation(
      speech.service,
      translation: fake.service,
      field: field,
      onChanged: (_) {
        if (changed.isEmpty) field.clear();
        changed.add('');
      },
    );
    await start(tester);
    // Both are ready when the keyboard is quiet again.
    field.text = 'x';
    await hear(tester, finished: 'एक। दो।');
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
    expect(field.text, '');
    expect(dictation.open, isFalse);
  });

  testWidgets('sentences go in as they were said, also when the first one '
      'takes longest or fails', (tester) async {
    await start(tester);
    engine.fails.add('एक।');
    await hear(tester, finished: 'एक। दो।');
    expect(field.text, '', reason: 'the second waits for the first');
    expect(waiting(), 'एक।|दो।');
    expect(dictation.view!.stage, isA<TranslationFailed>());
    engine.fails.clear();
    unawaited(dictation.retry());
    await settle(tester);
    expect(field.text, 'en:एक। en:दो।');
    expect(waiting(), isEmpty);
  });

  testWidgets('what cannot be translated goes in as it was said only when '
      'the person says so', (tester) async {
    await start(tester);
    engine.fails.add('एक।');
    await hear(tester, finished: 'एक। दो।');
    dictation.takeAsSaid();
    await settle(tester);
    expect(field.text, 'एक। en:दो।');
  });

  testWidgets('a sentence without a full stop ends with the speech', (
    tester,
  ) async {
    await start(tester);
    await hear(tester, finished: 'मैं यहाँ', open: 'हूँ');
    await tester.pump(const Duration(seconds: 2));
    expect(field.text, '', reason: 'the engine still has an open word');
    await hear(tester, finished: 'हूँ');
    expect(field.text, '');
    await tester.pump(const Duration(milliseconds: 300));
    await hear(tester, finished: 'आशा');
    await tester.pump(const Duration(milliseconds: 300));
    expect(field.text, '', reason: 'more came before the pause was over');
    await tester.pump(const Duration(milliseconds: 500));
    await settle(tester);
    expect(field.text, 'en:मैं यहाँ हूँ आशा');
    expect(dictation.listening, hindi);
  });

  testWidgets('stopped, the microphone is off at once and the last sentence '
      'still comes', (tester) async {
    await start(tester);
    engine.hold = Completer();
    await hear(tester, finished: 'मैं यहाँ');
    unawaited(dictation.stop());
    await settle(tester);
    expect(speech.mic.on, isFalse);
    expect(dictation.listening, isNull);
    expect(dictation.open, isTrue, reason: 'one is still translated');
    expect(waiting(), 'मैं यहाँ');
    engine.hold!.complete();
    await settle(tester);
    expect(field.text, 'en:मैं यहाँ');
    expect(dictation.open, isFalse);
    expect(engine.open, isEmpty, reason: 'nobody needs the translator');
  });

  testWidgets('stopped before anything was said, it is just over', (
    tester,
  ) async {
    await start(tester);
    unawaited(dictation.stop());
    await settle(tester);
    expect(dictation.open, isFalse);
    expect(field.text, '');
    expect(engine.untouched, isTrue);
  });

  testWidgets('it can begin again', (tester) async {
    await start(tester);
    await hear(tester, finished: 'एक।');
    unawaited(dictation.stop());
    await settle(tester);
    unawaited(dictation.start(hindi));
    await settle(tester);
    await hear(tester, finished: 'दो।');
    expect(field.text, 'en:एक। en:दो।');
  });

  testWidgets('words the engine takes back leave the pill', (tester) async {
    await start(tester);
    await hear(tester, open: 'मैं');
    await hear(tester);
    expect(waiting(), isEmpty);
    expect(dictation.listening, hindi);
  });

  testWidgets('after half a minute in which nothing was said it stops', (
    tester,
  ) async {
    await start(tester);
    await hear(tester, finished: 'एक।');
    await tester.pump(const Duration(seconds: 29));
    expect(dictation.listening, hindi);
    await tester.pump(const Duration(seconds: 2));
    await settle(tester);
    expect(dictation.open, isFalse);
  });

  testWidgets('in the background the microphone is off, and what was said '
      'still comes', (tester) async {
    await start(tester);
    await hear(tester, finished: 'मैं यहाँ');
    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await settle(tester);
    expect(speech.mic.on, isFalse);
    expect(field.text, 'en:मैं यहाँ');
    for (final s in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
  });

  testWidgets('the chat is closed: microphone and translator too, and '
      'nothing is written', (tester) async {
    unawaited(dictation.start(hindi));
    await settle(tester);
    engine.hold = Completer();
    await hear(tester, finished: 'एक।');
    expect(engine.open, hasLength(1));
    dictation.dispose();
    await settle(tester);
    expect(speech.mic.on, isFalse);
    expect(engine.open, isEmpty);
    engine.hold!.complete();
    await settle(tester);
    expect(field.text, '');
  });

  testWidgets('a microphone that is refused is said, and ML Kit is asked '
      'nothing', (tester) async {
    speech.mic.answer = MicStart.denied;
    await start(tester);
    expect(dictation.open, isFalse);
    expect(dictation.problem, DictationProblem.denied);
    expect(engine.untouched, isTrue);
  });

  testWidgets('an engine that fails half-way loses nothing that was '
      'said', (tester) async {
    await start(tester);
    await hear(tester, finished: 'मैं यहाँ');
    speech.engine.live!.addError(StateError('broken'));
    await settle(tester);
    expect(dictation.problem, DictationProblem.failed);
    expect(speech.mic.on, isFalse);
    expect(field.text, 'en:मैं यहाँ');
    expect(dictation.open, isFalse);
  });

  testWidgets('turned off in the middle, the rest goes in as it was '
      'said', (tester) async {
    await start(tester);
    engine.hold = Completer();
    await hear(tester, finished: 'एक।');
    await fake.dictation.change(
      fake.dictation.value.copyWith(mode: SpeechMode.sttOnly),
    );
    await settle(tester);
    expect(field.text, 'एक।');
    expect(engine.open, isEmpty);
  });
}
