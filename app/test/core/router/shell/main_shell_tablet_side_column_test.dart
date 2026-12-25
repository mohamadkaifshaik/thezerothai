import 'package:dzeroth/shared/widgets/primitives/layout/app_page_bar.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/widgets/shell/app_nav_rail.dart';
import 'package:dzeroth/features/beacons/presentation/bloc/plans_session.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/app_side_column.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/fakes/fake_beacons_server.dart';
import '../../../support/fixtures/beacons_fixtures.dart';
import '../../../support/helpers/geometry.dart';
import '../../../support/rigs/context_pane_rig.dart';

/// A tablet on its side (1024 dp and wider) has room for Home's feed at its
/// full 600 dp and a column beside it: your next plans and today's trends.
/// Narrower windows keep one column.
void main() {
  late FakeBeaconsServer beacons;

  setUp(() {
    final start = DateTime.now().add(const Duration(days: 3));
    beacons = FakeBeaconsServer()
      ..mine.add(beaconView(startAt: start, title: 'Doubles, all levels'));
  });

  Future<ContextPaneRig> pump(
    WidgetTester tester, {
    double width = 1024,
    String location = '/home',
    double textScale = 1,
    EdgeInsets padding = EdgeInsets.zero,
    TextDirection direction = TextDirection.ltr,
  }) async {
    final rig = ContextPaneRig();
    final session = PlansSession(repository: beacons);
    addTearDown(session.dispose);
    await rig.pump(
      tester,
      location: location,
      width: width,
      height: 834,
      textScale: textScale,
      padding: padding,
      textDirection: direction,
      flags: {...kContextPaneFlags, 'beacons'},
      wrap: (app) =>
          RepositoryProvider<PlansSession>.value(value: session, child: app),
    );
    return rig;
  }

  final column = find.byType(AppSideColumn);
  /// The page with the line between it and the column.
  Rect page(WidgetTester tester) {
    final rect = tester.getRect(find.byType(AppPageBar));
    if (column.evaluate().isEmpty) return rect;
    return Directionality.of(tester.element(column)) == TextDirection.ltr
        ? Rect.fromLTRB(rect.left, rect.top, rect.right + 1, rect.bottom)
        : Rect.fromLTRB(rect.left - 1, rect.top, rect.right, rect.bottom);
  }
  Finder inColumn(Finder of) => find.descendant(of: column, matching: of);

  for (final (width, feed) in const [
    (1024.0, 600.0),
    (1080.0, 656.0),
    (1180.0, 680.0),
    (1199.0, 680.0),
  ]) {
    testWidgets('${width.toInt()} dp: a $feed dp feed and the column', (
      tester,
    ) async {
      final rig = await pump(tester, width: width);

      expect(tester.getRect(find.byType(AppNavRail)).width, 80);
      expect(page(tester).left, 80);
      expect(page(tester).width, feed);
      expect(tester.getRect(column).left, greaterThan(80 + feed));
      expect(tester.getRect(column).right, lessThan(width));
      expect(tester.getSize(column).width, lessThanOrEqualTo(350));
      expect(inColumn(find.text('Your next plans')), findsOneWidget);
      expect(inColumn(find.text('Doubles, all levels')), findsOneWidget);
      expect(inColumn(find.text('Talked about today')), findsOneWidget);
      // Room for three; people to follow stay a desktop box.
      expect(inColumn(find.text('#tag3')), findsOneWidget);
      expect(inColumn(find.text('#tag4')), findsNothing);
      expect(rig.suggestionCalls, 0);
      expect(rig.trendCalls, 1);
      expectNoOverflow(tester);
    });
  }

  testWidgets('beside Search: no trends, the page lends its filters', (
    tester,
  ) async {
    final rig = await pump(tester, location: '/search');
    expect(page(tester).width, 600);
    expect(column, findsOneWidget);
    expect(rig.trendCalls, 0);
    expect(rig.suggestionCalls, 0);
    expectNoOverflow(tester);
  });

  testWidgets('beside Explore: five trends, no plans of your own', (
    tester,
  ) async {
    final rig = await pump(tester, location: '/explore');
    expect(page(tester).width, 600);
    expect(inColumn(find.text('#tag5')), findsOneWidget);
    expect(inColumn(find.text('Your next plans')), findsNothing);
    expect(rig.trendCalls, 1);
    expectNoOverflow(tester);
  });

  for (final width in const [744.0, 840.0, 1023.0]) {
    testWidgets('${width.toInt()} dp: one column, nothing asked', (
      tester,
    ) async {
      final rig = await pump(tester, width: width);

      expect(column, findsNothing);
      expect(page(tester).width, width - 80);
      expect(rig.trendCalls, 0);
      expect(beacons.calls, isEmpty);
    });
  }

  testWidgets('a notch beside the page leaves too little room at 1024', (
    tester,
  ) async {
    await pump(tester, padding: const EdgeInsets.only(right: 44));
    expect(column, findsNothing);
    expect(page(tester).width, 1024 - 80 - 44);
  });

  testWidgets('right to left: the column is on the left', (tester) async {
    await pump(tester, direction: TextDirection.rtl);
    expect(page(tester).right, 1024 - 80);
    expect(tester.getRect(column).right, lessThan(page(tester).left));
    expectNoOverflow(tester);
  });

  testWidgets('double text fits', (tester) async {
    await pump(tester, textScale: 2);
    expect(column, findsOneWidget);
    expectNoOverflow(tester);
  });

  testWidgets('beside a post: plans to join, no trends', (tester) async {
    beacons.public.add(
      beaconView(
        startAt: DateTime.now().add(const Duration(days: 2)),
        title: 'Dosa trail',
      ),
    );
    final rig = await pump(tester, location: '/post/p1');
    expect(inColumn(find.text('Upcoming plans')), findsOneWidget);
    expect(inColumn(find.text('Dosa trail')), findsOneWidget);
    expect(inColumn(find.text('Your next plans')), findsNothing);
    expect(rig.trendCalls, 0);
    expect(rig.suggestionCalls, 0);
    expect(page(tester).width, AppSize.contentMax);
    expectNoOverflow(tester);
  });

  testWidgets('beside any other page: trends and the links', (tester) async {
    final rig = await pump(tester, location: '/bookmarks');
    expect(page(tester).width, AppSize.contentMax);
    expect(inColumn(find.text('#tag4')), findsOneWidget);
    expect(inColumn(find.text('Your next plans')), findsNothing);
    expect(inColumn(find.text('Help')), findsOneWidget);
    expect(rig.suggestionCalls, 0);
    expectNoOverflow(tester);
  });

  testWidgets('Plans keeps the whole width, Home has the column back', (
    tester,
  ) async {
    final rig = await pump(tester);
    rig.router.go('/plans');
    await tester.pumpAndSettle();
    expect(column, findsNothing);
    expect(page(tester).width, 1024 - 80);

    rig.router.go('/home');
    await tester.pumpAndSettle();
    expect(column, findsOneWidget);
    expect(page(tester).width, AppSize.contentMax);
  });

  testWidgets('turning the tablet keeps the page', (tester) async {
    await pump(tester);
    final list = find.descendant(
      of: find.byKey(const Key('primary-list')),
      matching: find.byType(Scrollable),
    );
    final before = tester.state(list);
    tester.view.physicalSize = const Size(834, 1024);
    await tester.pumpAndSettle();
    expect(column, findsNothing);
    tester.view.physicalSize = const Size(1024, 834);
    await tester.pumpAndSettle();
    expect(column, findsOneWidget);
    expect(tester.state(list), same(before));
  });
}
