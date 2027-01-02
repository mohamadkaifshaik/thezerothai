import 'dart:async';

import 'package:dzeroth/core/translation/translation_engine.dart';
import 'package:dzeroth/core/translation/translation_languages.dart';
import 'package:dzeroth/core/translation/translation_service.dart';
import 'package:dzeroth/core/translation/translation_settings.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes/fake_translation.dart';

TranslationLanguage _l(String code) => translationLanguageOf(code)!;
final _hi = _l('hi');
final _en = _l('en');
final _ta = _l('ta');

void main() {
  late FakeTranslation fake;
  late TranslationService service;
  late FakeTranslationEngine engine;

  void open({
    List<String> here = const ['hi', 'en', 'ta'],
    SpeechMode mode = SpeechMode.dual,
    bool noticed = true,
  }) {
    fake = FakeTranslation(here: here, mode: mode, noticed: noticed);
    service = fake.service;
    engine = fake.engine;
  }

  Future<String?> translate(
    String text, {
    TranslationLanguage? from,
    TranslationLanguage? to,
    bool Function()? wanted,
  }) => service.translate(
    text,
    from: from ?? _hi,
    to: to ?? _en,
    wanted: wanted ?? () => true,
  );

  Future<void> off() => fake.settings.change(
    fake.settings.value.copyWith(mode: SpeechMode.sttOnly),
  );

  test('one translator for all the texts of a pair', () async {
    open();
    expect(engine.untouched, isTrue, reason: 'nothing before the first text');
    expect(
      await Future.wait([translate('एक'), translate('दो'), translate('तीन')]),
      ['en:एक', 'en:दो', 'en:तीन'],
    );
    expect(engine.opened, hasLength(1));
    expect(engine.opened.single.texts, ['एक', 'दो', 'तीन']);
  });

  test('speech to text only: ML Kit is asked nothing', () async {
    open(mode: SpeechMode.sttOnly);
    expect(await translate('एक'), isNull);
    expect(engine.untouched, isTrue);
  });

  test('nor is it before the person was told about it', () async {
    open(noticed: false);
    expect(await translate('एक'), isNull);
    expect(engine.untouched, isTrue);
  });

  test('dictation turned on is enough, and turning either off closes '
      'it', () async {
    open(mode: SpeechMode.sttOnly);
    Future<void> dictation(SpeechMode mode) => fake.dictation.change(
      fake.dictation.value.copyWith(mode: mode, noticeAccepted: true),
    );
    await dictation(SpeechMode.dual);
    expect(await translate('एक'), 'en:एक');
    await fake.settings.change(
      fake.settings.value.copyWith(mode: SpeechMode.dual),
    );
    expect(engine.open, hasLength(1));
    await off();
    expect(engine.open, isEmpty, reason: 'reading was turned off');
    expect(await translate('दो'), 'en:दो', reason: 'dictation is still on');
    await dictation(SpeechMode.sttOnly);
    expect(engine.open, isEmpty);
    expect(await translate('तीन'), isNull);
  });

  test('who agreed for one of them agreed for both', () async {
    open(mode: SpeechMode.sttOnly, noticed: false);
    expect(service.noticeAccepted, isFalse);
    expect(await service.stored(), isEmpty);
    expect(engine.untouched, isTrue);
    await fake.dictation.change(
      fake.dictation.value.copyWith(noticeAccepted: true),
    );
    expect(service.noticeAccepted, isTrue);
    expect(await service.stored(), isNotEmpty);
  });

  test('another pair closes the translator before the next opens', () async {
    open();
    await translate('एक');
    await translate('एक', to: _ta);
    expect(
      [for (final t in engine.opened) (t.from, t.to, t.closed)],
      [('hi', 'en', true), ('hi', 'ta', false)],
    );
  });

  test('a missing model is said, never downloaded by itself', () async {
    open(here: const ['en']);
    await expectLater(
      translate('एक'),
      throwsA(
        isA<TranslationException>().having(
          (e) => e.problem,
          'problem',
          TranslationProblem.missing,
        ),
      ),
    );
    expect(engine.downloaded, isEmpty);
    expect(engine.opened, isEmpty, reason: 'the plugin would download it');
    expect(await service.missing(_hi, _en), [_hi]);
    expect(service.models.value['hi'], TranslationModel.absent);
    expect(service.models.value['en'], TranslationModel.ready);
  });

  test(
    'turned off in the middle: closed at once, and no late answer',
    () async {
      open();
      engine.hold = Completer();
      final first = translate('एक');
      final waiting = translate('दो');
      await pumpEventQueue();
      expect(engine.open, hasLength(1));
      await off();
      expect(engine.open, isEmpty);
      expect(await first, isNull);
      expect(await waiting, isNull);
      engine.hold!.complete();
      await pumpEventQueue();
      expect(engine.translated, ['एक']);
    },
  );

  test('it works again after it was closed, with a new translator', () async {
    open();
    await translate('एक');
    await service.close();
    expect(engine.open, isEmpty);
    expect(await translate('दो'), 'en:दो');
    expect(engine.opened, hasLength(2));
  });

  test('closed while it still looks for the models: none opens', () async {
    open();
    final asked = translate('एक');
    await service.close();
    expect(await asked, isNull);
    await pumpEventQueue();
    expect(engine.opened, isEmpty);
  });

  test('what nobody waits for any more is left out', () async {
    open();
    engine.hold = Completer();
    var wanted = true;
    final first = translate('एक');
    final second = translate('दो', wanted: () => wanted);
    await pumpEventQueue();
    wanted = false;
    engine.hold!.complete();
    expect(await first, 'en:एक');
    expect(await second, isNull);
    expect(engine.translated, ['एक']);
  });

  test('one text that fails does not stop the others', () async {
    open();
    engine.fails.add('एक');
    final first = translate('एक');
    final second = translate('दो');
    await expectLater(first, throwsA(isA<TranslationException>()));
    expect(await second, 'en:दो');
  });

  test('without work for two minutes it lets go of the memory', () {
    fakeAsync((async) {
      open();
      unawaited(translate('एक'));
      async.elapse(const Duration(seconds: 119));
      expect(engine.open, hasLength(1));
      unawaited(translate('दो'));
      async.elapse(const Duration(seconds: 119));
      expect(engine.open, hasLength(1), reason: 'it had work since');
      async.elapse(const Duration(seconds: 2));
      expect(engine.open, isEmpty);
    });
  });

  test('a text without an answer does not hold the others for ever', () {
    fakeAsync((async) {
      open();
      engine.hold = Completer();
      Object? problem;
      String? next;
      translate('एक').then<void>((_) {}, onError: (Object e) => problem = e);
      translate('दो').then((text) => next = text);
      async.elapse(const Duration(seconds: 29));
      engine.hold = null;
      expect(problem, isNull);
      async.elapse(const Duration(seconds: 2));
      expect(problem, isA<TranslationException>());
      expect(next, 'en:दो');
      expect(engine.opened.first.closed, isTrue);
    });
  });

  group('models', () {
    test('a download is told, and two who want it share it', () async {
      open(here: const ['en']);
      final told = <TranslationModel?>[];
      service.models.addListener(() => told.add(service.models.value['hi']));
      engine.downloading = Completer();
      final first = service.download([_hi]);
      final second = service.download([_hi]);
      await pumpEventQueue();
      expect(service.models.value['hi'], TranslationModel.downloading);
      engine.downloading!.complete();
      await Future.wait([first, second]);
      expect(engine.downloaded, ['hi']);
      expect(told.toSet().toList(), [
        TranslationModel.downloading,
        TranslationModel.ready,
      ]);
      expect(await translate('एक'), 'en:एक');
    });

    test('one that fails can be tried again', () async {
      open(here: const ['en']);
      engine.downloadFails = true;
      await expectLater(
        service.download([_hi]),
        throwsA(isA<TranslationException>()),
      );
      expect(service.models.value['hi'], TranslationModel.failed);
      engine.downloadFails = false;
      await service.download([_hi]);
      expect(service.models.value['hi'], TranslationModel.ready);
    });

    test('one that never ends is given up after ten minutes', () {
      fakeAsync((async) {
        open(here: const ['en']);
        engine.downloading = Completer();
        Object? problem;
        service
            .download([_hi])
            .then<void>((_) {}, onError: (Object e) => problem = e);
        async.elapse(const Duration(minutes: 11));
        expect(problem, isA<TranslationException>());
        expect(service.models.value['hi'], TranslationModel.failed);
      });
    });

    test('a download goes on when translation is turned off', () async {
      open(here: const ['en']);
      engine.downloading = Completer();
      final downloading = service.download([_hi]);
      await off();
      engine.downloading!.complete();
      await downloading;
      expect(service.models.value['hi'], TranslationModel.ready);
    });

    test('the stored ones are listed, and deleted after the translator let '
        'go of them', () async {
      open(here: const ['hi', 'en']);
      await translate('एक');
      expect(await service.stored(), [
        _hi,
      ], reason: 'English is part of ML Kit: it cannot be deleted');
      await service.delete(_hi);
      expect(engine.open, isEmpty);
      expect(engine.deleted, ['hi']);
      expect(service.models.value['hi'], TranslationModel.absent);
    });

    test('where there is no ML Kit, nothing is stored and nothing is '
        'asked', () async {
      open();
      engine.supported = false;
      expect(await service.stored(), isEmpty);
      expect(await translate('एक'), isNull);
      expect(engine.untouched, isTrue);
    });
  });
}
