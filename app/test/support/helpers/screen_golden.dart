import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_fonts.dart';

/// Whether whole-screen pictures are compared: on Linux only (text is drawn
/// differently elsewhere), on CI and with `SCREEN_GOLDENS=1`. To renew them on
/// Linux, from `app/`:
///
/// `SCREEN_GOLDENS=1 flutter test --update-goldens <file>`
///
/// Look at each changed picture before it is committed: a renewed picture
/// says that the new look is right.
bool get screenGoldensEnabled =>
    Platform.isLinux &&
    (Platform.environment['CI'] == 'true' ||
        Platform.environment['SCREEN_GOLDENS'] == '1');

/// The app's font and the icons, for a file of [expectScreenGolden] tests
/// (`setUpAll`). A character neither has, such as an emoji, is drawn as a box.
Future<void> loadScreenFonts() async {
  await loadAppFonts();
  final icons = FontLoader('MaterialIcons')
    ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
  await icons.load();
}

/// Compares the whole app with `goldens/[name].png` beside the test file;
/// does nothing where [screenGoldensEnabled] is false.
Future<void> expectScreenGolden(WidgetTester tester, String name) async {
  if (!screenGoldensEnabled) return;
  await expectLater(
    find.byType(WidgetsApp),
    matchesGoldenFile('goldens/$name.png'),
  );
}
