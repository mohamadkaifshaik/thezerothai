import 'package:dzeroth/features/media/data/image/viewer_photo_io.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import '../../../../support/fixtures/media_fixtures.dart' show stubPhotoGallery;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('asJpeg keeps JPEG bytes as they are', () {
    final jpeg = img.encodeJpg(img.Image(width: 2, height: 2));
    expect(asJpeg(jpeg), jpeg);
  });

  test('asJpeg re-encodes a PNG as JPEG', () {
    final out = asJpeg(img.encodePng(img.Image(width: 2, height: 2)));
    expect(out.take(3), [0xFF, 0xD8, 0xFF]);
    expect(img.decodeJpg(out)!.width, 2);
  });

  test('asJpeg refuses bytes that are not an image', () {
    expect(() => asJpeg(Uint8List.fromList([1, 2, 3])), throwsFormatException);
  });

  test('save sends JPEG bytes to the gallery channel', () async {
    const channel = MethodChannel('dzeroth/photo_gallery');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await const DefaultViewerPhotoIo().save(
      img.encodePng(img.Image(width: 2, height: 2)),
    );

    expect(calls, hasLength(1));
    expect(calls.single.method, 'saveJpeg');
    expect((calls.single.arguments as Uint8List).take(3), [0xFF, 0xD8, 0xFF]);
  });

  test('canSave follows the channel', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    stubPhotoGallery(available: true);

    expect(await const DefaultViewerPhotoIo().canSave(), isTrue);
  });
}
