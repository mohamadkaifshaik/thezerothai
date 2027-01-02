import 'package:dzeroth/core/translation/translation_engine.dart';
import 'package:dzeroth/core/translation/translation_engine_io.dart';
import 'package:dzeroth/core/translation/translation_languages.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

// The plugin's own Dart code, with the phone's side of its channel faked.

TranslationLanguage _l(String code) => translationLanguageOf(code)!;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('google_mlkit_on_device_translator');
  late List<MethodCall> calls;
  late Object? Function(MethodCall call) answer;

  setUp(() {
    calls = [];
    answer = (_) => null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return answer(call);
        });
  });

  test('building it asks nothing of ML Kit', () {
    MlKitTranslationEngine();
    expect(calls, isEmpty);
  });

  test('only Android has it: nowhere else is anything heard', () {
    expect(createPlatformTranslationEngine().supported, isFalse);
  });

  test('a download the person asked for does not wait for Wi-Fi', () async {
    answer = (_) => 'success';
    await MlKitTranslationEngine().download(_l('hi'));
    expect(calls.single.method, 'nlp#manageLanguageModelModels');
    expect(calls.single.arguments, {
      'task': 'download',
      'model': 'hi',
      'wifi': false,
    });
  });

  test('models are looked up and deleted by their code', () async {
    answer = (call) =>
        (call.arguments as Map)['task'] == 'check' ? true : 'success';
    final engine = MlKitTranslationEngine();
    expect(await engine.has(_l('fil')), isTrue);
    await engine.delete(_l('zh-Hant'));
    expect(
      [
        for (final c in calls)
          ((c.arguments as Map)['task'], (c.arguments as Map)['model']),
      ],
      [('check', 'tl'), ('delete', 'zh')],
    );
  });

  test('it translates between the two, and closes what it opened', () async {
    answer = (call) =>
        call.method == 'nlp#startLanguageTranslator' ? 'I am here.' : null;
    final translator = MlKitTranslationEngine().openTranslator(
      _l('hi'),
      _l('en'),
    );
    expect(calls, isEmpty, reason: 'nothing is loaded before the first text');
    expect(await translator.translate('मैं यहाँ हूँ।'), 'I am here.');
    final arguments = calls.single.arguments as Map;
    expect(
      (arguments['source'], arguments['target'], arguments['text']),
      ('hi', 'en', 'मैं यहाँ हूँ।'),
    );
    await translator.close();
    expect(calls.last.method, 'nlp#closeLanguageTranslator');
    expect((calls.last.arguments as Map)['id'], arguments['id']);
  });

  test('a failure says what did not work, and nothing of the text', () async {
    answer = (_) =>
        throw PlatformException(code: 'error', message: 'secret words, hi');
    final engine = MlKitTranslationEngine();
    for (final (work, problem) in [
      (() => engine.download(_l('hi')), TranslationProblem.download),
      (() => engine.delete(_l('hi')), TranslationProblem.failed),
      (() => engine.has(_l('hi')), TranslationProblem.failed),
      (
        () => engine.openTranslator(_l('hi'), _l('en')).translate('secret'),
        TranslationProblem.failed,
      ),
    ]) {
      try {
        await work();
        fail('it did not fail');
      } on TranslationException catch (e) {
        expect(e.problem, problem);
        expect('$e', isNot(contains('secret')));
        expect('$e', isNot(contains('hi')));
      }
    }
    answer = (_) => 'error';
    await expectLater(
      engine.download(_l('hi')),
      throwsA(isA<TranslationException>()),
      reason: 'the plugin answers some failures instead of throwing them',
    );
  });
}
