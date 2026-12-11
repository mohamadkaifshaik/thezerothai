import 'dart:io';

import 'package:dzeroth/core/theme/deferred_fonts.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Serves files from `app/` (the working directory of `flutter test`) and
/// records what was asked for.
class _FileBundle extends CachingAssetBundle {
  final asked = <String>[];

  @override
  Future<ByteData> load(String key) async {
    asked.add(key);
    return ByteData.sublistView(await File(key).readAsBytes());
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('ready completes at once when nothing was started', () async {
    await deferredFontsReady().timeout(const Duration(milliseconds: 50));
  });

  test('every deferred face is a bundled asset, not in the font manifest', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final fonts = pubspec.substring(pubspec.indexOf('\n  fonts:'));
    final assets = pubspec.substring(
      pubspec.indexOf('\n  assets:'),
      pubspec.indexOf('\n  fonts:'),
    );
    for (final path in deferredFontFaces.values.expand((p) => p)) {
      expect(File(path).existsSync(), isTrue, reason: path);
      expect(assets, contains('- $path'), reason: path);
      expect(fonts, isNot(contains(path)), reason: path);
    }
  });

  test('start loads each face once and ready waits for it', () async {
    final bundle = _FileBundle();
    startDeferredFonts(bundle: bundle);
    startDeferredFonts(bundle: bundle);
    await deferredFontsReady();
    expect(
      bundle.asked..sort(),
      deferredFontFaces.values.expand((p) => p).toList()..sort(),
    );
  });
}
