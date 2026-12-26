import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/app_tab_bar.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/rigs/theme_harness.dart';

const _tabs = [
  AppTab(label: 'For you'),
  AppTab(label: 'Following'),
  AppTab(label: 'AI'),
  AppTab(label: 'Crypto'),
];

/// Too long to share 390 equally.
const _long = [
  AppTab(label: 'For you'),
  AppTab(label: 'Following'),
  AppTab(label: 'A much longer feed'),
  AppTab(label: 'Another long one'),
];

Widget _bar({
  List<AppTab> tabs = _tabs,
  int selected = 0,
  ValueChanged<int>? onChanged,
  TabController? controller,
  bool startAligned = false,
}) => Align(
  alignment: Alignment.topCenter,
  child: AppTabBar(
    tabs: tabs,
    selectedIndex: selected,
    onChanged: onChanged ?? (_) {},
    controller: controller,
    startAligned: startAligned,
    semanticLabel: 'Timelines',
  ),
);

/// The bar under the chosen tab as painted right now (global rect).
Rect _line(WidgetTester tester) {
  for (final element
      in find
          .descendant(
            of: find.byType(AppTabBar),
            matching: find.byType(CustomPaint),
          )
          .evaluate()) {
    final rect = debugTabBarRect(element.renderObject!);
    if (rect != null) return rect;
  }
  fail('no bar painted under a tab');
}

Rect _label(WidgetTester tester, String text) =>
    tester.getRect(find.text(text));

/// The tab cell (its InkWell) of [text].
Rect _cell(WidgetTester tester, String text) => tester.getRect(
  find.ancestor(of: find.text(text), matching: find.byType(InkWell)).first,
);

