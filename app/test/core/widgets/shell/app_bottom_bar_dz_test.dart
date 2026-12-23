import 'dart:ui' show Tristate;

import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/widgets/shell/app_bottom_bar.dart';
import 'package:dzeroth/core/widgets/shell/app_nav_destination.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_badge.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/helpers/dz_finders.dart';
import '../../../support/rigs/theme_harness.dart';

const _home = AppNavDestination(
  icon: Icons.home_outlined,
  selectedIcon: Icons.home,
  label: 'Home',
  dzIcon: DzIcons.home,
  dzFilledWhenSelected: true,
);
const _search = AppNavDestination(
  icon: Icons.search,
  selectedIcon: Icons.manage_search,
  label: 'Explore',
  dzIcon: DzIcons.search,
);
const _plans = AppNavDestination(
  icon: Icons.track_changes,
  selectedIcon: Icons.adjust,
  label: 'Plans',
  dzIcon: DzIcons.plans,
);
const _bell = AppNavDestination(
  icon: Icons.notifications_none,
  selectedIcon: Icons.notifications,
  label: 'Notifications',
  barLabel: 'Alerts',
  dzIcon: DzIcons.bell,
  dzFilledWhenSelected: true,
  badgeLabel: '1',
  badgeSemanticLabel: 'New activity',
);
const _mail = AppNavDestination(
  icon: Icons.mail_outline,
  selectedIcon: Icons.mail,
  label: 'Messages',
  dzIcon: DzIcons.mail,
);
const _five = [_home, _search, _plans, _bell, _mail];

Future<void> _pump(
  WidgetTester tester, {
  int? selected = 0,
  ValueChanged<int>? onSelected,
  Brightness brightness = Brightness.light,
  bool disableAnimations = false,
  double width = 390,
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
  disableAnimations: disableAnimations,
);

final _pill = find.descendant(
  of: find.byType(AppFloatingBottomBar),
  matching: find.byType(Material),
);

void main() {
  testWidgets('the pill is 64 tall, inset 16, 14 above the bottom', (
    tester,
  ) async {
    await _pump(tester);
    final pill = tester.getRect(_pill.first);
    expect(pill.height, 64);
    expect(pill.left, 16);
    expect(pill.right, 390 - 16);
    expect(pill.bottom, 844 - 14);
    final material = tester.widget<Material>(_pill.first);
    expect(material.shape, const StadiumBorder());
    expect(material.color, AppColors.light.navBarSurface);
    expect(AppFloatingBottomBar.reservedHeight, 78);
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
    final dot = find.byType(AppUnreadDot);
    expect(dot, findsOneWidget);
    final widget = tester.widget<AppUnreadDot>(dot);
    expect(widget.color, AppPalette.phoneNavDot);
    expect(widget.ringColor, AppColors.light.navBarSurface);
    final glyph = tester.getRect(findDz(DzIcons.bell));
    expect(tester.getRect(dot).overlaps(glyph), isTrue);
    expect(tester.getCenter(dot).dx, greaterThan(glyph.center.dx));
    expect(tester.getCenter(dot).dy, lessThan(glyph.center.dy));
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
      AppFloatingBottomBar.fadeTime,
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
