import 'package:dzeroth/features/timeline/presentation/widgets/keyboard_feed_rows.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The `j` / `k` selection of a feed's rows (roadmap P2-2, W8).
void main() {
  const count = 30;
  const rowHeight = 150.0;
  late FeedKeyboardRows rows;
  late List<int> opened;
  late ScrollController controller;

  setUp(() {
    rows = FeedKeyboardRows();
    opened = [];
    controller = ScrollController();
  });

  tearDown(() => controller.dispose());

  /// Rows 0..29; [gaps] are rows j/k skip.
  Future<void> pump(WidgetTester tester, {Set<int> gaps = const {}}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(600, 500);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView.builder(
            controller: controller,
            itemCount: count,
            itemBuilder: (context, index) => gaps.contains(index)
                ? SizedBox(key: ValueKey('gap-$index'), height: 40)
                : KeyboardFeedRow(
                    key: ValueKey('row-$index'),
                    rows: rows,
                    index: index,
                    onOpen: () => opened.add(index),
                    child: SizedBox(
                      height: rowHeight,
                      child: Text('post $index'),
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  bool move(WidgetTester tester, int step, {Set<int> gaps = const {}}) =>
      rows.move(
        step,
        itemCount: count,
        selectable: (index) => !gaps.contains(index),
        reduceMotion: true,
      );

  int? focused(WidgetTester tester) {
    for (var i = 0; i < count; i++) {
      final finder = find.byKey(ValueKey('row-$i'));
      if (finder.evaluate().isEmpty) continue;
      final node = Focus.of(
        tester.element(
          find.descendant(of: finder, matching: find.text('post $i')),
        ),
      );
      if (node.hasPrimaryFocus) return i;
    }
    return null;
  }

  testWidgets('the first j selects the first visible row, then steps', (
    tester,
  ) async {
    await pump(tester);
    controller.jumpTo(rowHeight * 4 + 20);
    await tester.pumpAndSettle();

    expect(move(tester, 1), isTrue);
    await tester.pumpAndSettle();
    expect(focused(tester), 4);

    expect(move(tester, 1), isTrue);
    await tester.pumpAndSettle();
    expect(focused(tester), 5);
    // Scrolled so the selected row's top is near the top of the feed.
    final top = tester.getRect(find.byKey(const ValueKey('row-5'))).top;
    expect(top, closeTo((500 - rowHeight) * kKeyboardFeedRowAlignment, 1));

    expect(move(tester, -1), isTrue);
    await tester.pumpAndSettle();
    expect(focused(tester), 4);
  });

  testWidgets('the selected row draws a focus ring', (tester) async {
    await pump(tester);
    BoxDecoration ring() =>
        tester
                .widget<DecoratedBox>(
                  find
                      .descendant(
                        of: find.byKey(const ValueKey('row-0')),
                        matching: find.byType(DecoratedBox),
                      )
                      .first,
                )
                .decoration
            as BoxDecoration;
    expect(ring().border, isNull);
    move(tester, 1);
    await tester.pumpAndSettle();
    expect(ring().border, isNotNull);
  });

  testWidgets('Enter opens the selected row', (tester) async {
    await pump(tester);
    move(tester, 1);
    await tester.pumpAndSettle();
    move(tester, 1);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(opened, [1]);
  });

  testWidgets('gaps are skipped both ways', (tester) async {
    const gaps = {1, 2};
    await pump(tester, gaps: gaps);
    move(tester, 1, gaps: gaps);
    await tester.pumpAndSettle();
    expect(focused(tester), 0);
    move(tester, 1, gaps: gaps);
    await tester.pumpAndSettle();
    expect(focused(tester), 3);
    move(tester, -1, gaps: gaps);
    await tester.pumpAndSettle();
    expect(focused(tester), 0);
  });

  testWidgets('k on the first row stays there', (tester) async {
    await pump(tester);
    move(tester, 1);
    await tester.pumpAndSettle();
    expect(move(tester, -1), isTrue);
    await tester.pumpAndSettle();
    expect(focused(tester), 0);
  });

  testWidgets('a row scrolled away gives way to the first visible one', (
    tester,
  ) async {
    await pump(tester);
    move(tester, 1);
    await tester.pumpAndSettle();
    expect(focused(tester), 0);
    controller.jumpTo(rowHeight * 10 + 20);
    await tester.pumpAndSettle();
    move(tester, 1);
    await tester.pumpAndSettle();
    expect(focused(tester), 10);
  });
}
