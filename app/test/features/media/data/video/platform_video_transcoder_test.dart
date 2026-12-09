import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dzeroth/features/media/data/video/platform_video_transcoder.dart';
import 'package:dzeroth/features/media/data/video/video_conversion.dart';
import 'package:dzeroth/features/media/data/video/video_conversion_native.dart';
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

  /// What the platform writes.
  List<int> output = [0, 0, 0, 24, 102, 116, 121, 112];

  @override
  Future<void> transcode({
    required String inputPath,
    required String outputPath,
    required ClipEdit edit,
    List<VideoOverlaySpec> overlays = const [],
    required ProcessingCancellation cancellation,
  }) async {
    transcodeCalled = true;
    await File(outputPath).writeAsBytes(Uint8List.fromList(output));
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

  test('the free space the muxer left is not uploaded, and the checksum is '
      'of what is', () async {
    List<int> box(String type, List<int> payload) => [
      ...[0, 0, (8 + payload.length) >> 8, (8 + payload.length) & 255],
      ...type.codeUnits,
      ...payload,
    ];
    // One track with one chunk, at [offset].
    List<int> moovAt(int offset) {
      const flags = [0, 0, 0, 0], count = [0, 0, 0, 1];
      final stco = box('stco', [
        ...flags,
        ...count,
        0,
        0,
        offset >> 8,
        offset & 255,
      ]);
      final stbl = box('stbl', stco);
      return box('moov', box('trak', box('mdia', box('minf', stbl))));
    }

    // ftyp 16, moov 60, free 1000, mdat: the sample at 1084.
    final ftyp = box('ftyp', 'isom\x00\x00\x02\x00'.codeUnits);
    final moov = moovAt(1084);
    final fake = _FakeVideoTranscoder()
      ..output = [
        ...ftyp,
        ...moov,
        ...box('free', List.filled(992, 0)),
        ...box('mdat', 'clip'.codeUnits),
      ];
    expect(ftyp.length + moov.length + 1000 + 8, 1084);
    final temp = await Directory.systemTemp.createTemp('transcoder-test-');
    addTearDown(() => temp.delete(recursive: true));
    final input = await File('${temp.path}/in.mp4').writeAsBytes([1, 2, 3, 4]);

    final converted = await convertClip(
      XFile(input.path),
      ProcessingCancellation(),
      transcoder: fake,
    );

    expect(converted.video, [
      ...ftyp,
      ...moovAt(84),
      ...box('mdat', 'clip'.codeUnits),
    ]);
    expect(converted.fullMd5, base64Encode(md5.convert(converted.video).bytes));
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
