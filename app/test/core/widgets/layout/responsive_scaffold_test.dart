import 'package:dzeroth/core/icons/dz_icon.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/widgets/shell/app_bottom_bar.dart';
import 'package:dzeroth/core/widgets/shell/app_nav_rail.dart';
import 'package:dzeroth/core/widgets/shell/app_shell_scope.dart';
import 'package:dzeroth/core/widgets/layout/responsive_scaffold.dart';
import 'package:dzeroth/core/widgets/shell/shell_fab.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_fab.dart';
import 'package:dzeroth/core/widgets/shell/shell_bottom_inset_sliver.dart';
import 'package:dzeroth/core/widgets/shell/shell_geometry.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/helpers/dz_finders.dart';
import '../../../support/helpers/geometry.dart';
import '../../../support/rigs/theme_harness.dart';

import 'package:dzeroth/core/icons/dz_icons.dart';

const _destinations = [
  AppNavDestination(icon: DzIcons.home, label: 'Home'),
  AppNavDestination(icon: DzIcons.bell, label: 'Notifications'),
  AppNavDestination(icon: DzIcons.person, label: 'Profile'),
];

const _bodyKey = Key('body');

/// The shell's Home button: New post while [onCompose] is set and shown.
ShellFabAction? _fab(VoidCallback? onCompose, {bool showFab = true}) =>
    onCompose == null || !showFab
    ? null
    : ShellFabAction(
        tooltip: 'New post',
        icon: DzIcons.compose,
        onPressed: onCompose,
      );
const _sideKey = Key('side');

Widget _scaffold({
  int? selected = 0,
  ValueChanged<int>? onSelected,
  VoidCallback? onCompose,
  bool showFab = true,
  Widget? drawer,
  Widget? side,
  Widget Function(bool extended)? chip,
  Widget? body,
  List<AppNavDestination> destinations = _destinations,
}) => ResponsiveScaffold(
  selectedIndex: selected,
  onDestinationSelected: onSelected ?? (_) {},
  destinations: destinations,
  create: _fab(onCompose),
  fab: _fab(onCompose, showFab: showFab),
  drawer: drawer,
  sideColumn: side,
  accountChipBuilder: chip,
  body: body ?? const SizedBox.expand(key: _bodyKey),
);

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  double width = 360,
  double height = 800,
  Brightness brightness = Brightness.light,
  double textScale = 1,
}) => pumpThemed(
  tester,
  child,
  size: Size(width, height),
  brightness: brightness,
  textScale: textScale,
  useScaffold: false,
);

