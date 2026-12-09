import 'package:dzeroth/shared/widgets/primitives/display/app_avatar.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_facepile.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

const _people = [
  AppAvatarStackItem(name: 'Ada'),
  AppAvatarStackItem(name: 'Bo'),
  AppAvatarStackItem(name: 'Cy'),
  AppAvatarStackItem(name: 'Di'),
];

Future<void> _pump(
  WidgetTester tester,
  Widget pile, {
  TextDirection direction = TextDirection.ltr,
}) => tester.pumpWidget(
  MaterialApp(
    home: Directionality(
      textDirection: direction,
      child: Scaffold(
        body: Align(alignment: AlignmentDirectional.topStart, child: pile),
      ),
    ),
  ),
);

Rect _slot(WidgetTester tester, int i) =>
    tester.getRect(find.byKey(ValueKey('app-facepile-$i')));

void main() {
  testWidgets('shows three, overlapping by a quarter of the diameter', (
    tester,
  ) async {
    await _pump(tester, const AppFacepile(items: _people, size: 40));
    expect(find.byType(AppAvatar), findsNWidgets(3));
    expect(find.byKey(const ValueKey('app-facepile-3')), findsNothing);
    final a = _slot(tester, 0);
    final b = _slot(tester, 1);
    final c = _slot(tester, 2);
    expect(a.size, const Size(40, 40));
    // Each starts 30 dp after the one before: a 10 dp (25 %) overlap.
    expect(b.left - a.left, 30);
    expect(a.right - b.left, 10);
    expect(c.left - b.left, 30);
    expect(tester.getSize(find.byType(AppFacepile)), const Size(100, 40));
  });

  testWidgets('the start-most avatar is painted last, on top', (tester) async {
    await _pump(tester, const AppFacepile(items: _people));
    final stack = tester.widget<Stack>(
      find.descendant(
        of: find.byType(AppFacepile),
        matching: find.byType(Stack),
      ),
    );
    // A Stack paints its children in order: the last child is on top.
    expect(stack.children.map((c) => c.key).toList(), const [
      ValueKey('app-facepile-2'),
      ValueKey('app-facepile-1'),
      ValueKey('app-facepile-0'),
    ]);
  });

  testWidgets('start-most is on the right in RTL', (tester) async {
    await _pump(
      tester,
      const AppFacepile(items: _people, size: 40),
      direction: TextDirection.rtl,
    );
    expect(_slot(tester, 0).left - _slot(tester, 1).left, 30);
  });

  testWidgets('draws nothing for no people, and adds no semantics', (
    tester,
  ) async {
    await _pump(tester, const AppFacepile(items: []));
    expect(find.byType(AppAvatar), findsNothing);
    await _pump(tester, const AppFacepile(items: _people));
    expect(find.bySemanticsLabel(RegExp('Ada|Bo|Cy')), findsNothing);
  });

  testWidgets('the ring takes the given colour', (tester) async {
    await _pump(
      tester,
      const AppFacepile(items: _people, ringColor: Color(0xFF0D1528)),
    );
    final ring = tester.widget<DecoratedBox>(
      find
          .descendant(
            of: find.byKey(const ValueKey('app-facepile-0')),
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    expect((ring.decoration as BoxDecoration).color, const Color(0xFF0D1528));
  });
}
