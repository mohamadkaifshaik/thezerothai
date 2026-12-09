import 'package:dzeroth/shared/widgets/primitives/layout/nested_refresh.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Pull to refresh over a header that collapses and a pager of lists (Home
/// and Explore): a list's own RefreshIndicator never sees the overscroll of
/// a nested scroll, so one indicator wraps the whole view and refreshes the
/// page on screen.
void main() {
  late List<String> refreshed;

  setUp(() => refreshed = []);

  Future<TabController> pump(
    WidgetTester tester, {
    bool withPages = true,
  }) async {
    final controller = TabController(length: 2, vsync: const TestVSync());
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NestedRefresh(
            child: NestedScrollView(
              headerSliverBuilder: (_, _) => const [
                SliverToBoxAdapter(child: SizedBox(height: 120)),
              ],
              body: ListenableBuilder(
                listenable: controller,
                builder: (context, _) => TabBarView(
                  controller: controller,
                  children: [
                    for (final page in ['a', 'b'])
                      Builder(
                        builder: (context) {
                          final list = ListView(
                            children: [
                              for (var i = 0; i < 40; i++)
                                SizedBox(height: 60, child: Text('$page $i')),
                            ],
                          );
                          if (!withPages) return list;
                          return NestedRefreshTarget(
                            active:
                                controller.index == ['a', 'b'].indexOf(page),
                            onRefresh: () async => refreshed.add(page),
                            child: list,
                          );
                        },
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return controller;
  }

  Future<void> pull(WidgetTester tester, String text) async {
    await tester.fling(find.text(text), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
  }

  testWidgets('a pull at the top refreshes the page on screen', (tester) async {
    await pump(tester);
    await pull(tester, 'a 1');
    expect(refreshed, ['a']);
  });

  testWidgets('after a swipe to another page, that page refreshes', (
    tester,
  ) async {
    final controller = await pump(tester);
    controller.index = 1;
    await tester.pumpAndSettle();
    await pull(tester, 'b 1');
    expect(refreshed, ['b']);
  });

  testWidgets('a drag in the middle of a list does not refresh', (
    tester,
  ) async {
    await pump(tester);
    await tester.drag(find.text('a 3'), const Offset(0, -600));
    await tester.pumpAndSettle();
    await tester.drag(find.text('a 12'), const Offset(0, 200));
    await tester.pumpAndSettle();
    expect(refreshed, isEmpty);
  });

  testWidgets('no page offering a refresh: no indicator', (tester) async {
    await pump(tester, withPages: false);
    await tester.fling(find.text('a 1'), const Offset(0, 400), 1000);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(RefreshProgressIndicator), findsNothing);
    await tester.pumpAndSettle();
  });
}
