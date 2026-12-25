import 'dart:ui' show Tristate;

import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/widgets/shell/app_bottom_bar.dart';
import 'package:dzeroth/core/widgets/shell/app_nav_destination.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_badge.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/helpers/contrast.dart';
import '../../../support/helpers/dz_finders.dart';
import '../../../support/rigs/theme_harness.dart';

const _home = AppNavDestination(
  label: 'Home',
  icon: DzIcons.home,
  fillWhenSelected: true,
);
const _search = AppNavDestination(label: 'Explore', icon: DzIcons.search);
const _plans = AppNavDestination(label: 'Plans', icon: DzIcons.plans);
const _bell = AppNavDestination(
  label: 'Notifications',
  shortLabel: 'Alerts',
  icon: DzIcons.bell,
  fillWhenSelected: true,
  badgeLabel: '1',
  badgeSemanticLabel: 'New activity',
);
const _mail = AppNavDestination(label: 'Messages', icon: DzIcons.mail);
const _five = [_home, _search, _plans, _bell, _mail];

Future<void> _pump(
  WidgetTester tester, {
  int? selected = 0,
  ValueChanged<int>? onSelected,
  Brightness brightness = Brightness.light,
  bool disableAnimations = false,
  double width = 390,
  double textScale = 1,
}) => pumpThemed(
  tester,
  Align(
    alignment: Alignment.bottomCenter,
    child: AppFloatingBottomBar(
      destinations: _five,
      selectedIndex: selected,
      onSelected: onSelected ?? (_) {},
    ),
  ),
  size: Size(width, 844),
  brightness: brightness,
  textScale: textScale,
  disableAnimations: disableAnimations,
);

/// The one shown [AppNewsDot]'s dot.
final _dot = find.descendant(
  of: find.byType(AppNewsDot),
  matching: find.byType(Container),
);

final _pill = find.descendant(
  of: find.byType(AppFloatingBottomBar),
  matching: find.byType(Material),
);

