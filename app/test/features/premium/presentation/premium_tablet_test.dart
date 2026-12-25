import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/router/shell_entries.dart';
import 'package:dzeroth/core/widgets/shell/app_nav_rail.dart';
import 'package:dzeroth/features/premium/presentation/premium_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/rigs/shells_harness.dart';
import '../../../support/rigs/tablet_modal_harness.dart' show openDialogRect;
import '../../../support/helpers/geometry.dart';

/// Plus from 600 dp: a dialog page `min(680, W - 48)` wide in the middle of the
/// window, the barrier over all of it (rail included). Push-only. Phones have
/// the full-screen dialog.

const _tablet = {...kShellFlags};

Future<ShellsApp> _open(
  WidgetTester tester, {
  required double width,
  double height = 900,
  Set<String> flags = _tablet,
  TextDirection textDirection = TextDirection.ltr,
  EdgeInsets padding = EdgeInsets.zero,
  double textScale = 1,
  String location = AppRouter.creatorStudioPath,
}) async {
  final app = await pumpShellsApp(
    tester,
    flags: flags,
    location: location,
    size: Size(width, height),
    textDirection: textDirection,
    padding: padding,
    textScale: textScale,
  );
  app.router.router.push(AppRouter.premiumPath, extra: kShellPushExtra);
  await tester.pumpAndSettle();
  expect(find.byType(PremiumDialog), findsOneWidget);
  return app;
}

void main() {
  setUpAll(() {
    // The shells exist in this build (`kVisibleShells`).
    expect(kVisibleShells, contains(ShellKind.premium));
  });

  group('the tablet layout: min(680, W - 48), in the middle of the window', () {
    for (final width in [600.0, 744.0, 839.0, 840.0, 1024.0, 1199.0]) {
      testWidgets('${width.toInt()}', (tester) async {
        await _open(tester, width: width);
        final dialog = openDialogRect(tester);
        final expected = width - 48 < 680 ? width - 48 : 680.0;
        expect(dialog.width, moreOrLessEquals(expected, epsilon: 0.5));
        expect(dialog.center.dx, moreOrLessEquals(width / 2));
        expectNoOverflow(tester);
      });
    }

    testWidgets('the barrier covers the rail: a tap on it closes the dialog '
        'and selects nothing', (tester) async {
      final app = await _open(tester, width: 1024);
      final rail = tester.getRect(find.byType(AppNavRail));
      await tester.tapAt(Offset(rail.center.dx, 200));
      await tester.pumpAndSettle();
      expect(find.byType(PremiumDialog), findsNothing);
      expect(app.path, AppRouter.creatorStudioPath);
    });

    testWidgets('RTL at 1024: in the middle too', (tester) async {
      await _open(tester, width: 1024, textDirection: TextDirection.rtl);
      final dialog = openDialogRect(tester);
      expect(dialog.width, 680);
      expect(dialog.center.dx, moreOrLessEquals(512));
    });

    for (final direction in TextDirection.values) {
      testWidgets('a landscape notch (44) and a status bar (32) at 700, '
          '${direction.name}: clear of both, still in the middle', (
        tester,
      ) async {
        await _open(
          tester,
          width: 700,
          padding: const EdgeInsets.only(left: 44, top: 32),
          textDirection: direction,
        );
        final dialog = openDialogRect(tester);
        expect(
          dialog.width,
          moreOrLessEquals(700 - 2 * (44 + 24), epsilon: 0.5),
        );
        expect(dialog.center.dx, moreOrLessEquals(350));
        expect(dialog.top, greaterThanOrEqualTo(32));
      });
    }

    for (final width in [600.0, 1024.0]) {
      testWidgets('text scale 2.0 at ${width.toInt()}: nothing overflows', (
        tester,
      ) async {
        await _open(tester, width: width, textScale: 2);
        expectNoOverflow(tester);
        final dialog = openDialogRect(tester);
        expect(dialog.bottom, lessThanOrEqualTo(900 - 24 + 0.5));
        expect(find.byTooltip('Close'), findsOneWidget);
      });
    }
  });

  group('the desktop layout: in the middle of the window', () {
    for (final (width, location) in [
      (1200.0, AppRouter.creatorStudioPath),
      (1440.0, AppRouter.creatorStudioPath),
      (1920.0, AppRouter.creatorStudioPath),
      (1440.0, AppRouter.settingsPath),
    ]) {
      testWidgets('${width.toInt()}, over $location: 680 wide', (tester) async {
        await _open(tester, width: width, location: location);
        final dialog = openDialogRect(tester);
        expect(dialog.width, 680);
        expect(dialog.center.dx, moreOrLessEquals(width / 2));
      });
    }

    testWidgets('widened from 1024 to 1440 while open', (tester) async {
      await _open(tester, width: 1024, location: AppRouter.settingsPath);

      tester.view.physicalSize = const Size(1440, 900);
      await tester.pumpAndSettle();

      expect(openDialogRect(tester).center.dx, moreOrLessEquals(720));
    });

    testWidgets('the barrier covers the rail: a tap there closes it and '
        'selects nothing', (tester) async {
      final app = await _open(tester, width: 1440);
      await tester.tapAt(
        tester.getCenter(
          find.descendant(
            of: find.byType(NavigationRail),
            matching: find.text('Home'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(PremiumDialog), findsNothing);
      expect(app.path, AppRouter.creatorStudioPath);
    });
  });

  group('phones: full screen', () {
    for (final width in [360.0, 599.0]) {
      testWidgets('${width.toInt()}: full screen', (tester) async {
        await _open(tester, width: width);
        expect(tester.getSize(find.byType(Dialog)).width, width);
      });
    }
  });
}
