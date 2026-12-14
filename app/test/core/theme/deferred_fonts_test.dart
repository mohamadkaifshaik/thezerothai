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

  test('no deferred family is a family the font manifest declares', () {
    // A FontLoader for a declared family replaces it on Android and iOS: a
    // deferred Inter Italic once turned all Inter text italic.
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final fonts = pubspec.substring(pubspec.indexOf('\n  fonts:'));
    final declared = RegExp(r'- family: (\S+)')
        .allMatches(fonts)
        .map((m) => m.group(1))
        .toSet();
    expect(declared, contains('Inter'));
    expect(declared, isNot(contains('PlusJakartaSans')), reason: 'not bundled');
    for (final family in deferredFontFaces.keys) {
      expect(declared, isNot(contains(family)), reason: family);
    }
  });

  test('italic faces are declared as italic in the font manifest', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final fonts = pubspec.substring(pubspec.indexOf('\n  fonts:'));
    for (final face in ['Inter-Italic.ttf']) {
      expect(
        fonts,
        matches(
          RegExp(
            '- asset: assets/fonts/${RegExp.escape(face)}\\s+style: italic',
          ),
        ),
        reason: face,
      );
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