void main() {
  group('narrow (< 600dp)', () {
    testWidgets('shows the bottom bar and no rail', (tester) async {
      await _pump(tester, _scaffold());

      expect(find.byType(AppFloatingBottomBar), findsOneWidget);
      expect(find.byType(AppNavRail), findsNothing);
      expect(find.byType(AppNavRail), findsNothing);
      // The page body gets the full width.
      expectSize(tester, find.byKey(_bodyKey), width: 360);
    });

    testWidgets('the selected cell is lit, the others are not; each '
        'has its name', (tester) async {
      await _pump(tester, _scaffold(selected: 1));

      expect(findNav(DzIcons.bell, selected: true), findsOneWidget);
      expect(findNav(DzIcons.home, selected: false), findsOneWidget);
      expect(findNav(DzIcons.person, selected: false), findsOneWidget);
      expect(find.text('Home'), findsOneWidget);
    });

    testWidgets('with no selection no cell is lit', (tester) async {
      await _pump(tester, _scaffold(selected: null));

      for (final d in _destinations) {
        expect(findNav(d.icon, selected: true), findsNothing);
      }
    });

    testWidgets('cells are announced as a selected / unselected group', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, _scaffold(selected: 0));

      expect(
        tester.getSemantics(findDz(DzIcons.home)),
        isSemantics(
          label: 'Home',
          isButton: true,
          isSelected: true,
          hasSelectedState: true,
          isInMutuallyExclusiveGroup: true,
          hasTapAction: true,
        ),
      );
      handle.dispose();
    });

    testWidgets('the floating button shows the fab action', (tester) async {
      var composed = 0;
      await _pump(tester, _scaffold(onCompose: () => composed++));

      expect(find.byType(AppFab), findsOneWidget);
      await tester.tap(find.byTooltip('New post'));
      expect(composed, 1);
    });

    testWidgets('no floating button without a fab action', (tester) async {
      await _pump(tester, _scaffold(onCompose: () {}, showFab: false));
      expect(find.byType(AppFab), findsNothing);

      await _pump(tester, _scaffold());
      expect(find.byType(AppFab), findsNothing);
    });

    testWidgets('a scope opens the drawer; without a drawer there is no '
        'scope', (tester) async {
      await _pump(
        tester,
        _scaffold(
          drawer: const Drawer(child: Text('drawer content')),
          body: Builder(
            builder: (context) => TextButton(
              key: const Key('open'),
              onPressed: AppShellScope.maybeOf(context)!.openDrawer,
              child: const Text('open'),
            ),
          ),
        ),
      );
      expect(find.text('drawer content'), findsNothing);

      await tester.tap(find.byKey(const Key('open')));
      await tester.pumpAndSettle();
      expect(find.text('drawer content'), findsOneWidget);

      await _pump(
        tester,
        _scaffold(
          body: Builder(
            builder: (context) {
              expect(AppShellScope.maybeOf(context), isNull);
              return const SizedBox.expand();
            },
          ),
        ),
      );
    });

    testWidgets('the side column never shows on a phone', (tester) async {
      await _pump(
        tester,
        _scaffold(side: const SizedBox(key: _sideKey, height: 10)),
      );

      expect(find.byKey(_sideKey), findsNothing);
    });
  });

  group('tablet (600-1199dp)', () {
    testWidgets('the side column stays hidden below 1200dp', (tester) async {
      await _pump(
        tester,
        _scaffold(side: const SizedBox(key: _sideKey, height: 10)),
        width: 1100,
      );

      expect(find.byKey(_sideKey), findsNothing);
    });
  });

  group('desktop (>= 1200dp): extended rail', () {
    testWidgets('1200dp is already the extended layout', (tester) async {
      await _pump(tester, _scaffold(onCompose: () {}), width: 1200);

      final rail = tester.widget<AppNavRail>(find.byType(AppNavRail));
      expect(rail.extended, isTrue);
      expect(find.text('Home'), findsOneWidget);
    });

    testWidgets('no create button without an action', (tester) async {
      await _pump(tester, _scaffold(), width: 1400);

      expect(find.widgetWithText(AppPillButton, 'New post'), findsNothing);
      expect(find.byTooltip('New post'), findsNothing);
    });

    testWidgets('the content column is 600dp between two hairlines', (
      tester,
    ) async {
      await _pump(tester, _scaffold(), width: 1600);

      expectSize(tester, find.byKey(_bodyKey), width: 600 - 2);
      final box = tester.widget<Container>(
        find
            .ancestor(
              of: find.byKey(_bodyKey),
              matching: find.byType(Container),
            )
            .first,
      );
      final border = (box.decoration! as BoxDecoration).border! as Border;
      final hairline = appLightTheme.extension<AppColors>()!.hairline;
      expect(border.left.color, hairline);
      expect(border.right.color, hairline);
    });

    testWidgets('the 350dp side column shows when a screen provides one', (
      tester,
    ) async {
      await _pump(
        tester,
        _scaffold(side: const SizedBox(key: _sideKey, height: 10)),
        width: 1600,
      );

      expectSize(tester, find.byKey(_sideKey), width: AppSize.sideColumn);
      // The column is 24dp to the right of the content.
      expectHorizontalGap(
        tester,
        find.byKey(_bodyKey),
        find.byKey(_sideKey),
        AppSpacing.lg + 1,
      );
    });

    testWidgets('without a side column the content stays capped and centred', (
      tester,
    ) async {
      await _pump(tester, _scaffold(), width: 1600);

      expectSize(tester, find.byKey(_bodyKey), width: 600 - 2);
    });

    testWidgets('the account chip is built extended and sits at the bottom of '
        'the rail', (tester) async {
      final seen = <bool>[];
      await _pump(
        tester,
        _scaffold(
          chip: (extended) {
            seen.add(extended);
            return const SizedBox(key: Key('chip'), width: 200, height: 56);
          },
        ),
        width: 1400,
      );

      expect(seen.last, isTrue);
      final chip = tester.getRect(find.byKey(const Key('chip')));
      final rail = tester.getRect(find.byType(AppNavRail));
      expect(chip.bottom, greaterThan(rail.bottom - 24));
    });

    testWidgets('with no selection no rail destination is selected', (
      tester,
    ) async {
      await _pump(tester, _scaffold(selected: null), width: 1400);

      final rail = tester.widget<AppNavRail>(find.byType(AppNavRail));
      expect(rail.selectedIndex, isNull);
    });
  });

  group('destination groups (ADR-0034)', () {
    testWidgets('the bar keeps the primaries in list order and maps taps '
        'back to the full list', (tester) async {
      const destinations = [
        AppNavDestination(icon: DzIcons.home, label: 'Home'),
        AppNavDestination(icon: DzIcons.calendar, label: 'Plans'),
        AppNavDestination(
          icon: DzIcons.list,
          label: 'Lists',
          group: AppNavGroup.more,
        ),
        AppNavDestination(
          icon: DzIcons.person,
          label: 'Profile',
          group: AppNavGroup.more,
        ),
      ];
      final taps = <int>[];
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 800);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: ResponsiveScaffold(
            selectedIndex: 3,
            onDestinationSelected: taps.add,
            destinations: destinations,
            body: const SizedBox.expand(),
          ),
        ),
      );

      // Another page is open: no cell is lit.
      expect(findNav(DzIcons.home, selected: false), findsOneWidget);
      expect(findNav(DzIcons.calendar, selected: false), findsOneWidget);
      expect(findDz(DzIcons.list), findsNothing);
      expect(findDz(DzIcons.person), findsNothing);

      await tester.tap(findDz(DzIcons.calendar));
      expect(taps, [1]);
    });
  });

  group('rail-only destinations (History, W2-7)', () {
    const withBookmarks = [
      AppNavDestination(icon: DzIcons.home, label: 'Home'),
      AppNavDestination(
        icon: DzIcons.save,
        label: 'History',
        group: AppNavGroup.more,
      ),
      AppNavDestination(icon: DzIcons.person, label: 'Profile'),
    ];

    Widget scaffold({int? selected, ValueChanged<int>? onSelected}) =>
        ResponsiveScaffold(
          selectedIndex: selected,
          onDestinationSelected: onSelected ?? (_) {},
          destinations: withBookmarks,
          body: const SizedBox.expand(),
        );

    testWidgets('the phone bar leaves it out; indexes map to the full list', (
      tester,
    ) async {
      int? picked;
      await _pump(tester, scaffold(selected: 2, onSelected: (i) => picked = i));

      expect(findDz(DzIcons.save), findsNothing);
      // Profile (index 2 of 3) is the second cell and shows selected.
      expect(findNav(DzIcons.person, selected: true), findsOneWidget);
      expect(findNav(DzIcons.home, selected: false), findsOneWidget);

      await tester.tap(findDz(DzIcons.person));
      expect(picked, 2);
      await tester.tap(findDz(DzIcons.home));
      expect(picked, 0);
    });

    testWidgets('selecting it selects no cell of the phone bar', (
      tester,
    ) async {
      await _pump(tester, scaffold(selected: 1));

      expect(findNav(DzIcons.home, selected: true), findsNothing);
      expect(findNav(DzIcons.person, selected: true), findsNothing);
      expect(findDz(DzIcons.save), findsNothing);
    });

    for (final width in [1200.0]) {
      testWidgets('the ${width.toInt()}dp rail shows it, selected, and reports '
          'its index', (tester) async {
        int? picked;
        await _pump(
          tester,
          scaffold(selected: 1, onSelected: (i) => picked = i),
          width: width,
        );

        expect(find.byType(AppFloatingBottomBar), findsNothing);
        final rail = tester.widget<AppNavRail>(find.byType(AppNavRail));
        expect(rail.destinations, hasLength(3));
        expect(rail.selectedIndex, 1);
        expect(findNav(DzIcons.save, selected: true), findsOneWidget);

        await tester.tap(findDz(DzIcons.person));
        expect(picked, 2);
      });
    }
  });

  group('floating bar (phone)', () {
    const rowHeight = 60.0;
    const rows = 40;

    final pillFinder = find.descendant(
      of: find.byType(AppFloatingBottomBar),
      matching: find.byType(Material),
    );

    Widget list({ScrollController? controller}) => ListView.builder(
      controller: controller,
      itemCount: rows,
      itemExtent: rowHeight,
      itemBuilder: (context, i) => Text('row $i', key: ValueKey('row-$i')),
    );

    /// The scaffold with the floating bar inside a view with [safeBottom] of
    /// bottom safe area and [keyboard] of bottom view inset.
    Future<void> pumpFloating(
      WidgetTester tester, {
      Widget? body,
      VoidCallback? onCompose,
      ValueChanged<int>? onSelected,
      double safeBottom = 0,
      double keyboard = 0,
      double width = 360,
      double textScale = 1,
      Brightness brightness = Brightness.light,
      bool disableAnimations = false,
    }) {
      final size = Size(width, 800);
      // An open keyboard covers the bottom safe area (padding drops to 0).
      final padding = EdgeInsets.only(bottom: keyboard > 0 ? 0 : safeBottom);
      return pumpThemed(
        tester,
        MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(textScale),
            padding: padding,
            viewPadding: EdgeInsets.only(bottom: safeBottom),
            viewInsets: EdgeInsets.only(bottom: keyboard),
            disableAnimations: disableAnimations,
          ),
          child: ResponsiveScaffold(
            selectedIndex: 0,
            onDestinationSelected: onSelected ?? (_) {},
            destinations: _destinations,
            fab: _fab(onCompose),
            body: body ?? const SizedBox.expand(key: _bodyKey),
          ),
        ),
        size: size,
        brightness: brightness,
        textScale: textScale,
        useScaffold: false,
      );
    }

    testWidgets('the pill floats over a full-height body', (tester) async {
      await pumpFloating(tester);

      expect(find.byType(AppFloatingBottomBar), findsOneWidget);
      // The body runs to the bottom edge, behind the bar.
      expect(
        tester.getRect(find.byKey(_bodyKey)),
        const Rect.fromLTRB(0, 0, 360, 800),
      );
      expect(
        tester.getRect(pillFinder),
        const Rect.fromLTRB(12, 800 - 12 - 64, 348, 800 - 12),
      );
    });

    for (final safeBottom in [0.0, 34.0]) {
      testWidgets('the body gets 64 + 12 + $safeBottom of bottom padding and '
          'view padding', (tester) async {
        late MediaQueryData media;
        await pumpFloating(
          tester,
          safeBottom: safeBottom,
          body: Builder(
            builder: (context) {
              media = MediaQuery.of(context);
              return const SizedBox.expand();
            },
          ),
        );

        expect(media.padding.bottom, 64 + 12 + safeBottom);
        expect(media.viewPadding.bottom, 64 + 12 + safeBottom);
        expect(media.padding.bottom, 800 - tester.getRect(pillFinder).top);
      });
    }

    testWidgets('the last list row scrolls into view above the bar', (
      tester,
    ) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await pumpFloating(tester, body: list(controller: controller));

      controller.jumpTo(controller.position.maxScrollExtent);
      await tester.pump();

      // The bar is still there (a jump is not a user scroll).
      final pill = tester.getRect(pillFinder);
      final last = tester.getRect(
        find.byKey(const ValueKey('row-${rows - 1}')),
      );
      expect(last.bottom, lessThanOrEqualTo(pill.top));
      expect(last.bottom, 800 - 76);
    });

    testWidgets('a SafeArea in the page ends above the bar', (tester) async {
      await pumpFloating(
        tester,
        safeBottom: 34,
        body: const SafeArea(child: SizedBox.expand(key: _bodyKey)),
      );

      expect(
        tester.getRect(find.byKey(_bodyKey)).bottom,
        tester.getRect(pillFinder).top,
      );
    });

    for (final brightness in Brightness.values) {
      testWidgets('the floating button is the 56 dp teal disc, above '
          'the bar, in ${brightness.name}', (tester) async {
        var composed = 0;
        await pumpFloating(
          tester,
          onCompose: () => composed++,
          brightness: brightness,
        );

        final fab = find.byType(AppFab);
        expectSize(tester, fab, width: 56, height: 56, tolerance: 0);
        final pill = tester.getRect(pillFinder);
        final rect = tester.getRect(fab);
        expect(rect.overlaps(pill), isFalse);
        expect(rect.bottom, pill.top - 14);
        // The pumped screen is 800 tall with no bottom inset.
        expect(800 - rect.bottom, 90);
        expect(360 - rect.right, 16);
        final button = tester.widget<IconButton>(
          find.descendant(of: fab, matching: find.byType(IconButton)),
        );
        expect(
          button.style!.backgroundColor!.resolve({}),
          AppPalette.tealElectric,
        );
        expect(button.style!.foregroundColor!.resolve({}), AppPalette.navy);

        await tester.tap(find.byTooltip('New post'));
        expect(composed, 1);
      });
    }

    testWidgets('the compose button of a page scaffold also clears the bar', (
      tester,
    ) async {
      await pumpFloating(
        tester,
        body: Scaffold(
          body: const SizedBox.expand(),
          floatingActionButton: FloatingActionButton(
            key: const Key('page-fab'),
            onPressed: () {},
            child: const DzIcon(DzIcons.mail),
          ),
        ),
      );

      final fab = tester.getRect(find.byKey(const Key('page-fab')));
      final pill = tester.getRect(pillFinder);
      expect(fab.overlaps(pill), isFalse);
      expect(fab.bottom, lessThanOrEqualTo(pill.top));
    });

    testWidgets('the page stays tappable around the pill', (tester) async {
      var taps = 0;
      final picked = <int>[];
      await pumpFloating(
        tester,
        onSelected: picked.add,
        body: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => taps++,
          child: const SizedBox.expand(),
        ),
      );

      final pill = tester.getRect(pillFinder);
      await tester.tapAt(Offset(6, pill.center.dy));
      await tester.tapAt(Offset(354, pill.center.dy));
      await tester.tapAt(Offset(180, pill.bottom + 10));
      expect(taps, 3);
      expect(picked, isEmpty);

      await tester.tap(findDz(DzIcons.person));
      expect(taps, 3);
      expect(picked, [2]);
    });

    testWidgets('scrolling down slides and fades the bar away, scrolling up '
        'brings it back; the padding does not move', (tester) async {
      final picked = <int>[];
      late EdgeInsets padding;
      await pumpFloating(
        tester,
        onSelected: picked.add,
        body: Builder(
          builder: (context) {
            padding = MediaQuery.paddingOf(context);
            return list();
          },
        ),
      );
      final shown = tester.getRect(pillFinder);

      await tester.drag(find.byType(ListView), const Offset(0, -300));
      await tester.pumpAndSettle();

      final slide = tester.widget<AnimatedSlide>(find.byType(AnimatedSlide));
      expect(slide.offset, const Offset(0, 1));
      expect(
        tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity,
        0,
      );
      // Off the bottom edge, and not a tap target while hidden.
      expect(tester.getRect(pillFinder).top, greaterThanOrEqualTo(800));
      await tester.tapAt(shown.center);
      expect(picked, isEmpty);
      expect(padding.bottom, 76);

      await tester.drag(find.byType(ListView), const Offset(0, 100));
      await tester.pumpAndSettle();

      expect(tester.getRect(pillFinder), shown);
      expect(
        tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity,
        1,
      );
      await tester.tapAt(shown.center);
      expect(picked, [1]);
    });

    testWidgets('the floating button drops into the corner while the bar is '
        'scrolled away, and rises with it', (tester) async {
      await pumpFloating(tester, onCompose: () {}, body: list());
      final fab = find.byType(AppFab);
      final above = tester.getRect(fab);

      await tester.drag(find.byType(ListView), const Offset(0, -300));
      await tester.pumpAndSettle();
      final corner = tester.getRect(fab);
      // From above the bar to 16 off the edge.
      expect(
        corner.top - above.top,
        AppFloatingBottomBar.reservedHeight + AppSize.floatingFabGap - 16,
      );
      // 16 dp from the bottom edge (the Scaffold's FAB margin).
      expect(corner.bottom, 800 - 16);

      await tester.drag(find.byType(ListView), const Offset(0, 100));
      await tester.pumpAndSettle();
      expect(tester.getRect(fab), above);
    });

    testWidgets('a hidden bar leaves the semantics tree', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpFloating(tester, body: list());
      bool excluded() => tester
          .widget<ExcludeSemantics>(
            find
                .ancestor(
                  of: find.byType(AppFloatingBottomBar),
                  matching: find.byType(ExcludeSemantics),
                )
                .first,
          )
          .excluding;
      expect(excluded(), isFalse);
      expect(tester.getSemantics(findDz(DzIcons.home)).label, 'Home');

      await tester.drag(find.byType(ListView), const Offset(0, -300));
      await tester.pumpAndSettle();

      expect(excluded(), isTrue);
      handle.dispose();
    });

    testWidgets('reduced motion: the bar fades without moving', (tester) async {
      await pumpFloating(tester, body: list(), disableAnimations: true);
      final shown = tester.getRect(pillFinder);

      await tester.drag(find.byType(ListView), const Offset(0, -300));
      await tester.pumpAndSettle();

      expect(
        tester.widget<AnimatedSlide>(find.byType(AnimatedSlide)).offset,
        Offset.zero,
      );
      expect(tester.getRect(pillFinder), shown);
      expect(
        tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity,
        0,
      );
    });

    group('ShellBottomInsetSliver', () {
      /// A page (its own `Scaffold`, as every shell screen) with two tabs,
      /// each a `CustomScrollView` of [rows] 60 dp rows, ending with the
      /// helper when [inset] is set. A tab's vertical scroll reaches the
      /// shell's scroll-hide listener (any depth): scrolling down hides the
      /// bar, as on the other shell screens.
      Widget tabbedPage({required bool inset, int rows = 12}) =>
          DefaultTabController(
            length: 2,
            child: Scaffold(
              body: TabBarView(
                children: [
                  for (final tab in ['a', 'b'])
                    CustomScrollView(
                      key: PageStorageKey(tab),
                      slivers: [
                        SliverFixedExtentList.builder(
                          itemExtent: rowHeight,
                          itemCount: rows,
                          itemBuilder: (context, i) =>
                              Text('$tab $i', key: ValueKey('$tab-$i')),
                        ),
                        if (inset) const ShellBottomInsetSliver(),
                      ],
                    ),
                ],
              ),
            ),
          );

      // A zero-tall sliver counts as offstage, so the finders include it.
      double insetHeight(WidgetTester tester) => tester
          .widget<SizedBox>(
            find.descendant(
              of: find.byType(ShellBottomInsetSliver, skipOffstage: false),
              matching: find.byType(SizedBox, skipOffstage: false),
            ),
          )
          .height!;

      testWidgets('a TabBarView tab: scrolling down hides the bar; without '
          'the helper the last row ends where the pill comes back, with it '
          'the row ends above the pill', (tester) async {
        // 13 rows end at 780, inside the 76 dp of the bar (its top: 724).
        await pumpFloating(tester, body: tabbedPage(inset: false, rows: 13));
        final shown = tester.getRect(pillFinder);
        expect(shown.top, 724);
        await tester.drag(find.text('a 3'), const Offset(0, -300));
        await tester.pumpAndSettle();
        expect(
          tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity,
          0,
          reason: 'a tab scrolled down hides the bar',
        );
        final bare = tester.getRect(find.byKey(const ValueKey('a-12'))).bottom;
        expect(bare, 780);
        expect(bare, greaterThan(shown.top), reason: 'under the pill');

        await pumpFloating(tester, body: tabbedPage(inset: true, rows: 13));
        await tester.drag(find.text('a 3'), const Offset(0, -300));
        await tester.pumpAndSettle();

        final last = tester.getRect(find.byKey(const ValueKey('a-12')));
        expect(last.bottom, lessThanOrEqualTo(shown.top));
        expect(insetHeight(tester), 76);
      });

      for (final safeBottom in [0.0, 34.0]) {
        testWidgets('as tall as the bar and the $safeBottom dp safe area', (
          tester,
        ) async {
          await pumpFloating(
            tester,
            safeBottom: safeBottom,
            body: tabbedPage(inset: true),
          );

          expect(insetHeight(tester), 76 + safeBottom);
        });
      }

      testWidgets('zero tall under a SafeArea, which already takes the '
          'padding', (tester) async {
        await pumpFloating(
          tester,
          safeBottom: 34,
          body: SafeArea(child: tabbedPage(inset: true)),
        );

        expect(insetHeight(tester), 0);
      });

      for (final width in [1200.0]) {
        testWidgets('zero tall on the ${width.toInt()} dp rail layout', (
          tester,
        ) async {
          await pumpFloating(
            tester,
            width: width,
            safeBottom: 34,
            body: tabbedPage(inset: true),
          );

          expect(insetHeight(tester), 0);
        });
      }
    });

    testWidgets('an open keyboard takes the bar and its padding away', (
      tester,
    ) async {
      late MediaQueryData media;
      await pumpFloating(
        tester,
        safeBottom: 34,
        keyboard: 300,
        onCompose: () {},
        body: Builder(
          builder: (context) {
            media = MediaQuery.of(context);
            return const SizedBox.expand(key: _bodyKey);
          },
        ),
      );

      expect(find.byType(AppFloatingBottomBar), findsNothing);
      expect(find.byType(AppFloatingBottomBar), findsNothing);
      expect(media.padding.bottom, 0);
      // The page ends at the keyboard.
      expect(tester.getRect(find.byKey(_bodyKey)).bottom, 800 - 300);
    });

    testWidgets('opening the keyboard keeps the page state and the field '
        'focus', (tester) async {
      final focus = FocusNode();
      addTearDown(focus.dispose);
      final field = TextField(key: const Key('field'), focusNode: focus);
      await pumpFloating(tester, body: field);
      focus.requestFocus();
      await tester.pump();
      final state = tester.state(find.byKey(const Key('field')));
      expect(find.byType(AppFloatingBottomBar), findsOneWidget);

      await pumpFloating(tester, body: field, keyboard: 300);

      expect(find.byType(AppFloatingBottomBar), findsNothing);
      expect(tester.state(find.byKey(const Key('field'))), same(state));
      expect(focus.hasFocus, isTrue);
    });

    forEachThemeAndWidth(
      'no overflow; the bar only below 600dp',
      (tester, env) async {
        await pumpFloating(
          tester,
          onCompose: () {},
          width: env.size.width,
          brightness: env.brightness,
          textScale: env.textScale,
        );

        expectNoOverflow(tester);
        final phone = env.size.width < AppBreakpoints.mobile;
        expect(
          find.byType(AppFloatingBottomBar),
          phone ? findsOneWidget : findsNothing,
        );
        expect(
          find.byType(
            env.size.width >= AppBreakpoints.desktop ? AppNavRail : AppNavRail,
          ),
          phone ? findsNothing : findsOneWidget,
        );
        if (phone) {
          expectMinTarget(tester, find.byType(AppFab));
          expect(
            tester
                .getRect(find.byType(AppFab))
                .overlaps(tester.getRect(pillFinder)),
            isFalse,
          );
        }
      },
      // The shared widths plus the last phone width below 600 dp.
      widths: {...kRedesignWidths, ...kMatrixWidths, 599.0}.toList(),
      textScales: kMatrixTextScalesLarge,
    );
  });

  forEachThemeAndWidth('does not overflow at any theme, width or text scale', (
    tester,
    env,
  ) async {
    await _pump(
      tester,
      _scaffold(
        onCompose: () {},
        side: const SizedBox(height: 100),
        chip: (extended) => const SizedBox(width: 56, height: 56),
        drawer: const Drawer(),
      ),
      width: env.size.width,
      brightness: env.brightness,
      textScale: env.textScale,
    );

    expectNoOverflow(tester);
  });

  group('tablet layout (T1)', () {
    // The new shell's rail: five primaries, four secondaries and More.
    List<AppNavDestination> shell() => [
      const AppNavDestination(icon: DzIcons.home, label: 'Home'),
      const AppNavDestination(icon: DzIcons.search, label: 'Explore'),
      const AppNavDestination(icon: DzIcons.plans, label: 'Plans'),
      const AppNavDestination(icon: DzIcons.bell, label: 'Notifications'),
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
        onActivate: (_) {},
      ),
    ];

    Widget tablet({
      Widget? body,
      int? selected = 0,
      ValueChanged<int>? onSelected,
      void Function(BuildContext anchor, List<int> folded)? onMoreFolded,
    }) => ResponsiveScaffold(
      selectedIndex: selected,
      onDestinationSelected: onSelected ?? (_) {},
      destinations: shell(),
      create: ShellFabAction(
        tooltip: 'New post',
        icon: DzIcons.compose,
        onPressed: () {},
      ),
      onMoreFolded: onMoreFolded,
      drawer: const Drawer(),
      sideColumn: const SizedBox(key: _sideKey, height: 10),
      accountChipBuilder: (extended) => SizedBox(
        key: const Key('chip'),
        width: extended ? 200 : 40,
        height: 40,
      ),
      body: body ?? const SizedBox.expand(key: _bodyKey),
    );

    /// Pumps with safe-area [padding] (and the matching view padding).
    Future<void> pumpTablet(
      WidgetTester tester,
      Widget child, {
      double width = 834,
      double height = 1194,
      EdgeInsets padding = EdgeInsets.zero,
      double textScale = 1,
      Brightness brightness = Brightness.light,
    }) => pumpThemed(
      tester,
      MediaQuery(
        data: MediaQueryData(
          size: Size(width, height),
          padding: padding,
          viewPadding: padding,
          textScaler: TextScaler.linear(textScale),
        ),
        child: child,
      ),
      size: Size(width, height),
      textScale: textScale,
      brightness: brightness,
      useScaffold: false,
    );

    Finder inRail(Finder f) =>
        find.descendant(of: find.byType(AppNavRail), matching: f);

    for (final width in kTabletMatrixWidths) {
      testWidgets('${width.toInt()} dp: the rail is pinned at x = 0 and the '
          'body fills the rest: no dead strip', (tester) async {
        await pumpTablet(tester, tablet(), width: width);

        expect(find.byType(AppFloatingBottomBar), findsNothing);
        expect(
          tester.getRect(find.byType(AppNavRail)),
          Rect.fromLTWH(0, 0, AppSize.railCompact, 1194),
        );
        expect(
          tester.getRect(find.byKey(_bodyKey)),
          Rect.fromLTWH(80, 0, width - 80, 1194),
        );
        // No side column, drawer scope or phone compose button.
        expect(find.byKey(_sideKey), findsNothing);
        expect(find.byType(AppFab), findsNothing);
        expect(find.byKey(const Key('chip')), findsOneWidget);
        expectSize(tester, find.byKey(const Key('chip')), width: 40);
        final geometry = ShellGeometry.maybeOf(
          tester.element(find.byKey(_bodyKey)),
        )!;
        expect(geometry.tablet, isTrue);
        expect(geometry.content, tester.getRect(find.byKey(_bodyKey)));
      });
    }

    testWidgets('per-pane safe areas: no outer SafeArea; the rail takes the '
        'leading inset, the pane stops at the trailing one and gets the top '
        'and bottom ones', (tester) async {
      const padding = EdgeInsets.fromLTRB(44, 24, 30, 20);
      late EdgeInsets bodyPadding;
      await pumpTablet(
        tester,
        tablet(
          body: Builder(
            builder: (context) {
              bodyPadding = MediaQuery.paddingOf(context);
              return const SizedBox.expand(key: _bodyKey);
            },
          ),
        ),
        width: 932,
        height: 430,
        padding: padding,
      );

      expect(
        find.ancestor(
          of: find.byKey(_bodyKey),
          matching: find.byType(SafeArea),
        ),
        findsNothing,
      );
      expect(
        tester.getRect(find.byType(AppNavRail)),
        const Rect.fromLTWH(0, 0, 124, 430),
      );
      // The pane runs under the status bar and ends at the trailing inset:
      // its rect is the geometry's content. Its header and scrollables pad
      // themselves by the top and bottom insets.
      final geometry = ShellGeometry.maybeOf(
        tester.element(find.byKey(_bodyKey)),
      )!;
      expect(
        geometry.content,
        const Rect.fromLTWH(124, 0, 932 - 124 - 30, 430),
      );
      expect(tester.getRect(find.byKey(_bodyKey)), geometry.content);
      expect(bodyPadding, const EdgeInsets.fromLTRB(0, 24, 0, 20));
      // The trailing strip is the page colour.
      final strip = find.byWidgetPredicate(
        (w) =>
            w is ColoredBox &&
            w.color == appLightTheme.scaffoldBackgroundColor &&
            w.key == const ValueKey('tablet-trailing-inset'),
      );
      expect(tester.getRect(strip), const Rect.fromLTRB(902, 0, 932, 430));
    });

    testWidgets('right to left (932 x 430): the rail and its inset on the '
        'right, the trailing strip on the left, the pane between them', (
      tester,
    ) async {
      // Leading is the right edge: 44 there, 30 on the left.
      const padding = EdgeInsets.fromLTRB(30, 24, 44, 20);
      late EdgeInsets bodyPadding;
      await pumpTablet(
        tester,
        Directionality(
          textDirection: TextDirection.rtl,
          child: tablet(
            body: Builder(
              builder: (context) {
                bodyPadding = MediaQuery.paddingOf(context);
                return const SizedBox.expand(key: _bodyKey);
              },
            ),
          ),
        ),
        width: 932,
        height: 430,
        padding: padding,
      );

      expect(
        tester.getRect(find.byType(AppNavRail)),
        const Rect.fromLTRB(932 - 124, 0, 932, 430),
      );
      final strip = find.byKey(const ValueKey('tablet-trailing-inset'));
      expect(tester.getRect(strip), const Rect.fromLTRB(0, 0, 30, 430));
      expect(
        tester.widget<ColoredBox>(strip).color,
        appLightTheme.scaffoldBackgroundColor,
      );
      final geometry = ShellGeometry.maybeOf(
        tester.element(find.byKey(_bodyKey)),
      )!;
      expect(geometry.content, const Rect.fromLTRB(30, 0, 808, 430));
      expect(tester.getRect(find.byKey(_bodyKey)), geometry.content);
      expect(bodyPadding, const EdgeInsets.fromLTRB(0, 24, 0, 20));
      // The items sit inside the rail's 80 dp, clear of the right inset.
      final home = tester.getRect(
        find.descendant(
          of: find.byType(AppNavRail),
          matching: findDz(DzIcons.home),
        ),
      );
      expect(home.center.dx, closeTo(808 + AppSize.railCompact / 2, 0.5));
      expectNoOverflow(tester);
    });

    testWidgets('a landscape notch on both sides: the rail clears the '
        'leading one, list rows end before the trailing one', (tester) async {
      const padding = EdgeInsets.fromLTRB(44, 0, 47, 21);
      await pumpTablet(
        tester,
        tablet(
          body: ListView.builder(
            itemCount: 20,
            itemExtent: 48,
            itemBuilder: (context, i) =>
                ColoredBox(color: Colors.transparent, key: ValueKey('row-$i')),
          ),
        ),
        width: 932,
        height: 430,
        padding: padding,
      );

      final row = tester.getRect(find.byKey(const ValueKey('row-0')));
      expect(row.right, lessThanOrEqualTo(932 - 47));
      expect(row.left, greaterThanOrEqualTo(44 + AppSize.railCompact));
      final home = tester.getRect(
        find.descendant(
          of: find.byType(AppNavRail),
          matching: findDz(DzIcons.home),
        ),
      );
      expect(home.left, greaterThanOrEqualTo(44));
      expect(home.center.dx, closeTo(44 + AppSize.railCompact / 2, 0.5));
      expectNoOverflow(tester);
    });

    testWidgets('a ShellBottomInsetSliver is as tall as the bottom inset', (
      tester,
    ) async {
      await pumpTablet(
        tester,
        tablet(
          body: const CustomScrollView(
            slivers: [
              SliverToBoxAdapter(child: SizedBox(height: 10)),
              ShellBottomInsetSliver(),
            ],
          ),
        ),
        padding: const EdgeInsets.only(bottom: 20),
      );

      expect(
        tester
            .widget<SizedBox>(
              find.descendant(
                of: find.byType(ShellBottomInsetSliver),
                matching: find.byType(SizedBox),
              ),
            )
            .height,
        20,
      );
    });

    testWidgets('phones and desktop ignore the layout', (tester) async {
      await pumpTablet(tester, tablet(), width: 599);
      expect(find.byType(AppFloatingBottomBar), findsOneWidget);
      expect(find.byType(AppNavRail), findsNothing);

      for (final width in [1200.0, 1440.0]) {
        await pumpTablet(tester, tablet(), width: width, height: 900);
        final rail = tester.widget<AppNavRail>(find.byType(AppNavRail));
        expect(rail.extended, isTrue);
        expect(find.byKey(_sideKey), findsOneWidget);
        // (At 1200 the side column squeezes the column, as today.)
        if (width == 1440) {
          expectSize(tester, find.byKey(_bodyKey), width: 600 - 2);
        }
      }
    });

    testWidgets('boundaries: the chrome at each side of 600, 840 and 1200', (
      tester,
    ) async {
      for (final width in kBoundaryWidths) {
        await pumpTablet(tester, tablet(), width: width, height: 900);
        final band = ShellBand.of(width);
        final rail = tester
            .widgetList<AppNavRail>(find.byType(AppNavRail))
            .firstOrNull;
        expect(
          rail?.extended,
          band.isTablet
              ? isFalse
              : band == ShellBand.desktop
              ? isTrue
              : isNull,
          reason: '$width',
        );
        expect(
          find.byType(AppFloatingBottomBar),
          band == ShellBand.phone ? findsOneWidget : findsNothing,
          reason: '$width',
        );
        expectNoOverflow(tester);
      }
    });

    testWidgets('focus order: the rail (its one Tab stop), then the pane', (
      tester,
    ) async {
      await pumpTablet(
        tester,
        tablet(
          selected: 3,
          body: Center(
            child: TextButton(onPressed: () {}, child: const Text('in pane')),
          ),
        ),
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(
        Focus.of(tester.element(inRail(findDz(DzIcons.bell)))).hasPrimaryFocus,
        isTrue,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(
        Focus.of(tester.element(find.text('in pane'))).hasPrimaryFocus,
        isTrue,
      );
    });

    testWidgets('More is handed the pages it holds', (tester) async {
      final folded = <List<int>>[];
      await pumpTablet(
        tester,
        tablet(onMoreFolded: (anchor, rows) => folded.add(rows)),
        width: 1024,
        height: 640,
      );

      expect(inRail(findDz(DzIcons.list)), findsNothing);
      await tester.tap(inRail(findDz(DzIcons.more)));
      expect(folded, [
        [5, 6, 7, 8],
      ]);
    });

    // The tablet matrix: 5 widths x 2 scales x 2 themes, portrait,
    // then the landscape heights (R2 and R3 included).
    forEachThemeAndWidth(
      'no overflow; regions sum to W; 48 dp compose target',
      (tester, env) async {
        for (final height in {env.size.height, ...kTabletLandscapeHeights}) {
          await pumpTablet(
            tester,
            tablet(),
            width: env.size.width,
            height: height,
            brightness: env.brightness,
            textScale: env.textScale,
          );

          expectNoOverflow(tester);
          final rail = tester.getRect(find.byType(AppNavRail));
          final body = tester.getRect(find.byKey(_bodyKey));
          expect(rail.left, 0);
          expect(rail.width, AppSize.railCompact);
          expect(body.left, rail.right);
          expect(rail.width + body.width, env.size.width);
          expectMinTarget(tester, inRail(find.byTooltip('New post')));
        }
      },
      widths: kTabletMatrixWidths,
      textScales: kTabletTextScales,
      heights: kTabletHeights,
    );
  });

  group('list pane (band B, tablet layout, T4)', () {
    const masterKey = Key('master');

    Widget shell() => ResponsiveScaffold(
      selectedIndex: 0,
      onDestinationSelected: (_) {},
      destinations: _destinations,
      create: ShellFabAction(
        tooltip: 'New post',
        icon: DzIcons.compose,
        onPressed: () {},
      ),
      sideColumn: const SizedBox(key: _sideKey, height: 10),
      masterPane: const SizedBox.expand(key: masterKey),
      body: const SizedBox.expand(key: _bodyKey),
    );

    Future<void> pumpAt(WidgetTester tester, Widget child, double width) =>
        pumpThemed(
          tester,
          MediaQuery(
            data: MediaQueryData(size: Size(width, 768)),
            child: child,
          ),
          size: Size(width, 768),
          useScaffold: false,
        );

    for (final (width, list, detail) in const [
      (840.0, 320.0, 439.0),
      (1024.0, 360.0, 583.0),
      (1199.0, 360.0, 758.0),
    ]) {
      testWidgets('${width.toInt()} dp: rail | list ${list.toInt()} | '
          'hairline | detail ${detail.toInt()}', (tester) async {
        await pumpAt(tester, shell(), width);

        expect(
          tester.getRect(find.byKey(masterKey)),
          Rect.fromLTWH(80, 0, list, 768),
        );
        expect(
          tester.getRect(find.byKey(_bodyKey)),
          Rect.fromLTWH(80 + list + 1, 0, detail, 768),
        );
        expect(find.byKey(_sideKey), findsNothing);
      });
    }

    for (final width in [600.0, 839.0]) {
      testWidgets('band A (${width.toInt()} dp): no list pane, the body keeps '
          'the content', (tester) async {
        await pumpAt(tester, shell(), width);

        expect(find.byKey(masterKey), findsNothing);
        expect(
          tester.getRect(find.byKey(_bodyKey)),
          Rect.fromLTWH(80, 0, width - 80, 768),
        );
      });
    }

    testWidgets('desktop keeps it in place of the side column', (tester) async {
      await pumpAt(tester, shell(), 1300);

      expect(find.byKey(masterKey), findsOneWidget);
      // The line at its start is part of it.
      expect(tester.getSize(find.byKey(masterKey)).width, 360 - 1);
      expect(find.byKey(_sideKey), findsNothing);
    });
  });
}
