import 'package:dzeroth/core/widgets/shell/app_nav_rail.dart';
import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/widgets/layout/responsive_scaffold.dart';
import 'package:dzeroth/core/widgets/shell/shell_fab.dart';
import 'package:dzeroth/core/widgets/shell/shell_geometry.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

/// `ShellGeometry.desktopColumnFor` against the column `ResponsiveScaffold`
/// really lays out at >= 1200 dp (D1): the formula is what dialogs and snack
/// bars centre on, so it must not drift from the layout it mirrors.

const _bodyKey = Key('desktop-body');

/// The rail destinations of the app's shell, longest labels included.
const _labels = [
  'Home',
  'Explore',
  'Notifications',
  'Messages',
  'Lists',
  'Communities',
  'Plans',
  'History',
  'Profile',
  'More',
];

Future<void> _pump(
  WidgetTester tester, {
  required double width,
  double height = 900,
  bool master = false,
  bool side = true,
  EdgeInsets padding = EdgeInsets.zero,
  TextDirection textDirection = TextDirection.ltr,
  double textScale = 1,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, height);
  final fake = FakeViewPadding(
    left: padding.left,
    top: padding.top,
    right: padding.right,
    bottom: padding.bottom,
  );
  tester.view.padding = fake;
  tester.view.viewPadding = fake;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(brightness: Brightness.light),
      builder: (context, child) =>
          Directionality(textDirection: textDirection, child: child!),
      home: ResponsiveScaffold(
        selectedIndex: 0,
        onDestinationSelected: (_) {},
        create: ShellFabAction(
          tooltip: 'New post',
          icon: DzIcons.compose,
          onPressed: () {},
        ),
        accountChipBuilder: (extended) => const SizedBox(height: 56),
        destinations: [
          for (final label in _labels)
            AppNavDestination(icon: DzIcons.hash, label: label),
        ],
        masterPane: master ? const SizedBox.expand() : null,
        sideColumn: side ? const SizedBox.expand() : null,
        body: const SizedBox.expand(key: _bodyKey),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Rect _formula(
  WidgetTester tester, {
  required double width,
  double height = 900,
  bool master = false,
  bool side = true,
  EdgeInsets padding = EdgeInsets.zero,
  TextDirection textDirection = TextDirection.ltr,
}) => ShellGeometry.desktopColumnFor(
  Size(width, height),
  padding,
  master: master ? AppSize.listPane : null,
  side: side,
  textDirection: textDirection,
);

/// The page's column: the page and the line on each side of it.
Rect _columnOf(WidgetTester tester) {
  final page = tester.getRect(find.byKey(_bodyKey));
  return Rect.fromLTRB(page.left - 1, page.top, page.right + 1, page.bottom);
}

void _expectRect(Rect actual, Rect expected) {
  expect(actual.left, closeTo(expected.left, 0.01), reason: '$actual');
  expect(actual.width, closeTo(expected.width, 0.01), reason: '$actual');
  expect(actual.top, closeTo(expected.top, 0.01), reason: '$actual');
  expect(actual.height, closeTo(expected.height, 0.01), reason: '$actual');
}

void main() {
  const widths = [1200.0, 1280.0, 1366.0, 1440.0, 1920.0];
  const slots = {
    'with the side column': (master: false, side: true),
    'with the master pane (Settings)': (master: true, side: true),
    'with neither': (master: false, side: false),
  };

  group('desktopColumnFor equals the rendered column', () {
    for (final direction in TextDirection.values) {
      for (final MapEntry(key: name, value: slot) in slots.entries) {
        for (final width in widths) {
          testWidgets('${width.toInt()} dp $name, ${direction.name}', (
            tester,
          ) async {
            await _pump(
              tester,
              width: width,
              master: slot.master,
              side: slot.side,
              textDirection: direction,
            );
            expect(
              tester.getSize(find.byType(AppNavRail)).width,
              AppSize.railExtended,
            );
            _expectRect(
              _columnOf(tester),
              _formula(
                tester,
                width: width,
                master: slot.master,
                side: slot.side,
                textDirection: direction,
              ),
            );
          });
        }
      }
    }

    for (final direction in TextDirection.values) {
      for (final MapEntry(key: name, value: slot) in slots.entries) {
        testWidgets('1440 dp $name, ${direction.name}, a 44 dp notch and a '
            '20 dp inset, status bar and home indicator', (tester) async {
          const padding = EdgeInsets.fromLTRB(44, 32, 20, 21);
          await _pump(
            tester,
            width: 1440,
            master: slot.master,
            side: slot.side,
            padding: padding,
            textDirection: direction,
          );
          _expectRect(
            _columnOf(tester),
            _formula(
              tester,
              width: 1440,
              master: slot.master,
              side: slot.side,
              padding: padding,
              textDirection: direction,
            ),
          );
        });
      }
    }

    for (final width in [1200.0, 1440.0]) {
      testWidgets('${width.toInt()} dp at text scale 2.0: the rail grows '
          'with its labels and the formula follows it', (tester) async {
        await _pump(tester, width: width, textScale: 2);
        _expectRect(
          _columnOf(tester),
          _formula(tester, width: width),
        );
      });
    }
  });

  group('desktopColumnFor values', () {
    test('1440, side column: 600 wide, 59 dp left of the window centre', () {
      final rect = ShellGeometry.desktopColumnFor(
        const Size(1440, 900),
        EdgeInsets.zero,
        side: true,
      );
      // Row: 256 + 600 + 374 = 1230, so 105 free on each end.
      expect(rect, const Rect.fromLTWH(105 + 256, 0, 600, 900));
      expect(720 - rect.center.dx, 59);
    });

    test('1200, master pane: the column is squeezed to 584', () {
      final rect = ShellGeometry.desktopColumnFor(
        const Size(1200, 900),
        EdgeInsets.zero,
        master: AppSize.listPane,
        side: true,
      );
      expect(rect, const Rect.fromLTWH(616, 0, 584, 900));
    });

    test('1440, master pane: list and detail take 974 together', () {
      final rect = ShellGeometry.desktopColumnFor(
        const Size(1440, 900),
        EdgeInsets.zero,
        master: AppSize.listPane,
        side: true,
      );
      expect(rect.width, 974 - 360);
    });

    test('right to left mirrors the row', () {
      final rect = ShellGeometry.desktopColumnFor(
        const Size(1440, 900),
        EdgeInsets.zero,
        side: true,
        textDirection: TextDirection.rtl,
      );
      expect(rect, const Rect.fromLTWH(1440 - 105 - 256 - 600, 0, 600, 900));
    });
  });
}
