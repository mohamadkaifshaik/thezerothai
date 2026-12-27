import 'package:dzeroth/core/widgets/layout/app_focus_reveal.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The height of the bar that floats over the end of the page.
const double _bar = 100;
const double _header = 50;

void main() {
  Future<ScrollController> pump(
    WidgetTester tester, {
    double row = 80,
    bool pinned = false,
    bool horizontal = false,
  }) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(400, 600);
    addTearDown(tester.view.reset);
    final controller = ScrollController();
    addTearDown(controller.dispose);
    Widget item(int i) => SizedBox(
      height: horizontal ? null : row,
      width: horizontal ? row : null,
      child: TextButton(onPressed: () {}, child: Text('Row $i')),
    );
    await tester.pumpWidget(
      MaterialApp(
        builder: (_, child) => AppFocusReveal(child: child!),
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(padding: const EdgeInsets.only(bottom: _bar)),
            child: Material(
              child: CustomScrollView(
                controller: controller,
                scrollDirection: horizontal ? Axis.horizontal : Axis.vertical,
                slivers: [
                  if (pinned)
                    const SliverAppBar(
                      pinned: true,
                      toolbarHeight: _header,
                      automaticallyImplyLeading: false,
                    ),
                  SliverList.list(
                    children: [for (var i = 0; i < 20; i++) item(i)],
                  ),
                  if (!horizontal)
                    const SliverPadding(padding: EdgeInsets.only(bottom: _bar)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return controller;
  }

  Rect focused() => FocusManager.instance.primaryFocus!.rect;

  Future<void> press(WidgetTester tester, {bool back = false}) async {
    if (back) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    if (back) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
  }

  testWidgets('Tab keeps each control above the floating bar', (tester) async {
    await pump(tester);
    for (var i = 0; i < 20; i++) {
      await press(tester);
      expect(focused().bottom, lessThanOrEqualTo(600 - _bar), reason: 'row $i');
      expect(focused().top, greaterThanOrEqualTo(0), reason: 'row $i');
    }
  });

  testWidgets('back again, each is under the pinned header', (tester) async {
    await pump(tester, pinned: true);
    for (var i = 0; i < 20; i++) {
      await press(tester);
    }
    for (var i = 0; i < 19; i++) {
      await press(tester, back: true);
      expect(focused().top, greaterThanOrEqualTo(_header), reason: 'row $i');
      expect(focused().bottom, lessThanOrEqualTo(600 - _bar), reason: 'row $i');
    }
  });

  testWidgets('a control above the part on screen is scrolled to', (
    tester,
  ) async {
    final controller = await pump(tester);
    await press(tester);
    controller.jumpTo(100);
    await tester.pump();
    // Still built, but out of the window: the next one is too.
    await press(tester, back: true);
    await press(tester);
    await press(tester);
    expect(focused().top, greaterThanOrEqualTo(0));
  });

  testWidgets('the arrow keys as well', (tester) async {
    await pump(tester);
    await press(tester);
    for (var i = 0; i < 8; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(focused().bottom, lessThanOrEqualTo(600 - _bar), reason: 'row $i');
    }
  });

  testWidgets('one taller than the page stays where Flutter puts it', (
    tester,
  ) async {
    final controller = await pump(tester, row: 550);
    await press(tester);
    expect(controller.offset, 0);
  });

  testWidgets('the bar at the end does not move a sideways list', (
    tester,
  ) async {
    final controller = await pump(tester, row: 120, horizontal: true);
    await press(tester);
    await press(tester);
    expect(controller.offset, 0);
  });

  testWidgets('focus given back by the app scrolls nothing', (tester) async {
    final controller = await pump(tester);
    await press(tester);
    final node = FocusManager.instance.primaryFocus!..unfocus();
    controller.jumpTo(60);
    await tester.pump();
    node.requestFocus();
    await tester.pumpAndSettle();
    expect(controller.offset, 60);
  });
}
