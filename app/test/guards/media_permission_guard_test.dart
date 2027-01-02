// guards: The Android app asks for no access to the photo library. Google Play
// grants broad access (READ_MEDIA_IMAGES, READ_MEDIA_VIDEO) only to apps the
// system photo picker cannot serve, and a release that asks for it without
// such a reason is refused. Posts, messages and profile photos all use the
// picker, which needs no permission.
//
// photo_manager (the iPhone's strip of recent photos) merges
// READ_EXTERNAL_STORAGE into the Android manifest, so the app's own manifest
// has to take it out again.
//
// Run from app/ (as `flutter test` does).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'telemetry_scan.dart';

const _mediaPermissions = [
  'android.permission.READ_MEDIA_IMAGES',
  'android.permission.READ_MEDIA_VIDEO',
  'android.permission.READ_MEDIA_AUDIO',
  'android.permission.READ_MEDIA_VISUAL_USER_SELECTED',
  'android.permission.READ_EXTERNAL_STORAGE',
  'android.permission.WRITE_EXTERNAL_STORAGE',
  'android.permission.MANAGE_EXTERNAL_STORAGE',
];

Iterable<String> _tags(String manifest) =>
    RegExp(r'<uses-permission[^>]*>')
        .allMatches(stripXmlComments(manifest))
        .map((m) => m.group(0)!);

/// `<uses-permission>` tags (comments ignored) that ask for the library.
List<String> mediaPermissionTags(String manifest) => [
  for (final tag in _tags(manifest))
    if (_mediaPermissions.any((p) => tag.contains('"$p"')) &&
        !tag.contains('tools:node="remove"'))
      tag,
];

void main() {
  test('the scanner finds a permission, not a comment or a removal', () {
    const images =
        '<uses-permission android:name="android.permission.READ_MEDIA_IMAGES"/>';
    expect(mediaPermissionTags(images), hasLength(1));
    expect(mediaPermissionTags('<!-- $images -->'), isEmpty);
    expect(
      mediaPermissionTags(
        '<uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" tools:node="remove"/>',
      ),
      isEmpty,
    );
  });

  test('no Android manifest asks for the photo library', () {
    for (final variant in ['main', 'debug', 'profile']) {
      final path = 'android/app/src/$variant/AndroidManifest.xml';
      expect(
        mediaPermissionTags(File(path).readAsStringSync()),
        isEmpty,
        reason: path,
      );
    }
  });

  test("the storage permission photo_manager merges in is taken out", () {
    final main = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(
      _tags(main).where(
        (tag) =>
            tag.contains('"android.permission.READ_EXTERNAL_STORAGE"') &&
            tag.contains('tools:node="remove"'),
      ),
      hasLength(1),
    );
  });
}
