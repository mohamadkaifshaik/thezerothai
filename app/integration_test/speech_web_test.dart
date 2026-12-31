// Web only: a pack is downloaded, checked, kept and used in a real browser.
//   make speech-web
//   bash scripts/asr/fetch-models.sh <folder>      (both from the repo root)
//   node app/integration_test/support/serve_models.mjs <folder> 8392 &
//   cd app && flutter drive --driver=test_driver/integration_test.dart
//     --target=integration_test/speech_web_test.dart -d web-server
//     --browser-name=chrome --driver-port=<port> --headless
//     --dart-define=SPEECH_MODELS=http://localhost:8392/

import 'package:dzeroth/core/speech/speech_audio.dart';
import 'package:dzeroth/core/speech/speech_engine.dart';
import 'package:dzeroth/core/speech/speech_languages.dart';
import 'package:dzeroth/core/speech/speech_pack_downloader.dart';
import 'package:dzeroth/core/speech/speech_pack_store.dart';
import 'package:dzeroth/core/speech/speech_pack_store_factory_io.dart'
    if (dart.library.js_interop) 'package:dzeroth/core/speech/speech_pack_store_factory_web.dart';
import 'package:dzeroth/core/speech/speech_packs.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';

const _models = String.fromEnvironment('SPEECH_MODELS');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  group('speech in the browser', skip: !kIsWeb || _models.isEmpty, () {
    final hindi = speechLanguageOf('hi')!;
    final packs = [...kSpeechHelpers, speechPackOf(hindi)];
    final store = createPlatformSpeechPackStore();
    final server = Uri.parse(_models.isEmpty ? 'http://localhost/' : _models);

    SpeechPackDownloader downloader([Uri? from]) => SpeechPackDownloader(
      store: store,
      base: from ?? server,
      client: http.Client(),
    );

    testWidgets('a damaged file is not kept', (tester) async {
      await tester.runAsync(() async {
        for (final key in (await store.installed()).keys) {
          await store.delete(key);
        }
        await expectLater(
          downloader(server.resolve('damaged/')).install(kSpeechFinder).drain(),
          throwsA(
            isA<SpeechPackException>().having(
              (e) => e.problem,
              'problem',
              SpeechPackProblem.damaged,
            ),
          ),
        );
        expect(await store.installed(), isEmpty);
      });
    });

    testWidgets('packs are downloaded with their progress, and a Hindi '
        'recording is written down', (tester) async {
      await tester.runAsync(() async {
        final engine = createSpeechEngine(store);
        expect(await engine.supported(), isTrue);
        for (final pack in packs) {
          final progress = await downloader().install(pack).toList();
          expect(progress.last, 1);
          if (pack.bytes > 10000000) expect(progress.length, greaterThan(5));
        }
        expect(
          (await store.installed()).keys,
          unorderedEquals([for (final pack in packs) pack.key]),
        );

        final wav = (await http.get(server.resolve('hi.wav'))).bodyBytes;
        final pcm = await createSpeechAudio().ofBytes(wav, 'audio/wav');
        expect(pcm.length / 16000, closeTo((wav.length - 44) / 32000, 0.1));
        final heard = await engine.listen(pcm);
        expect(heard.guesses.first.detectorCode, 'hi');
        final time = Stopwatch()..start();
        final written = await engine.transcribe(pcm, hindi).last;
        expect(
          speechText(written.words),
          'टेलीविज़न रिपोर्टों में प्लांट से निकलने वाला सफ़ेद धुआं दिखाया '
          'गया है.',
        );
        debugPrint('speech: ${time.elapsedMilliseconds} ms');

        // Its memory is given back; it starts again by itself.
        await engine.release();
        expect((await engine.listen(pcm)).speechMs, greaterThan(1000));
        await expectLater(
          engine.transcribe(Float32List(16000), speechLanguageOf('ta')!),
          emitsError(isA<SpeechEngineException>()),
        );
        await engine.release();
      });
    }, timeout: const Timeout(Duration(minutes: 3)));

    testWidgets('the sound of a part of a video', (tester) async {
      await tester.runAsync(() async {
        const second = Duration(seconds: 1);
        final audio = createSpeechAudio();
        final clip = '${server.resolve('feed-clip.mp4')}';
        final pcm = await audio.ofSource(clip, start: second, length: second);
        expect(pcm.length, closeTo(16000, 1200));
        expect(pcm.every((x) => x.isFinite && x.abs() <= 1.01), isTrue);
        await expectLater(
          audio.ofSource(
            clip,
            start: Duration.zero,
            length: second,
            cancelled: Future.value(),
          ),
          throwsA(isA<SpeechAudioException>()),
        );
        await expectLater(
          audio.ofSource(
            '${server.resolve('hi.wav')}',
            start: Duration.zero,
            length: second,
          ),
          throwsA(isA<SpeechAudioException>()),
        );
      });
    });

    testWidgets('hours of silence in a small file are read for ten minutes, '
        'whoever recorded it', (tester) async {
      await tester.runAsync(() async {
        const tenMinutes = 10 * 60 * 16000;
        final audio = createSpeechAudio();
        // A frame of silence of our Android app's recordings: 64 ms in 13 bytes.
        const frame = [
          0xff, 0xf1, 0x60, 0x40, 0x01, 0xbf, 0xfc, //
          0x00, 0xc8, 0x00, 0x80, 0x23, 0x80,
        ];
        final hour = Uint8List.fromList([
          for (var i = 0; i < 56250; i++) ...frame,
        ]);
        final aac = await audio.ofBytes(hour, 'audio/aac');
        expect(aac.length, inInclusiveRange(tenMinutes - 4000, tenMinutes));

        // The same as a WAV, which goes through FFmpeg as a browser's own
        // recordings do: 12 minutes of 8 kHz in 8 bits.
        const samples = 12 * 60 * 8000;
        final header = ByteData(44)
          ..setUint32(0, 0x52494646)
          ..setUint32(4, 36 + samples, Endian.little)
          ..setUint32(8, 0x57415645)
          ..setUint32(12, 0x666d7420)
          ..setUint32(16, 16, Endian.little)
          ..setUint16(20, 1, Endian.little)
          ..setUint16(22, 1, Endian.little)
          ..setUint32(24, 8000, Endian.little)
          ..setUint32(28, 8000, Endian.little)
          ..setUint16(32, 1, Endian.little)
          ..setUint16(34, 8, Endian.little)
          ..setUint32(36, 0x64617461)
          ..setUint32(40, samples, Endian.little);
        final wav = Uint8List(44 + samples)
          ..fillRange(44, 44 + samples, 128)
          ..setAll(0, header.buffer.asUint8List());
        final heard = await audio.ofBytes(wav, 'audio/wav');
        expect(heard.length, closeTo(tenMinutes, 4000));
      });
    }, timeout: const Timeout(Duration(minutes: 2)));

    testWidgets('sound that is none fails', (tester) async {
      await tester.runAsync(
        () => expectLater(
          createSpeechAudio().ofBytes(Uint8List(100), 'audio/aac'),
          throwsA(isA<SpeechAudioException>()),
        ),
      );
    });
  });
}
