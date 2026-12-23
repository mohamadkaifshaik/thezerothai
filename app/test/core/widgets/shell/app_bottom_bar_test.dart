import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/widgets/shell/app_bottom_bar.dart';
import 'package:dzeroth/core/widgets/shell/app_nav_destination.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_badge.dart';

import '../../../support/helpers/ui_tooltip_finder.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/helpers/contrast.dart';
import '../../../support/helpers/geometry.dart';
import '../../../support/rigs/theme_harness.dart';

const _home = AppNavDestination(
  icon: Icons.home_outlined,
  selectedIcon: Icons.home,
  label: 'Home',
);
const _explore = AppNavDestination(
  icon: Icons.search,
  selectedIcon: Icons.manage_search,
  label: 'Explore',
);
const _plans = AppNavDestination(
  icon: Icons.event_outlined,
  selectedIcon: Icons.event,
  label: 'Plans',
);
const _alerts = AppNavDestination(
  icon: Icons.notifications_none,
  selectedIcon: Icons.notifications,
  label: 'Notifications',
  barLabel: 'Alerts',
);
const _messages = AppNavDestination(
  icon: Icons.mail_outline,
  selectedIcon: Icons.mail,
  label: 'Messages',
);

/// The five primaries of ADR-0034, in order.
const _five = [_home, _explore, _plans, _alerts, _messages];

/// Two cells.
const _two = [_home, _alerts];

final _pill = find.descendant(
  of: find.byType(AppFloatingBottomBar),
  matching: find.byType(Material),
);

const _underKey = Key('under');

/// The bar at the bottom of a [width] x 800 screen, over a full-screen
/// tappable page.
Future<void> _pump(
  WidgetTester tester, {
  List<AppNavDestination> destinations = _five,
  int? selected = 0,
  ValueChanged<int>? onSelected,
  VoidCallback? onUnderTap,
  double width = 360,
  double textScale = 1,
  Brightness brightness = Brightness.light,
  EdgeInsets safeArea = EdgeInsets.zero,
}) {
  final size = Size(width, 800);
  return pumpThemed(
    tester,
    MediaQuery(
      data: MediaQueryData(
        size: size,
        textScaler: TextScaler.linear(textScale),
        padding: safeArea,
        viewPadding: safeArea,
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              key: _underKey,
              behavior: HitTestBehavior.opaque,
              onTap: onUnderTap,
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: AppFloatingBottomBar(
              destinations: destinations,
              selectedIndex: selected,
              onSelected: onSelected ?? (_) {},
            ),
          ),
        ],
      ),
    ),
    size: size,
    brightness: brightness,
    textScale: textScale,
  );
}

Rect _cell(WidgetTester tester, String label) =>
    tester.getRect(find.bySemanticsLabel(RegExp('^$label')));

