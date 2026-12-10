import 'dart:io';
import 'dart:ui' as ui;

import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/features/calls/presentation/calls_screen.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_rings.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/helpers/app_fonts.dart';
import '../../../support/rigs/shells_harness.dart';

const _screenshots = bool.fromEnvironment('CALLS_SCREENSHOTS');

const _sizes = <String, Size>{
  'phone': Size(390, 844),
  'tablet': Size(1024, 768),
  'desktop': Size(1440, 900),
};

final _flags = {...kShellFlags};

Future<ShellsApp> _open(
  WidgetTester tester,
  Size size, {
  Brightness brightness = Brightness.light,
  double textScale = 1,
}) => pumpShellsApp(
  tester,
  location: AppRouter.callsPath,
  size: size,
  flags: _flags,
  brightness: brightness,
  textScale: textScale,
);

Future<void> _capture(WidgetTester tester, String name) async {
  if (!_screenshots) return;
  await tester.runAsync(() async {
    final image = await captureImage(tester.element(find.byType(MaterialApp)));
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('build/artifacts/calls/$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  // The build hides Calls and Advertise; these tests cover all four.
  setUp(useAllShells);

  if (_screenshots) {
    WidgetsApp.debugAllowBannerOverride = false;
    setUpAll(loadAppFonts);
  }

  for (final MapEntry(key: name, value: size) in _sizes.entries) {
    group('$name (${size.width.toInt()} dp)', () {
      testWidgets('the look', (tester) async {
        await _open(tester, size);
        expect(find.byType(CallsScreen), findsOneWidget);
        expect(find.text('COMING SOON'), findsOneWidget);
        final title = find.text('Calls are on the way.');
        expect(title, findsOneWidget);
        expect(find.text('Voice'), findsOneWidget);
        expect(find.text('Video'), findsOneWidget);
        final rings = find.byType(AppRings);
        expect(rings, findsOneWidget);
        final card = tester.getRect(rings);
        expect(card.height, 220);
        expect(tester.getRect(title).left, card.left);
        if (name == 'phone') {
          expect(card.topLeft, const Offset(20, 97));
          expect(card.width, 350);
          final button = tester.getRect(find.byType(TextButton));
          expect(button.width, 350);
          expect(button.height, greaterThanOrEqualTo(54));
          if (_screenshots) expect(button.top, 726);
        }
        expect(tester.takeException(), isNull);
      });

      testWidgets('Back leaves for Home', (tester) async {
        final app = await _open(tester, size);
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        expect(app.path, AppRouter.homePath);
      });
    });
  }

  testWidgets('phone, text scale 2.0: nothing overflows', (tester) async {
    await _open(tester, _sizes['phone']!, textScale: 2);
    expect(tester.takeException(), isNull);
  });

  group('screenshots', () {
    for (final brightness in Brightness.values) {
      for (final MapEntry(key: name, value: size) in _sizes.entries) {
        testWidgets('$name ${brightness.name}', (tester) async {
          await _open(tester, size, brightness: brightness);
          await _capture(tester, '$name-${brightness.name}');
          if (name == 'phone') {
            await tester.tap(find.text('Notify me when it’s ready'));
            await tester.pumpAndSettle();
            await _capture(tester, '$name-${brightness.name}-on');
          }
        }, skip: !_screenshots);
      }
    }
  });
}
