import 'package:dzeroth/features/messages/presentation/widgets/sliver_keep_place.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// A reversed list of rows, newest first, as both thread screens draw one.

void main() {
  late ScrollController scroll;
  setUp(() => scroll = ScrollController());
  tearDown(() => scroll.dispose());

  Future<void> pump(
    WidgetTester tester,
    List<String> newestFirst, {
    Map<String, double> heights = const {},
    double width = 400,
  }) {
    final index = {
      for (var i = 0; i < newestFirst.length; i++) newestFirst[i]: i,
    };
    return tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: width,
            child: CustomScrollView(
              controller: scroll,
              reverse: true,
              slivers: [
                const SliverToBoxAdapter(child: SizedBox(height: 8)),
                SliverMainAxisGroup(
                  slivers: [
                    SliverKeepPlace(
                      slack: 24,
                      child: SliverList.builder(
                        itemCount: newestFirst.length,
                        findChildIndexCallback: (key) =>
                            index[(key as ValueKey<String>).value],
                        itemBuilder: (_, i) => SizedBox(
                          key: ValueKey(newestFirst[i]),
                          // Rows of many heights.
                          height:
                              heights[newestFirst[i]] ??
                              40.0 + newestFirst[i].hashCode % 50,
                          child: Text(newestFirst[i]),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<String> rows(int from, int to) => [
    for (var i = to; i >= from; i--) 'm$i',
  ];

  /// The name of a row in the middle of the screen.
  String reading(WidgetTester tester) {
    for (final e in find.byType(Text).evaluate()) {
      final name = (e.widget as Text).data!;
      final y = tester.getCenter(find.text(name)).dy;
      if (y > 250 && y < 350) return name;
    }
    fail('no row there');
  }

  testWidgets('scrolled up, new messages do not move the text, near the end '
      'and far from it', (tester) async {
    for (final offset in [60.0, 2000.0]) {
      await pump(tester, rows(1, 100));
      scroll.jumpTo(offset);
      await tester.pump();
      final name = reading(tester);
      final at = tester.getRect(find.text(name));
      await pump(tester, rows(1, 101));
      expect(tester.getRect(find.text(name)), at, reason: '$offset, one');
      await pump(tester, rows(1, 108));
      expect(tester.getRect(find.text(name)), at, reason: '$offset, more');
      scroll.jumpTo(0);
      await tester.pump();
    }
  });

  testWidgets('at the newest end new messages push the old ones up', (
    tester,
  ) async {
    await pump(tester, rows(1, 100));
    for (final offset in [0.0, 20.0]) {
      scroll.jumpTo(offset);
      await tester.pump();
      final before = scroll.offset;
      await pump(tester, rows(1, offset == 0 ? 101 : 102));
      expect(scroll.offset, before);
    }
    expect(find.text('m102'), findsOneWidget);
  });

  testWidgets(
    'a row below the screen that grows or goes does not move the text',
    (tester) async {
      await pump(tester, rows(1, 100));
      scroll.jumpTo(300);
      await tester.pump();
      final name = reading(tester);
      final at = tester.getRect(find.text(name));
      Finder row(String name) => find.text(name, skipOffstage: false);
      final lowest = [
        for (final e in find.byType(Text, skipOffstage: false).evaluate())
          (e.widget as Text).data!,
      ].firstWhere((n) => tester.getTopLeft(row(n)).dy >= 600);
      await pump(tester, rows(1, 100), heights: {lowest: 200});
      expect(tester.getRect(find.text(name)).top, at.top);
      await pump(tester, rows(1, 100)..remove(lowest));
      expect(tester.getRect(find.text(name)).top, at.top);
    },
  );

  testWidgets('older pages, and the way back to the newest, are as in any '
      'list', (tester) async {
    await pump(tester, rows(50, 100));
    scroll.jumpTo(1000);
    await tester.pump();
    final name = reading(tester);
    final at = tester.getRect(find.text(name));
    await pump(tester, rows(1, 103));
    expect(tester.getRect(find.text(name)), at);
    scroll.animateTo(
      0,
      duration: const Duration(milliseconds: 200),
      curve: Curves.linear,
    );
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    // One arrives on the way down.
    await pump(tester, rows(1, 104));
    await tester.pumpAndSettle();
    expect(scroll.offset, 0);
    expect(find.text('m104'), findsOneWidget);
    expect(tester.getBottomLeft(find.text('m104')).dy, lessThanOrEqualTo(600));
  });
}
