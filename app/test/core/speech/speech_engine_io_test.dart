@TestOn('linux')
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dzeroth/core/speech/mic_samples.dart';
import 'package:dzeroth/core/speech/speech_engine.dart';
import 'package:dzeroth/core/speech/speech_engine_io.dart';
import 'package:dzeroth/core/speech/speech_languages.dart';
import 'package:dzeroth/core/speech/speech_pack_store.dart';
import 'package:dzeroth/core/speech/speech_packs.dart';
import 'package:flutter_test/flutter_test.dart';

/// The packs as `scripts/asr/fetch-models.sh` leaves them.
class _Models implements SpeechPackStore {
  _Models(this.folder);
  final String folder;

  @override
  Future<String?> locate(SpeechPack pack) async {
    final file = File('$folder/${pack.file.replaceFirst('.gz', '')}');
    return file.existsSync() ? file.path : null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Most of this needs the library built for this machine and the models:
///
///     DZ_ASR_LIB=<libdz_asr.so> DZ_ASR_MODELS=<folder> flutter test ...
///
/// `app/rust_asr/README.md` says how to get both.
void main() {
  final library = Platform.environment['DZ_ASR_LIB'];
  final models = Platform.environment['DZ_ASR_MODELS'];
  final skip = library == null || models == null ? 'no engine here' : false;
  final hindi = speechLanguageOf('hi')!;
  const said =
      'टेलीविज़न रिपोर्टों में प्लांट से निकलने वाला सफ़ेद धुआं दिखाया गया है.';

  Float32List sound() {
    final bytes = File('rust_asr/tests/data/hi.wav').readAsBytesSync();
    final data = ByteData.sublistView(bytes, 44);
    return Float32List.fromList([
      for (var i = 0; i + 1 < data.lengthInBytes; i += 2)
        data.getInt16(i, Endian.little) / 32768,
    ]);
  }

  test('without the library, speech is not supported', () async {
    final engine = IsolateSpeechEngine(
      _Models('/nowhere'),
      library: '/nowhere/libdz_asr.so',
    );
    expect(await engine.supported(), isFalse);
    await engine.release();
  });

  test('an engine that will not start is an error, not a wait', () async {
    final folder = Directory.systemTemp.createTempSync('speech');
    addTearDown(() => folder.deleteSync(recursive: true));
    for (final pack in kSpeechHelpers) {
      File('${folder.path}/${pack.file.replaceFirst('.gz', '')}')
          .writeAsStringSync('no model');
    }
    final engine = IsolateSpeechEngine(
      _Models(folder.path),
      library: '/nowhere/libdz_asr.so',
    );
    for (var i = 0; i < 2; i++) {
      await expectLater(
        engine.listen(Float32List(16)).timeout(const Duration(seconds: 5)),
        throwsA(isA<SpeechEngineException>()),
      );
    }
    await engine.release().timeout(const Duration(seconds: 5));
  });

  group('with the engine', () {
    late IsolateSpeechEngine engine;
    setUp(
      () => engine = IsolateSpeechEngine(_Models(models!), library: library),
    );
    tearDown(() => engine.release());

    test('it hears Hindi, and silence as nothing', () async {
      expect(await engine.supported(), isTrue);
      final heard = await engine.listen(sound());
      expect(heard.speechMs, greaterThan(3000));
      expect(heard.guesses.first.detectorCode, 'hi');
      final silence = await engine.listen(Float32List(96000));
      expect(silence.speechMs, 0);
      expect(silence.guesses, isEmpty);
    });

    test('it writes a recording down, and says how far it is', () async {
      final steps = await engine.transcribe(sound(), hindi).toList();
      expect(speechText(steps.last.words), said);
      expect(steps.last.done, 1);
    });

    test('silence gives no words, and ends', () async {
      final steps = await engine.transcribe(Float32List(96000), hindi).toList();
      expect(steps.last.words, isEmpty);
      expect(steps.last.done, 1);
    });

    test('a language whose pack is missing is an error', () async {
      await expectLater(
        engine.transcribe(sound(), speechLanguageOf('ja')!),
        emitsError(isA<SpeechEngineException>()),
      );
    });

    test('two at once both come out right, one after the other', () async {
      final both = await Future.wait<Object>([
        engine.transcribe(sound(), hindi).last,
        engine.transcribe(sound(), hindi).last,
        engine.listen(sound()),
      ]);
      expect(speechText((both[0] as SpeechProgress).words), said);
      expect(speechText((both[1] as SpeechProgress).words), said);
    });

    test('stopped in the middle, it is free for the next at once', () async {
      final clip = sound();
      final long = Float32List(clip.length * 40);
      for (var i = 0; i < 40; i++) {
        long.setAll(i * clip.length, clip);
      }
      final started = Completer<void>();
      final sub = engine.transcribe(long, hindi).listen((_) {
        if (!started.isCompleted) started.complete();
      });
      await started.future;
      final watch = Stopwatch()..start();
      await sub.cancel();
      expect(
        speechText((await engine.transcribe(clip, hindi).last).words),
        said,
      );
      expect(watch.elapsed, lessThan(const Duration(seconds: 6)));
    });

    test('it follows speech as it is said', () async {
      final clip = sound();
      Stream<Float32List> mic() async* {
        for (var at = 0; at < clip.length; at += 1600) {
          yield Float32List.sublistView(
            clip,
            at,
            at + 1600 > clip.length ? clip.length : at + 1600,
          );
        }
      }

      final heard = await engine.follow(mic(), hindi).toList();
      final words = [for (final h in heard) ...h.finished];
      expect(speechText(words).replaceAll('.', ''), said.replaceAll('.', ''));
      expect(heard.where((h) => h.open.isNotEmpty), isNotEmpty);
      expect(heard.last.open, isEmpty);
    });

    test('what is said while it is busy with a recording comes after it, and '
        'none of it is lost', () async {
      final clip = sound();
      final busy = engine.transcribe(clip, hindi).last;
      // It has the turn before the microphone goes on.
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final live = StreamController<Uint8List>.broadcast();
      final words = <SpeechWord>[];
      final done = engine
          .follow(samplesOf(live.stream), hindi)
          .forEach((h) => words.addAll(h.finished));
      // All of it is said before the engine can listen.
      final pcm = File('rust_asr/tests/data/hi.wav').readAsBytesSync();
      for (var at = 44; at < pcm.length; at += 3200) {
        live.add(
          Uint8List.sublistView(
            pcm,
            at,
            at + 3200 > pcm.length ? pcm.length : at + 3200,
          ),
        );
        await Future<void>.delayed(Duration.zero);
      }
      unawaited(live.close());
      expect(speechText((await busy).words), said);
      await done;
      expect(speechText(words).replaceAll('.', ''), said.replaceAll('.', ''));
    });

    test('it lets go of its memory when idle, and starts again', () async {
      final quick = IsolateSpeechEngine(
        _Models(models!),
        library: library,
        idle: const Duration(milliseconds: 50),
      );
      await quick.listen(sound());
      expect(quick.running, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 400));
      expect(quick.running, isFalse);
      expect((await quick.listen(sound())).speechMs, greaterThan(3000));
      await quick.release();
    });
  }, skip: skip);
}
