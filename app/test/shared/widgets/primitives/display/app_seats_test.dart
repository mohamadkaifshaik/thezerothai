import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_avatar.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_facepile.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_seats.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _pump(
  WidgetTester tester,
  Widget seats, {
  double width = 360,
  TextDirection direction = TextDirection.ltr,
}) => tester.pumpWidget(
  MaterialApp(
    home: Directionality(
      textDirection: direction,
      child: Scaffold(
        body: Align(
          alignment: AlignmentDirectional.topStart,
          child: SizedBox(width: width, child: seats),
        ),
      ),
    ),
  ),
);

Finder _seats(String kind) => find.byWidgetPredicate(
  (w) =>
      w.key is ValueKey<String> &&
      (w.key! as ValueKey<String>).value.startsWith('app-seat-$kind-'),
);

void main() {
  testWidgets('a face for the host, a filled seat, and a ring per open one', (
    tester,
  ) async {
    await _pump(
      tester,
      const AppSeats(total: 6, taken: 3, faces: [AppFacepileItem(name: 'Ada')]),
    );
    expect(_seats('face'), findsOneWidget);
    expect(_seats('taken'), findsNWidgets(2));
    expect(_seats('open'), findsNWidgets(3));
    expect(find.byType(AppAvatar), findsOneWidget);
  });

  testWidgets('says how many are taken, once', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(
      tester,
      const AppSeats(total: 6, taken: 3, faces: [AppFacepileItem(name: 'Ada')]),
    );
    expect(find.bySemanticsLabel('3 of 6 seats taken'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Ada')), findsNothing);
    handle.dispose();
  });

  testWidgets('a full plan has no ring', (tester) async {
    await _pump(tester, const AppSeats(total: 4, taken: 4));
    expect(_seats('taken'), findsNWidgets(4));
    expect(_seats('open'), findsNothing);
  });

  testWidgets('21 seats fit a phone card, and still show one is open', (
    tester,
  ) async {
    await _pump(tester, const AppSeats(total: 21, taken: 19), width: 200);
    expect(tester.takeException(), isNull);
    expect(_seats('open'), findsOneWidget);
    expect(find.text('+13'), findsOneWidget);
    expect(tester.getSize(find.byType(AppSeats)).width, 200);
  });

  testWidgets('counts out of range are drawn as the nearest real ones', (
    tester,
  ) async {
    await _pump(tester, const AppSeats(total: 3, taken: 5));
    expect(_seats('taken'), findsNWidgets(3));
    await _pump(tester, const AppSeats(total: 3, taken: -1));
    expect(_seats('open'), findsNWidgets(3));
  });

  testWidgets('the host sits at the reading start', (tester) async {
    const seats = AppSeats(
      total: 3,
      taken: 1,
      faces: [AppFacepileItem(name: 'Ada')],
    );
    await _pump(tester, seats);
    expect(
      tester.getCenter(_seats('face')).dx,
      lessThan(tester.getCenter(_seats('open').first).dx),
    );
    await _pump(tester, seats, direction: TextDirection.rtl);
    expect(
      tester.getCenter(_seats('face')).dx,
      greaterThan(tester.getCenter(_seats('open').first).dx),
    );
  });

  testWidgets('a face keeps an edge on the dark page', (tester) async {
    Border? edge() => tester
        .widgetList<DecoratedBox>(
          find.descendant(
            of: _seats('face'),
            matching: find.byType(DecoratedBox),
          ),
        )
        .where((b) => b.position == DecorationPosition.foreground)
        .map((b) => (b.decoration as BoxDecoration).border as Border?)
        .firstOrNull;
    const seats = AppSeats(
      total: 3,
      taken: 1,
      faces: [AppFacepileItem(name: 'Ada')],
    );
    // An avatar without a photo may be navy, as the page is.
    for (final (brightness, matcher) in [
      (Brightness.dark, isNotNull),
      (Brightness.light, isNull),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(brightness: brightness),
          themeAnimationDuration: Duration.zero,
          home: const Scaffold(body: seats),
        ),
      );
      expect(edge(), matcher, reason: brightness.name);
    }
  });
}