void main() {
  group('AppTabBar', () {
    testWidgets('tabs share the width; 48 dp over a hairline; a 36 x 3 bar '
        'under the middle of the chosen one', (tester) async {
      await pumpThemed(tester, _bar(selected: 1), size: const Size(800, 844));
      final bar = tester.getRect(find.byType(AppTabBar));
      expect(bar.height, 48 + 1);
      final cells = [for (final t in _tabs) _cell(tester, t.label)];
      expect(cells.first.left, 4);
      expect(cells.last.right, closeTo(800 - 4, .01));
      for (final cell in cells) {
        expect(cell.width, closeTo((800 - 8) / 4, .01));
      }
      final line = _line(tester);
      expect(line.size, const Size(36, 3));
      expect(line.center.dx, closeTo(cells[1].center.dx, .01));
      expect(line.bottom, bar.bottom);
      expect(
        tester.renderObject(find.byKey(AppTabBar.hairlineKey)),
        paints..rect(rect: const Rect.fromLTRB(0, 48, 800, 49)),
      );
    });

    testWidgets('labels are 15 at 700 chosen and 600 not, never colour alone', (
      tester,
    ) async {
      await pumpThemed(tester, _bar(selected: 1));
      final chosen = tester.widget<Text>(find.text('Following')).style!;
      final other = tester.widget<Text>(find.text('For you')).style!;
      expect((chosen.fontSize, chosen.fontWeight), (15, FontWeight.w700));
      expect((other.fontSize, other.fontWeight), (15, FontWeight.w600));
      final colors = buildAppTheme(brightness: Brightness.light).colorScheme;
      expect(chosen.color, colors.onSurface);
      expect(other.color, colors.onSurfaceVariant);
    });

    testWidgets('a label too long for its share takes it from the others', (
      tester,
    ) async {
      await pumpThemed(
        tester,
        _bar(
          tabs: const [
            AppTab(label: 'A'),
            AppTab(label: 'Sunday Sketchers'),
            AppTab(label: 'B'),
          ],
        ),
        size: const Size(390, 844),
      );
      final long = _cell(tester, 'Sunday Sketchers');
      final label = _label(tester, 'Sunday Sketchers');
      expect(long.width, greaterThan(382 / 3));
      expect(label.left - long.left, inInclusiveRange(4, 5));
      final a = _cell(tester, 'A').width;
      expect(_cell(tester, 'B').width, closeTo(a, .01));
      expect(2 * a + long.width, closeTo(382, .01));
      expect(find.byType(SingleChildScrollView), findsNothing);
    });

    testWidgets('labels that do not all fit scroll whole, 24 apart, '
        '16 from the edge', (tester) async {
      await pumpThemed(tester, _bar(tabs: _long), size: const Size(390, 844));
      expect(_label(tester, 'For you').left, 16);
      expect(
        _label(tester, 'Following').left - _label(tester, 'For you').right,
        closeTo(24, .01),
      );
      expect(_label(tester, 'Another long one').right, greaterThan(390));
      expect(tester.takeException(), isNull);
    });

    testWidgets('startAligned never spreads', (tester) async {
      await pumpThemed(
        tester,
        _bar(startAligned: true),
        size: const Size(1200, 844),
      );
      expect(_label(tester, 'For you').left, 16);
      expect(_cell(tester, 'Crypto').right, lessThan(500));
    });

    for (final brightness in Brightness.values) {
      testWidgets('grows at 2x text in ${brightness.name}', (tester) async {
        await pumpThemed(
          tester,
          _bar(),
          size: const Size(360, 800),
          textScale: 2,
          brightness: brightness,
        );
        expect(tester.takeException(), isNull);
        expect(
          tester.getSize(find.byType(AppTabBar)).height,
          greaterThan(48 + 1),
        );
      });
    }

    testWidgets('the bar follows a swipe: half way is half way', (
      tester,
    ) async {
      final controller = TabController(length: 4, vsync: const TestVSync());
      addTearDown(controller.dispose);
      await pumpThemed(
        tester,
        _bar(tabs: _long, controller: controller),
        size: const Size(390, 844),
      );
      final a = _cell(tester, 'For you').center.dx;
      final b = _cell(tester, 'Following').center.dx;
      expect(_line(tester).center.dx, closeTo(a, .01));
      controller.offset = .5;
      await tester.pump();
      expect(_line(tester).center.dx, closeTo((a + b) / 2, .01));

      // A far tab is brought into view whole.
      controller.offset = 0;
      controller.animateTo(3);
      await tester.pumpAndSettle();
      final shown = _label(tester, 'Another long one');
      expect(_line(tester).center.dx, closeTo(shown.center.dx, .01));
      expect(shown.left, greaterThanOrEqualTo(0));
      expect(shown.right, lessThanOrEqualTo(390));
    });

    testWidgets('without a controller it eases to a new choice', (
      tester,
    ) async {
      final selected = ValueNotifier(0);
      addTearDown(selected.dispose);
      await pumpThemed(
        tester,
        ValueListenableBuilder<int>(
          valueListenable: selected,
          builder: (context, index, _) => _bar(selected: index),
        ),
      );
      final a = _cell(tester, 'For you').center.dx;
      final b = _cell(tester, 'Following').center.dx;
      selected.value = 1;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(_line(tester).center.dx, inExclusiveRange(a, b));
      await tester.pumpAndSettle();
      expect(_line(tester).center.dx, closeTo(b, .01));
    });

    testWidgets('reduce motion: the bar jumps, never in between', (
      tester,
    ) async {
      final controller = TabController(length: 4, vsync: const TestVSync());
      addTearDown(controller.dispose);
      await pumpThemed(
        tester,
        _bar(controller: controller),
        disableAnimations: true,
      );
      controller.offset = .4;
      await tester.pump();
      expect(
        _line(tester).center.dx,
        closeTo(_cell(tester, 'For you').center.dx, .01),
      );
      controller.offset = .6;
      await tester.pump();
      expect(
        _line(tester).center.dx,
        closeTo(_cell(tester, 'Following').center.dx, .01),
      );
    });

    testWidgets('a single tab is valid (Home: Following only)', (tester) async {
      await pumpThemed(tester, _bar(tabs: const [AppTab(label: 'Following')]));
      expect(tester.takeException(), isNull);
      expect(_line(tester).width, 36);
    });

    testWidgets('tapping a tab reports its index', (tester) async {
      final picked = <int>[];
      await pumpThemed(tester, _bar(onChanged: picked.add));
      await tester.tap(find.text('AI'));
      expect(picked, [2]);
    });

    testWidgets('semantics: a mutually exclusive group, the selected tab is '
        'flagged', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpThemed(tester, _bar(selected: 1));

      expect(
        tester.getSemantics(find.text('Following')),
        isSemantics(
          label: 'Following',
          isButton: true,
          isSelected: true,
          hasSelectedState: true,
          isInMutuallyExclusiveGroup: true,
          hasTapAction: true,
        ),
      );
      expect(
        tester.getSemantics(find.text('For you')),
        isSemantics(
          label: 'For you',
          isButton: true,
          isSelected: false,
          hasSelectedState: true,
          isInMutuallyExclusiveGroup: true,
          hasTapAction: true,
        ),
      );
      handle.dispose();
    });

    testWidgets('arrow keys move the selection while a tab has focus', (
      tester,
    ) async {
      final picked = <int>[];
      await pumpThemed(tester, _bar(selected: 1, onChanged: picked.add));

      // Give a tab keyboard focus, then use the arrows.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);

      expect(picked, [2, 0]);
    });

    testWidgets('the arrows stop at both ends', (tester) async {
      final picked = <int>[];
      await pumpThemed(tester, _bar(selected: 3, onChanged: picked.add));

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);

      expect(picked, isEmpty);
    });
  });
}
