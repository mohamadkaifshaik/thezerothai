import 'dart:io';

import 'package:dzeroth/features/media/data/video/video_conversion_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';

void main() {
  late Directory picker;

  setUp(() async {
    picker = await Directory.systemTemp.createTemp('picker-cache-');
  });

  tearDown(() async {
    if (await picker.exists()) await picker.delete(recursive: true);
  });

  test(
    'keeps a copy that outlives the picker cache, then deletes it',
    () async {
      final picked = await File('${picker.path}/VID_1.MOV')
          .writeAsBytes([1, 2, 3]);
      final kept = await keepPickedVideo(XFile(picked.path, name: 'VID_1.MOV'));
      expect(kept.path, endsWith('original.MOV'));
      await picker.delete(recursive: true);
      expect(await File(kept.path).readAsBytes(), [1, 2, 3]);

      await releasePickedVideo(kept);
      expect(await File(kept.path).parent.exists(), isFalse);
      // A second release is harmless.
      await releasePickedVideo(kept);
    },
  );

  test('an odd or missing extension becomes .mp4', () async {
    final picked = await File('${picker.path}/clip.v!d').writeAsBytes([1]);
    final kept = await keepPickedVideo(XFile(picked.path));
    expect(kept.path, endsWith('original.mp4'));
    await releasePickedVideo(kept);
  });

  test('never deletes a file it did not copy', () async {
    final other = await File('${picker.path}/mine.mp4').writeAsBytes([1]);
    await releasePickedVideo(XFile(other.path));
    expect(await other.exists(), isTrue);
  });
}
