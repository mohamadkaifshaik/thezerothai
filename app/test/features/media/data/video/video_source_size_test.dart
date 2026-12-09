import 'dart:io';
import 'dart:typed_data';

import 'package:dzeroth/features/media/data/video/video_conversion.dart';
import 'package:dzeroth/features/media/data/video/video_conversion_native.dart';
import 'package:dzeroth/features/media/data/video/video_source.dart';
import 'package:dzeroth/features/media/domain/processing_cancellation.dart';
import 'package:dzeroth/features/media/domain/video_edit.dart';
import 'package:dzeroth/features/media/domain/video_transcoder.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';

/// Creates a file of [length] bytes without filling it: the size checks only
/// read the length.
Future<File> _sized(String path, int length) async {
  final file = File(path);
  final handle = await file.open(mode: FileMode.write);
  await handle.truncate(length);
  await handle.close();
  return file;
}

/// Writes an encoded clip of [outputBytes] bytes whatever the source is.
class _SizedTranscoder implements VideoTranscoder {
  _SizedTranscoder(this.outputBytes);

  final int outputBytes;
  String? transcodedFrom;

  @override
  Future<void> transcode({
    required String inputPath,
    required String outputPath,
    required ClipEdit edit,
    List<VideoOverlaySpec> overlays = const [],
    required ProcessingCancellation cancellation,
  }) async {
    transcodedFrom = inputPath;
    await _sized(outputPath, outputBytes);
  }

  @override
  Future<VideoProbeResult> probe(String path) async =>
      (width: 1920, height: 1080, durationSeconds: 12.5);

  @override
  Future<bool> extractPoster({
    required String inputPath,
    required String outputPath,
    required Duration at,
    int maxWidth = 480,
  }) async {
    await File(outputPath)
        .writeAsBytes(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]));
    return true;
  }

  @override
  Future<void> extractCaptionAudio({
    required String inputPath,
    required String outputPath,
    required VideoAudioWindow window,
    required ProcessingCancellation cancellation,
  }) async => throw UnimplementedError();
}

void main() {
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('source-size-');
  });

  tearDown(() async {
    await temp.delete(recursive: true);
  });

  test(
    'a source over 96 MiB is transcoded from disk when the clip is small',
    () async {
      final input = await _sized('${temp.path}/4k-long.mov', maxClipBytes + 1);
      final transcoder = _SizedTranscoder(1024);

      // Native takes any source length: no pre-encode refusal.
      await checkPickedSourceSize(XFile(input.path));
      final clip = await convertClip(
        XFile(input.path),
        ProcessingCancellation(),
        transcoder: transcoder,
      );

      expect(transcoder.transcodedFrom, input.path);
      expect(clip.video, hasLength(1024));
      expect(clip.poster, isNotEmpty);
    },
  );

  test(
    'an encoded clip over 96 MiB is refused with the trim message',
    () async {
      final input = await _sized('${temp.path}/clip.mov', 1024);

      await expectLater(
        convertClip(
          XFile(input.path),
          ProcessingCancellation(),
          transcoder: _SizedTranscoder(maxClipBytes + 1),
        ),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            clipTooLargeMessage,
          ),
        ),
      );
    },
  );
}
