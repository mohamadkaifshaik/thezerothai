import 'dart:io';

import 'package:dzeroth/features/media/data/platform_video_transcoder.dart';
import 'package:dzeroth/features/media/data/video_conversion.dart';
import 'package:dzeroth/features/media/data/video_conversion_native.dart';
import 'package:dzeroth/features/media/domain/processing_cancellation.dart';
import 'package:dzeroth/features/media/domain/video_edit.dart';
import 'package:dzeroth/features/media/domain/video_transcoder.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';

class _FakeVideoTranscoder implements VideoTranscoder {
  final List<Duration> posterAttempts = [];
  bool transcodeCalled = false;
  bool captionCalled = false;
  VideoProbeResult probeResult = (
    width: 1280,
    height: 720,
    durationSeconds: 12.5,
  );

  @override
  Future<void> transcode({
    required String inputPath,
    required String outputPath,
    required ClipEdit edit,
    List<VideoOverlaySpec> overlays = const [],
    required ProcessingCancellation cancellation,
  }) async {
    transcodeCalled = true;
    await File(outputPath).writeAsBytes(Uint8List.fromList([0, 0, 0, 24, 102, 116, 121, 112]));
  }

  @override
  Future<VideoProbeResult> probe(String path) async => probeResult;

  @override
  Future<bool> extractPoster({
    required String inputPath,
    required String outputPath,
    required Duration at,
    int maxWidth = 480,
  }) async {
    posterAttempts.add(at);
    if (posterAttempts.length == 1 && at > Duration.zero) {
      return false;
    }
    await File(outputPath).writeAsBytes(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]));
    return true;
  }

  @override
  Future<void> extractCaptionAudio({
    required String inputPath,
    required String outputPath,
    required VideoAudioWindow window,
    required ProcessingCancellation cancellation,
  }) async {
    captionCalled = true;
    await File(outputPath).writeAsBytes(Uint8List.fromList('OggS'.codeUnits));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('convertClip delegates to VideoTranscoder and falls back poster timestamp', () async {
    final fake = _FakeVideoTranscoder();
    final temp = await Directory.systemTemp.createTemp('transcoder-test-');
    addTearDown(() => temp.delete(recursive: true));
    final input = await File('${temp.path}/in.mp4').writeAsBytes([1, 2, 3, 4]);

    final converted = await convertClip(
      XFile(input.path),
      ProcessingCancellation(),
      coverAt: const Duration(seconds: 5),
      transcoder: fake,
    );

    expect(fake.transcodeCalled, isTrue);
    expect(fake.posterAttempts, [
      const Duration(seconds: 5),
      const Duration(seconds: 4),
    ]);
    expect(clipDimensions(converted.metadata), (width: 1280, height: 720));
    expect(converted.poster, isNotEmpty);
    expect(converted.fullMd5, isNotEmpty);
  });

  test('extractCaptionSegments delegates each window to VideoTranscoder', () async {
    final fake = _FakeVideoTranscoder();
    final segments = await extractCaptionSegments(
      '/tmp/in.mp4',
      const [
        (start: Duration.zero, length: Duration(seconds: 30)),
        (start: Duration(seconds: 30), length: Duration(seconds: 20)),
      ],
      ProcessingCancellation(),
      transcoder: fake,
    );

    expect(fake.captionCalled, isTrue);
    expect(segments, hasLength(2));
  });

  test('MethodChannelVideoTranscoder maps probe and platform errors', () async {
    const channel = MethodChannel(MethodChannelVideoTranscoder.channelName);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'probe') {
            return {'width': 1080, 'height': 1920, 'durationSeconds': 8.2};
          }
          if (call.method == 'transcode') {
            throw PlatformException(code: 'transcode_failed', message: 'bad');
          }
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );

    final transcoder = MethodChannelVideoTranscoder(channel: channel);
    final probed = await transcoder.probe('/tmp/a.mp4');
    expect(probed, (width: 1080, height: 1920, durationSeconds: 8.2));

    await expectLater(
      transcoder.transcode(
        inputPath: '/tmp/a.mp4',
        outputPath: '/tmp/b.mp4',
        edit: const ClipEdit(),
        cancellation: ProcessingCancellation(),
      ),
      throwsA(isA<FormatException>()),
    );
  });
}
