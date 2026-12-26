import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_focus_ring.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_ink_well.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/app_menu_item_row.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/helpers/focus_walk.dart';

void main() {
  Future<void> pump(WidgetTester tester, Widget child, {ThemeData? theme}) =>
      tester.pumpWidget(
        MaterialApp(
          theme: theme ?? appLightTheme,
          home: Scaffold(body: Center(child: child)),
        ),
      );

  void keyboard() {
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTraditional;
    addTearDown(
      () => FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.automatic,
    );
  }

  Finder ringOf(String text) => find.descendant(
    of: find.ancestor(of: find.text(text), matching: find.byType(AppFocusEdge)),
    matching: find.byWidgetPredicate(AppFocusEdge.isRing),
  );

  Future<void> tab(WidgetTester tester) async {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
  }

  for (final (name, theme) in [
    ('light', appLightTheme),
    ('dark', appDarkTheme),
  ]) {
    testWidgets('a row shows its keyboard focus, $name', (tester) async {
      await pump(
        tester,
        theme: theme,
        AppInkWell(
          onTap: () {},
          child: const SizedBox(width: 200, height: 48, child: Text('Row')),
        ),
      );
      final stops = await walkFocus(tester);
      expect(stops, hasLength(1));
      expect(stops.single.isSeen, isTrue, reason: '$stops');
    });

    testWidgets('it shows on a fill of the ring\'s own colour, $name', (
      tester,
    ) async {
      await pump(
        tester,
        theme: theme,
        Material(
          color: theme.colorScheme.primary,
          child: AppInkWell(
            onTap: () {},
            child: const SizedBox(width: 200, height: 48),
          ),
        ),
      );
      expect((await walkFocus(tester)).single.isSeen, isTrue);
    });
  }

  testWidgets('a row has no ring while a button inside it has the focus', (
    tester,
  ) async {
    keyboard();
    await pump(
      tester,
      AppInkWell(
        onTap: () {},
        child: SizedBox(
          width: 200,
          height: 100,
          child: Column(
            children: [
              const Text('Row'),
              AppInkWell(onTap: () {}, child: const Text('Inner')),
            ],
          ),
        ),
      ),
    );
    await tab(tester);
    expect(ringOf('Row'), findsOneWidget);
    await tab(tester);
    expect(find.byWidgetPredicate(AppFocusEdge.isRing), findsOneWidget);
    expect(ringOf('Inner'), findsOneWidget);
  });

  testWidgets('what is inside keeps its state when the focus comes', (
    tester,
  ) async {
    keyboard();
    await pump(
      tester,
      AppInkWell(
        onTap: () {},
        child: const ExcludeFocus(
          child: SizedBox(width: 200, child: TextField()),
        ),
      ),
    );
    final before = tester.state(find.byType(TextField));
    await tab(tester);
    expect(find.byWidgetPredicate(AppFocusEdge.isRing), findsOneWidget);
    expect(tester.state(find.byType(TextField)), same(before));
  });

  testWidgets('it goes when the pointer takes over', (tester) async {
    keyboard();
    await pump(tester, AppInkWell(onTap: () {}, child: const Text('Row')));
    await tab(tester);
    expect(ringOf('Row'), findsOneWidget);
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTouch;
    await tester.pump();
    expect(ringOf('Row'), findsNothing);
  });

  testWidgets('the ring takes no room', (tester) async {
    keyboard();
    await pump(
      tester,
      AppInkWell(
        onTap: () {},
        focusOutset: AppFocusEdge.aroundText,
        child: const SizedBox(width: 90, height: 20, child: Text('Row')),
      ),
    );
    final before = tester.getRect(find.byType(AppInkWell));
    await tab(tester);
    expect(ringOf('Row'), findsOneWidget);
    expect(tester.getRect(find.byType(AppInkWell)), before);
  });

  testWidgets('a round control shows its keyboard focus', (tester) async {
    await pump(
      tester,
      AppInkResponse(onTap: () {}, child: const SizedBox.square(dimension: 40)),
    );
    expect((await walkFocus(tester)).single.isSeen, isTrue);
  });

  testWidgets('Material\'s own buttons show their keyboard focus', (
    tester,
  ) async {
    await pump(
      tester,
      Column(
        children: [
          IconButton(onPressed: () {}, icon: const Icon(Icons.add)),
          TextButton(onPressed: () {}, child: const Text('Text')),
          OutlinedButton(onPressed: () {}, child: const Text('Outlined')),
          FilledButton(onPressed: () {}, child: const Text('Filled')),
          MenuItemButton(onPressed: () {}, child: const Text('Item')),
        ],
      ),
    );
    final stops = await walkFocus(tester);
    expect(stops, hasLength(5));
    expect(stops.where((stop) => !stop.isSeen), isEmpty);
  });

  testWidgets('a button with a ring around it has no second one', (
    tester,
  ) async {
    keyboard();
    await pump(
      tester,
      AppFocusRing(
        child: IconButton(onPressed: () {}, icon: const Icon(Icons.add)),
      ),
    );
    await tab(tester);
    expect(find.byWidgetPredicate(AppFocusEdge.isRing), findsNothing);
  });

  testWidgets('a list tile in a ring shows its keyboard focus', (tester) async {
    await pump(
      tester,
      AppFocusRing(
        onPicture: true,
        radius: 0,
        child: ListTile(title: const Text('Tile'), onTap: () {}),
      ),
    );
    expect((await walkFocus(tester)).single.isSeen, isTrue);
  });

  testWidgets('a menu shows which entry has the focus', (tester) async {
    await pump(
      tester,
      PopupMenuButton<int>(
        itemBuilder: (_) => const [
          PopupMenuItem(
            value: 1,
            child: AppMenuItemRow(icon: DzIcons.flag, label: 'One'),
          ),
          PopupMenuItem(
            value: 2,
            child: AppMenuItemRow(icon: DzIcons.share, label: 'Two'),
          ),
        ],
      ),
    );
    await tester.tap(find.byType(PopupMenuButton<int>));
    await tester.pumpAndSettle();
    final stops = await walkFocus(tester);
    expect(stops.length, greaterThanOrEqualTo(2));
    expect(stops.where((stop) => !stop.isSeen), isEmpty);
  });
}
