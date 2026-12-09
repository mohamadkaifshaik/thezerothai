import 'dart:typed_data';

import 'package:dzeroth/features/media/data/video/video_artwork.dart';
import 'package:dzeroth/features/media/domain/edit_layer.dart';
import 'package:dzeroth/features/media/domain/video_edit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

const _range = (
  start: Duration(seconds: 2),
  end: Duration(seconds: 8),
  muted: false,
);

void main() {
  group('postedVideoFrame', () {
    test('keeps a clip that fits, floored to even sides', () {
      expect(postedVideoFrame(1280, 720), (width: 1280, height: 720));
      expect(postedVideoFrame(721, 405), (width: 720, height: 404));
    });

    test('fits a 4K clip into 1920 × 1920', () {
      expect(postedVideoFrame(3840, 2160), (width: 1920, height: 1080));
      // A portrait phone clip, rotation already applied by the probe.
      expect(postedVideoFrame(2160, 3840), (width: 1080, height: 1920));
    });

    test('never enlarges and refuses an empty size', () {
      expect(postedVideoFrame(320, 240), (width: 320, height: 240));
      expect(postedVideoFrame(0, 240), (width: 0, height: 0));
    });
  });

  group('renderVideoLayers', () {
    testWidgets('draws the text on a transparent PNG the size of the frame, '
        'centred, for the whole clip', (tester) async {
      final layers = (await tester.runAsync(
        () => renderVideoLayers(
          const VideoProject(
            range: _range,
            overlay: TextLayer('Hello', x: 0.25, y: 0.2),
          ),
          640,
          360,
        ),
      ))!;
      expect(layers, hasLength(1));
      final layer = layers.single;
      expect(layer.position, VideoTextPosition.center);
      expect((layer.start, layer.end), (null, null));
      final image = img.decodePng(layer.png)!;
      expect((image.width, image.height), (640, 360));
      // The text sits round (0.25, 0.2) of the frame; the far corner stays
      // transparent.
      expect(_alpha(image, 160, 72), greaterThan(0));
      expect(_alpha(image, 600, 340), 0);
    });

    testWidgets('times captions against the trimmed clip', (tester) async {
      final layers = (await tester.runAsync(
        () => renderVideoLayers(
          const VideoProject(
            range: _range,
            captions: [
              (
                start: Duration(seconds: 1),
                end: Duration(seconds: 3),
                text: 'a',
              ),
              (
                start: Duration(seconds: 9),
                end: Duration(seconds: 10),
                text: 'b',
              ),
            ],
          ),
          640,
          360,
        ),
      ))!;
      expect(layers, hasLength(1));
      expect(layers.single.position, VideoTextPosition.bottom);
      expect(layers.single.start, Duration.zero);
      expect(layers.single.end, const Duration(seconds: 1));
    });
  });

  group('VideoProject', () {
    test('compares by value, the cover image by identity', () {
      final cover = Uint8List(4);
      VideoProject make(Uint8List? image) => VideoProject(
        range: _range,
        overlay: const TextLayer('x'),
        captions: const [
          (start: Duration.zero, end: Duration(seconds: 1), text: 'c'),
        ],
        coverImage: image,
        labels: 3,
      );
      expect(make(cover), make(cover));
      expect(make(cover), isNot(make(Uint8List(4))));
      expect(make(null).hasLayers, isTrue);
      expect(const VideoProject(range: _range).hasLayers, isFalse);
    });

    test('copyWith can clear the overlay and cover', () {
      final project = VideoProject(
        range: _range,
        overlay: const TextLayer('x'),
        coverFrame: const Duration(seconds: 3),
      );
      final cleared = project.copyWith(
        overlay: () => null,
        coverFrame: () => null,
      );
      expect(cleared.overlay, isNull);
      expect(cleared.coverFrame, isNull);
      expect(cleared.range, _range);
    });
  });
}

int _alpha(img.Image image, int x, int y) => image.getPixel(x, y).a.toInt();