void main() {
  testWidgets('the pill is 64 tall, 12 from the sides and the bottom', (
    tester,
  ) async {
    await _pump(tester);
    final pill = tester.getRect(_pill.first);
    expect(pill.height, 64);
    expect(pill.left, 12);
    expect(pill.right, 390 - 12);
    expect(pill.bottom, 844 - 12);
    final material = tester.widget<Material>(_pill.first);
    expect(material.shape, const StadiumBorder());
    expect(material.color, AppColors.light.navBarSurface);
    expect(AppFloatingBottomBar.reservedHeight, 76);
  });

  testWidgets('draws the design icons, not the Material glyphs', (
    tester,
  ) async {
    await _pump(tester);
    for (final icon in [
      DzIcons.home,
      DzIcons.search,
      DzIcons.plans,
      DzIcons.bell,
      DzIcons.mail,
    ]) {
      expect(findDz(icon), findsOneWidget);
      expect(tester.getSize(findDz(icon)), const Size.square(23));
    }
    expect(find.byType(Icon), findsNothing);
  });

  testWidgets('every icon stands over its name, in cells wide enough to tap', (
    tester,
  ) async {
    await _pump(tester);
    for (final (icon, name) in [
      (DzIcons.home, 'Home'),
      (DzIcons.search, 'Explore'),
      (DzIcons.plans, 'Plans'),
      (DzIcons.bell, 'Alerts'),
      (DzIcons.mail, 'Messages'),
    ]) {
      final glyph = tester.getRect(findDz(icon));
      final label = tester.getRect(find.text(name));
      expect(label.top, greaterThan(glyph.bottom), reason: name);
      expect(label.center.dx, closeTo(glyph.center.dx, 0.6), reason: name);
    }
    final cells = find.descendant(
      of: find.byType(AppFloatingBottomBar),
      matching: find.byType(InkResponse),
    );
    for (var i = 0; i < 5; i++) {
      final size = tester.getSize(cells.at(i));
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
    }
  });

  testWidgets('only the selected item has the teal icon and name', (
    tester,
  ) async {
    await _pump(tester, selected: 2);
    final selected = AppColors.light.navBarSelected;
    final other = AppColors.light.navBarUnselected;
    expect(dzIconOf(tester, DzIcons.plans).color, selected);
    expect(tester.widget<Text>(find.text('Plans')).style!.color, selected);
    expect(dzIconOf(tester, DzIcons.home).color, other);
    expect(tester.widget<Text>(find.text('Home')).style!.color, other);
    // Only the house and the bell turn solid when selected.
    expect(paintedFill(tester, DzIcons.plans), 0);
  });

  testWidgets('Home is solid when selected, an outline otherwise', (
    tester,
  ) async {
    await _pump(tester, selected: 0);
    expect(dzIconOf(tester, DzIcons.home).fill, 1);
    await _pump(tester, selected: 1);
    expect(dzIconOf(tester, DzIcons.home).fill, 0);
  });

  testWidgets('semantics: items carry their names, selection, badge', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, selected: 1);
    expect(find.bySemanticsLabel('Home'), findsOneWidget);
    expect(find.bySemanticsLabel('Plans'), findsOneWidget);
    expect(find.bySemanticsLabel('Messages'), findsOneWidget);
    expect(find.bySemanticsLabel('Alerts, New activity'), findsOneWidget);
    final selected = tester.getSemantics(find.bySemanticsLabel('Explore'));
    expect(selected.flagsCollection.isSelected, Tristate.isTrue);
    expect(
      tester
          .getSemantics(find.bySemanticsLabel('Home'))
          .flagsCollection
          .isSelected,
      Tristate.isFalse,
    );
    handle.dispose();
  });

  testWidgets('the unread dot: red, ringed, on the top end of the icon', (
    tester,
  ) async {
    await _pump(tester);
    final dot = _dot;
    expect(dot, findsOneWidget);
    final look = tester.widget<Container>(dot).decoration! as BoxDecoration;
    expect(look.color, AppPalette.newsDot);
    expect((look.border! as Border).top.color, AppColors.light.navBarSurface);
    expect(tester.getSize(dot), const Size.square(9 + 2 * 2));
    final glyph = tester.getRect(findDz(DzIcons.bell));
    expect(tester.getRect(dot).overlaps(glyph), isTrue);
    expect(tester.getCenter(dot).dx, greaterThan(glyph.center.dx));
    expect(tester.getCenter(dot).dy, lessThan(glyph.center.dy));
    // The page itself shows what is new there.
    await _pump(tester, selected: 3);
    expect(dot, findsNothing);
  });

  testWidgets('a bottom safe area lifts the pill; the page takes the taps '
      'around it', (tester) async {
    final taps = <int>[];
    var under = 0;
    await pumpThemed(
      tester,
      MediaQuery(
        data: const MediaQueryData(
          size: Size(390, 844),
          padding: EdgeInsets.only(bottom: 34),
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => under++,
              ),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: AppFloatingBottomBar(
                destinations: _five,
                selectedIndex: 0,
                onSelected: taps.add,
              ),
            ),
          ],
        ),
      ),
      size: const Size(390, 844),
    );
    final pill = tester.getRect(_pill.first);
    expect(pill.bottom, 844 - 34 - 12);
    await tester.tapAt(Offset(6, pill.center.dy));
    await tester.tapAt(Offset(195, pill.bottom + 6));
    expect(under, 2);
    expect(taps, isEmpty);
    // Its own padding leaks nothing.
    await tester.tapAt(Offset(pill.left + 2, pill.center.dy));
    expect(under, 2);
    await tester.tapAt(pill.center);
    expect(taps, [2]);
  });

  testWidgets('at 2x text the bar keeps its height and shows every name', (
    tester,
  ) async {
    await _pump(tester, width: 320, textScale: 2);
    expect(tester.getSize(_pill.first).height, 64);
    expect(find.text('Messages'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('names read on the bar in both themes', () {
    for (final colors in [AppColors.light, AppColors.dark]) {
      for (final ink in [colors.navBarSelected, colors.navBarUnselected]) {
        expect(contrast(ink, colors.navBarSurface), greaterThanOrEqualTo(4.5));
      }
    }
  });

  testWidgets('tapping a cell selects it; the page below gets no tap', (
    tester,
  ) async {
    final taps = <int>[];
    await _pump(tester, onSelected: taps.add);
    await tester.tap(findDz(DzIcons.mail));
    await tester.tap(findDz(DzIcons.search));
    expect(taps, [4, 1]);
  });

  testWidgets('the bell fills when Alerts opens, at once under reduce motion', (
    tester,
  ) async {
    await _pump(tester, selected: 3);
    expect(dzIconOf(tester, DzIcons.bell).fill, 1);
    expect(
      dzIconOf(tester, DzIcons.bell).fillDuration,
      const Duration(milliseconds: 160),
    );
    await _pump(tester, selected: 0, disableAnimations: true);
    expect(dzIconOf(tester, DzIcons.bell).fillDuration, Duration.zero);
  });

  for (final width in [360.0, 390.0, 700.0, 1100.0]) {
    for (final brightness in Brightness.values) {
      testWidgets('lays out at $width dp (${brightness.name})', (tester) async {
        await _pump(tester, width: width, brightness: brightness);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
