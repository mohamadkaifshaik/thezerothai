import 'package:dzeroth/features/messages/presentation/widgets/sliver_top_when_short.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const screen = 600.0;
  late ScrollController controller;
  late List<int> built;
  late List<int> tapped;

  setUp(() {
    controller = ScrollController();
    built = [];
    tapped = [];
  });
  tearDown(() => controller.dispose());

  Future<void> pump(WidgetTester tester, int rows, {double height = screen}) =>
      tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              height: height,
              child: CustomScrollView(
                reverse: true,
                controller: controller,
                slivers: [
                  const SliverToBoxAdapter(child: SizedBox(height: 8)),
                  SliverTopWhenShort(
                    child: SliverMainAxisGroup(
                      slivers: [
                        SliverList.builder(
                          itemCount: rows,
                          itemBuilder: (context, i) {
                            built.add(i);
                            return GestureDetector(
                              onTap: () => tapped.add(i),
                              behavior: HitTestBehavior.opaque,
                              child: SizedBox(
                                height: 50,
                                child: Text('row $i'),
                              ),
                            );
                          },
                        ),
                        const SliverToBoxAdapter(child: SizedBox(height: 12)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

  double top(int i) => tester0.getTopLeft(find.text('row $i')).dy;

  testWidgets('a short thread starts at the top, newest at the bottom of it, '
      'takes taps where it is drawn and does not scroll', (tester) async {
    tester0 = tester;
    await pump(tester, 3);
    expect(top(2), 12, reason: 'the oldest under the header');
    expect(top(1), 62);
    expect(top(0), 112);
    await tester.tap(find.text('row 1'));
    expect(tapped, [1]);
    await tester.tapAt(const Offset(400, 400));
    expect(tapped, [1], reason: 'nothing in the empty space');
    expect(controller.position.maxScrollExtent, 0);
  });

  testWidgets('one that does not fit is anchored at the newest and scrolls to '
      'the oldest and back', (tester) async {
    tester0 = tester;
    await pump(tester, 200);
    expect(top(0), screen - 8 - 50);
    expect(built.length, lessThan(40), reason: 'only the rows near the screen');
    controller.jumpTo(controller.position.maxScrollExtent);
    await tester.pumpAndSettle();
    controller.jumpTo(controller.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(top(199), 12);
    controller.jumpTo(0);
    await tester.pump();
    expect(top(0), screen - 8 - 50);
  });

  testWidgets('growing past the screen, and a keyboard over it, keep the '
      'newest row in place', (tester) async {
    tester0 = tester;
    for (var rows = 9; rows <= 13; rows++) {
      await pump(tester, rows);
      final content = rows * 50.0 + 12 + 8;
      expect(top(0), content <= screen ? 12 + (rows - 1) * 50 : screen - 58);
    }
    await pump(tester, 5);
    expect(top(4), 12);
    await pump(tester, 5, height: 200);
    expect(top(0), 200 - 58, reason: 'it no longer fits');
    await pump(tester, 5);
    expect(top(4), 12);
  });
}

late WidgetTester tester0;
