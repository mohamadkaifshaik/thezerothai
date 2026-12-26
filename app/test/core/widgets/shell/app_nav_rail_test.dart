import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/widgets/shell/app_nav_rail.dart';
import 'package:dzeroth/core/widgets/shell/shell_fab.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_badge.dart';
import 'package:dzeroth/shared/widgets/primitives/display/dz_mark.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/helpers/app_fonts.dart';
import '../../../support/helpers/dz_finders.dart';
import '../../../support/helpers/ui_tooltip_finder.dart';
import '../../../support/helpers/geometry.dart';
import '../../../support/rigs/theme_harness.dart';

import 'package:dzeroth/core/icons/dz_icons.dart';

// The shell's destinations: five on every rail, four that a tablet opens from
// More, and More (the item with `onActivate`).
List<AppNavDestination> _shell({
  void Function(BuildContext anchor)? onMore,
  String notificationsBadge = '',
}) => [
  const AppNavDestination(icon: DzIcons.home, label: 'Home'),
  const AppNavDestination(icon: DzIcons.search, label: 'Explore'),
  const AppNavDestination(icon: DzIcons.plans, label: 'Plans'),
  AppNavDestination(
    icon: DzIcons.bell,
    label: 'Notifications',
    shortLabel: 'Alerts',
    fillWhenSelected: true,
    badgeLabel: notificationsBadge,
    badgeSemanticLabel: notificationsBadge.isEmpty
        ? null
        : '$notificationsBadge unread',
  ),
  const AppNavDestination(icon: DzIcons.mail, label: 'Messages'),
  const AppNavDestination(
    icon: DzIcons.list,
    label: 'Lists',
    group: AppNavGroup.more,
  ),
  const AppNavDestination(
    icon: DzIcons.people,
    label: 'Communities',
    group: AppNavGroup.more,
  ),
  const AppNavDestination(
    icon: DzIcons.save,
    label: 'History',
    group: AppNavGroup.more,
  ),
  const AppNavDestination(
    icon: DzIcons.person,
    label: 'Profile',
    group: AppNavGroup.more,
  ),
  AppNavDestination(
    icon: DzIcons.more,
    label: 'More',
    semanticsLabel: 'More, menu',
    group: AppNavGroup.rail,
    onActivate: onMore ?? (_) {},
  ),
];

const _accountKey = Key('account');
const _bodyKey = Key('body-button');

Finder _inRail(Finder f) =>
    find.descendant(of: find.byType(AppNavRail), matching: f);

Future<void> _pump(
  WidgetTester tester, {
  double width = 1024,
  double height = 768,
  double textScale = 1,
  Brightness brightness = Brightness.light,
  int? selected = 0,
  List<AppNavDestination>? destinations,
  ValueChanged<int>? onSelected,
  bool moreHasOwnRows = true,
  void Function(BuildContext anchor, List<int> folded)? onMoreFolded,
  EdgeInsets padding = EdgeInsets.zero,
  bool extended = false,
  bool account = true,
  bool before = false,
  bool accountMenu = false,
}) => pumpThemed(
  tester,
  Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(context).copyWith(padding: padding),
      child: _withBefore(
        before,
        Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: extended
                  ? AppSize.railExtended
                  : AppSize.railCompact + padding.left,
              child: FocusTraversalGroup(
                child: AppNavRail(
                  extended: extended,
                  destinations: destinations ?? _shell(),
                  selectedIndex: selected,
                  onDestinationSelected: onSelected ?? (_) {},
                  moreHasOwnRows: moreHasOwnRows,
                  onMoreFolded: onMoreFolded,
                  create: ShellFabAction(
                    tooltip: 'New post',
                    icon: DzIcons.compose,
                    onPressed: () {},
                  ),
                  account: !account
                      ? null
                      : accountMenu
                      // Like `AppAccountChip`: a button that opens a menu.
                      ? PopupMenuButton<int>(
                          key: _accountKey,
                          tooltip: 'Account menu',
                          icon: const Icon(Icons.account_circle),
                          itemBuilder: (context) => const [
                            PopupMenuItem(value: 1, child: Text('menu row')),
                          ],
                        )
                      : IconButton(
                          key: _accountKey,
                          tooltip: 'Account menu',
                          onPressed: () {},
                          icon: const Icon(Icons.account_circle),
                        ),
                ),
              ),
            ),
            Expanded(
              child: FocusTraversalGroup(
                child: Center(
                  child: TextButton(
                    key: _bodyKey,
                    onPressed: () {},
                    child: const Text('body'),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  ),
  size: Size(width, height),
  textScale: textScale,
  brightness: brightness,
  useScaffold: true,
);

const _beforeKey = Key('before-button');

/// [child], under a focusable control that comes before the rail in the
/// traversal order when [before] is set.
Widget _withBefore(bool before, Widget child) => before
    ? Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: _beforeKey,
              onPressed: () {},
              child: const Text('before'),
            ),
          ),
          Expanded(child: child),
        ],
      )
    : child;

