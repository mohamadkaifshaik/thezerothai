import 'dart:io';
import 'dart:ui' as ui;

import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/widgets/states/splash_screen.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_seats.dart';
import 'package:dzeroth/shared/widgets/primitives/display/dz_mark.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _screenshots = bool.fromEnvironment('SPLASH_SCREENSHOTS');

void main() {
  setUpAll(() async {
    if (!_screenshots) return;
    final font = FontLoader('Roboto')
      ..addFont(
        File('${Platform.environment['WINDIR']}/Fonts/arial.ttf')
            .readAsBytes()
            .then(ByteData.sublistView),
      );
    await font.load();
  });

  Future<void> open(
    WidgetTester tester, {
    Brightness brightness = Brightness.light,
    Size size = const Size(390, 844),
    double textScale = 1,
    bool reducedMotion = false,
    GlobalKey? captureKey,
    bool settleLoader = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(brightness: brightness),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: reducedMotion,
          ),
          child: child!,
        ),
        home: RepaintBoundary(key: captureKey, child: const SplashScreen()),
      ),
    );
    // The seats deliberately never settle. It shows after a delay
    // (a slow start); most tests want it on screen.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    if (settleLoader) {
      await tester.pump(AppAuthLayout.splashLoaderDelay);
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  for (final brightness in Brightness.values) {
    for (final size in const [
      Size(360, 640),
      Size(390, 844),
      Size(768, 1024),
      Size(1440, 900),
      Size(2560, 1080),
      Size(320, 240),
    ]) {
      testWidgets('${brightness.name} splash fits ${size.width}x${size.height}', (
        tester,
      ) async {
        final key = GlobalKey();
        await open(
          tester,
          brightness: brightness,
          size: size,
          textScale: size.height < 300 ? 2 : 1,
          captureKey: key,
        );
        final loader = find.bySemanticsLabel('Loading DZEROTH');
        await tester.ensureVisible(find.text('DZEROTH'));
        await tester.ensureVisible(loader);
        await tester.pump();
        expect(tester.takeException(), isNull);
        final bounds = tester.getRect(loader);
        expect(bounds.bottom, lessThanOrEqualTo(size.height));
        expect(bounds.top, greaterThanOrEqualTo(0));
        if (_screenshots && (size.width == 390 || size.width == 1440)) {
          final boundary =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          await tester.runAsync(() async {
            final image = await boundary.toImage();
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            final file = File(
              'build/artifacts/splash/${brightness.name}_${size.width.toInt()}.png',
            );
            await file.parent.create(recursive: true);
            await file.writeAsBytes(bytes!.buffer.asUint8List());
            image.dispose();
          });
        }
      });
    }
  }

  testWidgets(
    'loading has one accessible announcement and reduced motion is static',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await open(tester, reducedMotion: true);
      expect(find.bySemanticsLabel('Loading DZEROTH'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      for (var i = 0; i < 4; i++) {
        expect(tester.widget<AppSeats>(find.byType(AppSeats)).taken, 2);
        await tester.pump(const Duration(milliseconds: 400));
      }
      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);
      semantics.dispose();
    },
  );

  testWidgets('navy in both appearances, like the launch screens', (
    tester,
  ) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(
      MaterialApp(
        theme: appLightTheme,
        darkTheme: appDarkTheme,
        themeMode: ThemeMode.system,
        home: const SplashScreen(),
      ),
    );
    await tester.pump();
    Color? background() =>
        tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor;
    expect(background(), AppPalette.navy);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(background(), AppPalette.navy);
  });

  for (final size in const [Size(390, 844), Size(768, 1024), Size(1440, 900)]) {
    testWidgets('${size.width.toInt()} splash look', (tester) async {
      await open(tester, size: size, settleLoader: false);
      // The mark is centred on the window at the launch screens' size, so
      // the native-to-Flutter hand-off does not move it.
      final mark = tester.getRect(find.byType(DzMark));
      expect(mark.width, AppAuthLayout.splashMark);
      expect(mark.center.dx, moreOrLessEquals(size.width / 2, epsilon: .5));
      expect(mark.center.dy, moreOrLessEquals(size.height / 2, epsilon: .5));
      final wordmark = tester.getRect(find.text('DZEROTH'));
      expect(wordmark.top, greaterThan(mark.bottom));
      expect(wordmark.center.dx, moreOrLessEquals(size.width / 2, epsilon: 1));
      expect(find.text('Zero distance.'), findsNothing);
      // A fast start never shows the loader.
      expect(find.bySemanticsLabel('Loading DZEROTH'), findsNothing);
      await tester.pump(AppAuthLayout.splashLoaderDelay);
      await tester.pump(const Duration(milliseconds: 300));
      final loader = tester.getRect(find.bySemanticsLabel('Loading DZEROTH'));
      expect(loader.top, greaterThan(wordmark.bottom));
      expect(loader.center.dx, moreOrLessEquals(size.width / 2, epsilon: 1));
      // They fill one after the other: none, one, two, three.
      int taken() => tester.widget<AppSeats>(find.byType(AppSeats)).taken;
      final seen = <int>{};
      for (var i = 0; i < 8; i++) {
        seen.add(taken());
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(seen, {0, 1, 2, 3});
    });
  }
}