void main() {
  group('geometry', () {
    testWidgets('a 64dp pill, inset 16dp and 14dp above the bottom', (
      tester,
    ) async {
      await _pump(tester);

      final pill = tester.getRect(_pill);
      expect(pill.height, AppSize.floatingNavHeight);
      expect(pill.height, 64);
      expect(pill.left, 16);
      expect(pill.right, 360 - 16);
      expect(pill.bottom, 800 - 14);
    });

    testWidgets('the bottom safe area lifts the pill; the side insets stay', (
      tester,
    ) async {
      await _pump(tester, safeArea: const EdgeInsets.only(bottom: 34));

      final pill = tester.getRect(_pill);
      expect(pill.bottom, 800 - 34 - 14);
      expect(pill.left, 16);
      expect(pill.right, 344);
      expectSize(
        tester,
        find.byType(AppFloatingBottomBar),
        height: AppFloatingBottomBar.reservedHeight + 34,
      );
    });

    for (final brightness in Brightness.values) {
      testWidgets('navy with the nav bar shadow in ${brightness.name}', (
        tester,
      ) async {
        await _pump(tester, brightness: brightness);

        final material = tester.widget<Material>(_pill);
        expect(material.color, AppPalette.navy);
        expect(material.shape, const StadiumBorder());
        final shadow = tester.widget<DecoratedBox>(
          find.ancestor(of: _pill, matching: find.byType(DecoratedBox)).first,
        );
        expect(
          (shadow.decoration as ShapeDecoration).shadows,
          AppShadows.navBar,
        );
      });
    }

    for (final width in [320.0, 360.0, 599.0]) {
      testWidgets('five equal cells of at least 48dp at ${width.toInt()}dp', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        await _pump(tester, width: width);

        final cells = [
          for (final d in _five) _cell(tester, d.barLabel ?? d.label),
        ];
        for (final cell in cells) {
          expect(cell.width, closeTo(cells.first.width, 0.01));
          expect(cell.width, greaterThanOrEqualTo(48));
          expect(cell.height, greaterThanOrEqualTo(48));
        }
        for (var i = 1; i < cells.length; i++) {
          expect(cells[i].left, closeTo(cells[i - 1].right, 0.01));
        }
        handle.dispose();
      });
    }

    testWidgets('taps report the index of the cell', (tester) async {
      final taps = <int>[];
      await _pump(tester, onSelected: taps.add);

      await tester.tap(find.byIcon(Icons.mail_outline));
      await tester.tap(find.byIcon(Icons.home));
      expect(taps, [4, 0]);
    });
  });

  group('selection', () {
    testWidgets('the selected cell is the filled glyph in navBarSelected; '
        'the others are the outline in navBarUnselected', (tester) async {
      await _pump(tester, selected: 2);

      final selected = tester.widget<Icon>(find.byIcon(Icons.event));
      expect(selected.color, AppColors.light.navBarSelected);
      expect(find.byIcon(Icons.event_outlined), findsNothing);
      final other = tester.widget<Icon>(find.byIcon(Icons.home_outlined));
      expect(other.color, AppColors.light.navBarUnselected);
    });

    testWidgets('with no selection every glyph is the outline one', (
      tester,
    ) async {
      await _pump(tester, selected: null);

      for (final d in _five) {
        expect(find.byIcon(d.icon), findsOneWidget);
      }
      expect(find.byIcon(Icons.home), findsNothing);
    });

    testWidgets('cells are announced as a selected / unselected group', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, selected: 0);

      expect(
        tester.getSemantics(find.bySemanticsLabel('Home')),
        isSemantics(
          label: 'Home',
          isButton: true,
          isSelected: true,
          hasSelectedState: true,
          isInMutuallyExclusiveGroup: true,
          hasTapAction: true,
        ),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Explore')),
        isSemantics(
          label: 'Explore',
          isButton: true,
          isSelected: false,
          hasSelectedState: true,
          isInMutuallyExclusiveGroup: true,
          hasTapAction: true,
        ),
      );
      handle.dispose();
    });
  });

  group('names', () {
    for (final scale in [1.0, 2.0]) {
      testWidgets('x$scale: a short name in view, the full one in the '
          'tooltip', (tester) async {
        final handle = tester.ensureSemantics();
        await _pump(tester, destinations: _two, textScale: scale, selected: 1);

        expect(find.text('Home'), findsOneWidget);
        expect(find.text('Alerts'), findsOneWidget);
        expect(find.byUiTooltip('Home'), findsOneWidget);
        expect(find.byUiTooltip('Notifications'), findsOneWidget);
        expect(
          tester.getSemantics(find.bySemanticsLabel('Alerts')),
          isSemantics(
            label: 'Alerts',
            isButton: true,
            isSelected: true,
            hasSelectedState: true,
            isInMutuallyExclusiveGroup: true,
            hasTapAction: true,
          ),
        );
        // The pill keeps its height at every text scale.
        expect(tester.getRect(_pill).height, 64);
        expectNoOverflow(tester);
        handle.dispose();
      });
    }

    testWidgets('a custom tooltip wins over the label', (tester) async {
      await _pump(
        tester,
        textScale: 2,
        destinations: const [
          AppNavDestination(
            icon: Icons.home_outlined,
            selectedIcon: Icons.home,
            label: 'Home',
            tooltip: 'Your timeline',
          ),
        ],
      );

      expect(find.byUiTooltip('Your timeline'), findsOneWidget);
    });
  });

  group('badges', () {
    const unreadAlerts = AppNavDestination(
      icon: Icons.notifications_none,
      selectedIcon: Icons.notifications,
      label: 'Notifications',
      badgeLabel: '7',
      badgeSemanticLabel: '7 unread',
    );
    const unreadMessages = AppNavDestination(
      icon: Icons.mail_outline,
      selectedIcon: Icons.mail,
      label: 'Messages',
      badgeLabel: '3',
      badgeSemanticLabel: '3 unread conversations',
    );

    for (final brightness in Brightness.values) {
      testWidgets('news is a red dot, no digits, readable on navy in '
          '${brightness.name}', (tester) async {
        await _pump(
          tester,
          destinations: const [_home, unreadAlerts, unreadMessages],
          brightness: brightness,
        );

        final dots = find.byType(AppUnreadDot);
        expect(dots, findsNWidgets(2));
        expect(find.text('7'), findsNothing);
        expect(find.text('3'), findsNothing);
        expect(
          contrast(AppPalette.phoneNavDot, AppPalette.navy),
          greaterThanOrEqualTo(3),
        );
        final pill = tester.getRect(_pill);
        for (var i = 0; i < 2; i++) {
          final rect = tester.getRect(dots.at(i));
          expect(rect.top, greaterThanOrEqualTo(pill.top));
          expect(rect.bottom, lessThanOrEqualTo(pill.bottom));
        }
      });
    }

    testWidgets('the badge is spoken with the cell: "Messages, 3 unread '
        'conversations"', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(
        tester,
        destinations: const [_home, unreadAlerts, unreadMessages],
      );

      expect(
        find.bySemanticsLabel('Messages, 3 unread conversations'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Notifications, 7 unread'), findsOneWidget);
      // One node per cell: the badge is not announced a second time.
      expect(find.bySemanticsLabel('3 unread conversations'), findsNothing);
      expect(find.bySemanticsLabel('7 unread'), findsNothing);
      handle.dispose();
    });

    testWidgets('no badge without a badge label', (tester) async {
      await _pump(tester);

      expect(find.byType(AppUnreadDot), findsNothing);
    });
  });

  group('contrast on navy', () {
    for (final colors in [AppColors.light, AppColors.dark]) {
      test('glyphs in ${colors == AppColors.dark ? 'dark' : 'light'}'
          ' are AA', () {
        expect(colors.navBarSurface, AppPalette.navy);
        expect(colors.navBarUnselected, AppPalette.mutedOnDark);
        // 7.15: the unselected glyph and its name (>= 4.5).
        expect(
          contrast(colors.navBarUnselected, colors.navBarSurface),
          closeTo(7.15, 0.05),
        );
        expect(
          contrast(colors.navBarSelected, colors.navBarSurface),
          greaterThanOrEqualTo(4.5),
        );
      });
    }
  });

  group('hit testing around the pill', () {
    testWidgets('the page stays tappable beside and below the pill', (
      tester,
    ) async {
      var under = 0;
      final taps = <int>[];
      await _pump(tester, onUnderTap: () => under++, onSelected: taps.add);

      final pill = tester.getRect(_pill);
      // Left and right of the pill, in its row.
      await tester.tapAt(Offset(10, pill.center.dy));
      await tester.tapAt(Offset(350, pill.center.dy));
      // The 14dp strip under it.
      await tester.tapAt(Offset(180, pill.bottom + 7));
      expect(under, 3);
      expect(taps, isEmpty);

      // The pill itself takes the tap.
      await tester.tapAt(pill.center);
      expect(under, 3);
      expect(taps, [2]);
    });

    testWidgets('the padding of the pill does not leak taps to the page', (
      tester,
    ) async {
      var under = 0;
      await _pump(tester, onUnderTap: () => under++);

      final pill = tester.getRect(_pill);
      await tester.tapAt(Offset(pill.left + 2, pill.center.dy));
      expect(under, 0);
    });
  });

  group('matrix', () {
    forEachThemeAndWidth(
      'fits with 48dp cells',
      (tester, env) async {
        final handle = tester.ensureSemantics();
        await _pump(
          tester,
          width: env.size.width,
          brightness: env.brightness,
          textScale: env.textScale,
          destinations: const [
            _home,
            _explore,
            _plans,
            AppNavDestination(
              icon: Icons.notifications_none,
              selectedIcon: Icons.notifications,
              label: 'Notifications',
              badgeLabel: '7',
              badgeSemanticLabel: '7 unread',
            ),
            AppNavDestination(
              icon: Icons.mail_outline,
              selectedIcon: Icons.mail,
              label: 'Messages',
              badgeLabel: '99+',
              badgeSemanticLabel: '99+ unread conversations',
            ),
          ],
        );

        expectNoOverflow(tester);
        for (final label in ['Home', 'Explore', 'Plans']) {
          final cell = _cell(tester, label);
          expect(cell.width, greaterThanOrEqualTo(48));
          expect(cell.height, greaterThanOrEqualTo(48));
        }
        handle.dispose();
      },
      // The shared widths (the shell only mounts the bar below 600 dp, so
      // the narrowest phone and the last phone width are added).
      widths: {320.0, ...kRedesignWidths, ...kMatrixWidths, 599.0}.toList(),
      textScales: kMatrixTextScalesLarge,
    );
  });

  test('the legacy bar keeps its 56dp token', () {
    expect(AppSize.bottomNav, 56);
    // The Dz artboards: 64 tall, 16 inset, 14 above the bottom (was 66 / 20 /
    // 24, reserved 90).
    expect(AppSize.floatingNavHeight, 64);
    expect(AppSize.floatingNavInset, 16);
    expect(AppSize.floatingNavBottom, 14);
    expect(AppFloatingBottomBar.reservedHeight, 78);
  });
}