/// The names under the icons, top to bottom.
List<String> _names(WidgetTester tester) => [
  for (final text in tester.widgetList<Text>(_inRail(find.byType(Text))))
    text.data!,
];

const _onTablet = ['Home', 'Explore', 'Plans', 'Alerts', 'Messages', 'More'];

void main() {
  // Whether a name shows depends on measured widths: use the bundled Inter
  // (the default test font draws every glyph 1 em wide).
  setUpAll(loadAppFonts);

  group('a tablet', () {
    testWidgets('80 dp: the logo, each item an icon over its short name, the '
        'create button under them, the account at the foot', (tester) async {
      await _pump(tester);
      expect(
        tester.getRect(find.byType(AppNavRail)),
        const Rect.fromLTWH(0, 0, 80, 768),
      );
      expect(
        tester.getRect(find.byType(DzLogo)),
        const Rect.fromLTWH(20, 14, 40, 40),
      );
      expect(_names(tester), _onTablet);
      final items = [
        for (final name in _onTablet)
          tester.getRect(
            find.ancestor(of: find.text(name), matching: find.byType(InkWell)),
          ),
      ];
      expect(items.first, const Rect.fromLTWH(4, 66, 72, 56));
      for (var i = 1; i < items.length; i++) {
        expect(items[i].top - items[i - 1].bottom, 2);
      }
      final create = tester.getRect(find.byTooltip('New post'));
      expect(create.size, const Size.square(52));
      expect(create.top - items.last.bottom, 12);
      final account = tester.getRect(find.byKey(_accountKey));
      expect(account.bottom, 768 - 14);
    });

    testWidgets('the selected item: the tinted pill, the accent, a solid '
        'glyph', (tester) async {
      await _pump(tester, selected: 3);
      final theme = buildAppTheme(brightness: Brightness.light);
      final colors = theme.extension<AppColors>()!;
      Color? pillOf(Finder glyph) {
        final ink = tester.widget<Ink>(
          find.ancestor(of: glyph, matching: find.byType(Ink)).first,
        );
        return (ink.decoration! as ShapeDecoration).color;
      }

      expect(pillOf(findDz(DzIcons.bell)), colors.tealTint);
      expect(pillOf(findDz(DzIcons.home)), Colors.transparent);
      expect(
        tester.widget<Text>(find.text('Alerts')).style!.color,
        colors.accentText,
      );
      expect(
        tester.widget<Text>(find.text('Home')).style!.color,
        theme.colorScheme.onSurfaceVariant,
      );
      final style = tester.widget<Text>(find.text('Alerts')).style!;
      expect((style.fontSize, style.fontWeight), (11, FontWeight.w600));
    });

    testWidgets('news on another page is a dot, spoken with the full name; '
        'the open page has none', (tester) async {
      final handle = tester.ensureSemantics();
      final all = _shell(notificationsBadge: '7');
      await _pump(tester, destinations: all);
      bool dot() => tester
          .widget<AppNewsDot>(
            find.ancestor(
              of: findDz(DzIcons.bell),
              matching: find.byType(AppNewsDot),
            ),
          )
          .shown;
      expect(dot(), isTrue);
      expect(find.bySemanticsLabel('Notifications, 7 unread'), findsOneWidget);
      await _pump(tester, destinations: all, selected: 3);
      expect(dot(), isFalse);
      expect(find.bySemanticsLabel('Notifications, 7 unread'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('More opens the pages it holds, and is the selected item on '
        'one of them', (tester) async {
      final handle = tester.ensureSemantics();
      List<int>? folded;
      final picked = <int>[];
      await _pump(
        tester,
        selected: 6,
        onSelected: picked.add,
        onMoreFolded: (_, rows) => folded = rows,
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('More, menu')),
        isSemantics(isButton: true, isSelected: true, hasTapAction: true),
      );
      await tester.tap(find.text('More'));
      expect(folded, [5, 6, 7, 8]);
      await tester.tap(find.text('Plans'));
      expect(picked, [2]);
      handle.dispose();
    });

    testWidgets('More is left out when it has nothing to open', (tester) async {
      final rail = [
        for (final d in _shell())
          if (d.group != AppNavGroup.more) d,
      ];
      await _pump(tester, destinations: rail, moreHasOwnRows: false);
      expect(find.text('More'), findsNothing);
      // The pages it holds are enough to keep it.
      await _pump(tester, moreHasOwnRows: false);
      expect(find.text('More'), findsOneWidget);
    });

    testWidgets('a shorter window loses the logo, then the names; then the '
        'items scroll over a create button that stays', (tester) async {
      await _pump(tester, height: 500);
      expect(find.byType(DzLogo), findsNothing);
      expect(_names(tester), _onTablet);
      await _pump(tester, height: 440);
      expect(_names(tester), isEmpty);
      expect(_inRail(find.byType(SingleChildScrollView)), findsNothing);
      await _pump(tester, width: 844, height: 390);
      expect(_inRail(find.byType(SingleChildScrollView)), findsOneWidget);
      final create = tester.getRect(find.byTooltip('New post'));
      final account = tester.getRect(find.byKey(_accountKey));
      expect(create.bottom, lessThanOrEqualTo(account.top));
      expect(account.bottom, lessThanOrEqualTo(390));
    });

    for (final (scale, shown) in [(1.3, true), (1.5, false), (2.0, false)]) {
      testWidgets(
        'at $scale the names ${shown ? 'show whole' : 'move to '
                  'tooltips'}; the spoken name stays',
        (tester) async {
          final handle = tester.ensureSemantics();
          await _pump(tester, height: 1024, textScale: scale);
          expect(_names(tester), shown ? _onTablet : isEmpty);
          expect(find.byUiTooltip('Notifications').evaluate().isEmpty, shown);
          expect(find.bySemanticsLabel('Notifications'), findsOneWidget);
          expect(tester.takeException(), isNull);
          handle.dispose();
        },
      );
    }

    testWidgets('the surface fills the safe areas, the items stay clear of '
        'them', (tester) async {
      const padding = EdgeInsets.fromLTRB(44, 24, 0, 20);
      await _pump(tester, padding: padding);
      expect(
        tester.getRect(find.byType(AppNavRail)),
        const Rect.fromLTWH(0, 0, 124, 768),
      );
      final home = tester.getRect(
        find.ancestor(of: find.text('Home'), matching: find.byType(InkWell)),
      );
      expect(home.left, 44 + 4);
      expect(tester.getRect(find.byKey(_accountKey)).bottom, 768 - 20 - 14);
    });
  });

  group('a desktop', () {
    testWidgets('240 dp: the logo and the wordmark, every page on a row of '
        'its own, a wide create button', (tester) async {
      await _pump(tester, width: 1440, height: 900, extended: true);
      expect(tester.getSize(find.byType(DzLogo)), const Size.square(36));
      expect(_names(tester), [
        'DZEROTH',
        for (final d in _shell()) d.label,
        'New post',
      ]);
      Rect row(String label) => tester.getRect(
        find.ancestor(of: find.text(label), matching: find.byType(InkWell)),
      );
      expect(row('Home').size, const Size(240, 48));
      expect(row('Explore').top - row('Home').bottom, 2);
      final create = tester.getRect(find.text('New post'));
      expect(create.center.dx, closeTo(120, 20));
    });

    testWidgets('the selected row is tinted and bold; a count stands at the '
        'end of a row, not on the open page', (tester) async {
      final all = _shell(notificationsBadge: '7');
      await _pump(
        tester,
        width: 1440,
        height: 900,
        extended: true,
        destinations: all,
      );
      expect(
        tester.widget<Text>(find.text('Home')).style!.fontWeight,
        FontWeight.w700,
      );
      expect(
        tester.widget<Text>(find.text('Plans')).style!.fontWeight,
        FontWeight.w500,
      );
      expect(find.byType(AppCount), findsOneWidget);
      expect(
        tester.getRect(find.byType(AppCount)).right,
        closeTo(240 - 16, .5),
      );
      await _pump(
        tester,
        width: 1440,
        height: 900,
        extended: true,
        destinations: all,
        selected: 3,
      );
      expect(find.byType(AppCount), findsNothing);
    });

    for (final scale in [1.0, 2.0]) {
      testWidgets('a short window at $scale scrolls; nothing overflows', (
        tester,
      ) async {
        await _pump(
          tester,
          width: 1280,
          height: 480,
          extended: true,
          textScale: scale,
        );
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('keyboard: roving focus', () {
    bool focused(WidgetTester tester, Finder f) =>
        Focus.of(tester.element(f)).hasPrimaryFocus;

    testWidgets('one Tab stop (the selected item); Tab moves on to the '
        'pane, Shift+Tab comes back to it', (tester) async {
      await _pump(tester, selected: 2);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(focused(tester, _inRail(findDz(DzIcons.plans))), isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(
        Focus.of(tester.element(find.text('body'))).hasPrimaryFocus,
        isTrue,
      );

      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
      expect(focused(tester, _inRail(findDz(DzIcons.plans))), isTrue);
    });

    testWidgets('no selection: the first item is the Tab stop', (tester) async {
      await _pump(tester, selected: null);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(focused(tester, _inRail(findDz(DzIcons.home))), isTrue);
    });

    Future<void> shiftTab(WidgetTester tester) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
    }

    // Arrowed-to stops: a non-selected item, compose, the account chip.
    final stops = <String, (int, Finder Function())>{
      'an item (Explore)': (1, () => _inRail(findDz(DzIcons.search))),
      'the create button': (6, () => findDz(DzIcons.compose)),
      'the account': (7, () => find.byIcon(Icons.account_circle)),
    };
    for (final MapEntry(key: name, value: (downs, finder)) in stops.entries) {
      Future<void> arrowTo(WidgetTester tester) async {
        await _pump(tester, selected: 0, before: true);
        // Into the rail from the control before it.
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        expect(
          Focus.of(tester.element(find.text('before'))).hasPrimaryFocus,
          isTrue,
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        expect(focused(tester, _inRail(findDz(DzIcons.home))), isTrue);
        for (var i = 0; i < downs; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
          await tester.pump();
        }
        expect(focused(tester, finder()), isTrue, reason: name);
      }

      testWidgets('from $name reached by the arrows, Tab leaves the rail for '
          'the pane', (tester) async {
        await arrowTo(tester);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        expect(
          Focus.of(tester.element(find.text('body'))).hasPrimaryFocus,
          isTrue,
        );
      });

      testWidgets('from $name reached by the arrows, Shift+Tab leaves the '
          'rail for what comes before it', (tester) async {
        await arrowTo(tester);
        await shiftTab(tester);
        expect(
          Focus.of(tester.element(find.text('before'))).hasPrimaryFocus,
          isTrue,
        );
        // Coming back in lands on the selected item again.
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        expect(focused(tester, _inRail(findDz(DzIcons.home))), isTrue);
      });
    }

    // A menu opened from the rail takes the focus out of it; when the menu
    // closes the focus comes back to the stop that opened it, which must be
    // the Tab stop again.
    final menuStops = <String, int>{'the account chip': 7, 'More': 5};
    for (final MapEntry(key: name, value: downs) in menuStops.entries) {
      testWidgets('$name: Enter opens its menu, Escape returns the focus, and '
          'Shift+Tab then leaves the rail', (tester) async {
        await _pump(
          tester,
          selected: 0,
          before: true,
          accountMenu: true,
          destinations: _shell(
            onMore: (anchor) => showMenu<int>(
              context: anchor,
              position: const RelativeRect.fromLTRB(80, 0, 0, 0),
              items: const [PopupMenuItem(value: 1, child: Text('menu row'))],
            ),
          ),
        );
        final stop = name == 'More'
            ? _inRail(findDz(DzIcons.more))
            : find.byIcon(Icons.account_circle);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        for (var i = 0; i < downs; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
          await tester.pump();
        }
        expect(focused(tester, stop), isTrue);

        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(find.text('menu row'), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.text('menu row'), findsNothing);
        expect(focused(tester, stop), isTrue);

        await shiftTab(tester);
        expect(
          Focus.of(tester.element(find.text('before'))).hasPrimaryFocus,
          isTrue,
        );
      });
    }

    testWidgets(
      'the arrows walk the items, then the create button and the account; '
      'Enter activates',
      (tester) async {
        final picked = <int>[];
        await _pump(tester, selected: 0, onSelected: picked.add);

        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        final order = [
          for (final d in _shell().skip(1))
            if (d.group != AppNavGroup.more) _inRail(findDz(d.icon)),
          findDz(DzIcons.compose),
          find.byIcon(Icons.account_circle),
        ];
        for (final f in order) {
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
          await tester.pump();
          expect(focused(tester, f), isTrue, reason: '$f');
        }
        // The ring ends at the account.
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
        expect(focused(tester, find.byIcon(Icons.account_circle)), isTrue);

        for (var i = 0; i < 4; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
          await tester.pump();
        }
        // Account -> create -> More -> Messages -> Notifications.
        expect(focused(tester, _inRail(findDz(DzIcons.bell))), isTrue);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        expect(picked, [3]);
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pump();
        expect(picked, [3, 3]);
      },
    );
  });

  // No overflow and 48 dp targets in every cell.
  forEachThemeAndWidth(
    'a tablet: no overflow, 80 dp, 48 dp targets',
    (tester, env) async {
      for (final height in {env.size.height, ...kTabletLandscapeHeights}) {
        await _pump(
          tester,
          width: env.size.width,
          height: height,
          brightness: env.brightness,
          textScale: env.textScale,
        );
        expectNoOverflow(tester);
        final rail = tester.getRect(find.byType(AppNavRail));
        expect(rail, Rect.fromLTWH(0, 0, 80, height));
        for (final target in _inRail(find.byType(InkWell)).evaluate()) {
          expect(
            (target.renderObject! as RenderBox).size.shortestSide,
            greaterThanOrEqualTo(48),
          );
        }
      }
    },
    widths: kTabletMatrixWidths,
    textScales: kTabletTextScales,
    heights: kTabletHeights,
  );
}
