import 'package:dzeroth/features/beacons/domain/plan_day.dart';
import 'package:dzeroth/features/beacons/presentation/beacons_screen.dart';
import 'package:dzeroth/features/beacons/presentation/widgets/cards/beacon_row.dart';
import 'package:dzeroth/features/location/domain/location_models.dart';
import 'package:dzeroth/features/location/presentation/widgets/area_map.dart';
import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import 'package:dzeroth/shared/format/calendar_day.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_chip.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/fakes/fake_location_repository.dart';
import '../../../../support/fixtures/beacons_fixtures.dart';
import '../../../../support/helpers/geometry.dart';
import '../../../../support/helpers/ui_tooltip_finder.dart';
import '../../../../support/rigs/plans_tablet_rig.dart';

Finder _pill(String label) => find.widgetWithText(AppFilterPill, label);

bool _on(WidgetTester tester, String label) =>
    tester.widget<AppFilterPill>(_pill(label)).selected;

/// A rig with a saved area and [near] plans in it.
PlansTabletRig _near(List<pb.BeaconView> near, {pb.NearbyCount? count}) {
  final rig = PlansTabletRig()
    ..location = FakeLocationRepository(
      settings: const LocationSettingsData(
        area: fakeAreaOne,
        consent: ConsentInfo(granted: true, copyVersion: 2),
      ),
    );
  rig.server
    ..nearbyArea = fakeAreaOne
    ..nearbyCount = count
    ..nearby.addAll([
      for (final view in near)
        pb.NearbyBeacon(
          view: view,
          proximity: pb.AreaProximity.AREA_PROXIMITY_SAME_AREA,
        ),
    ]);
  return rig;
}

void main() {
  final soon = DateTime.now().add(const Duration(minutes: 5));
  final far = DateTime.now().add(const Duration(days: 40));

  group('the day', () {
    testWidgets('one tap narrows the list on the server, the same tap again '
        'brings every day back', (tester) async {
      final rig = PlansTabletRig();
      await rig.pump(tester, width: 390);
      await tester.ensureVisible(_pill('Today'));
      await tester.pumpAndSettle();
      expect(rig.server.windows.last, (from: null, before: null));

      await tester.tap(_pill('Today'));
      await tester.pumpAndSettle();
      expect(_on(tester, 'Today'), isTrue);
      expect(rig.server.windows.last, isNot((from: null, before: null)));

      await tester.tap(_pill('Today'));
      await tester.pumpAndSettle();
      expect(_on(tester, 'Today'), isFalse);
      expect(rig.server.windows.last, (from: null, before: null));
    });

    testWidgets('nothing on that day: it says which, and See all plans takes '
        'the day and the activity away', (tester) async {
      final rig = PlansTabletRig();
      rig.server.public
        ..clear()
        ..add(beaconView(startAt: far, id: kBeaconIdA, title: 'Far away'));
      await rig.pump(tester, width: 390);

      await tester.tap(_pill('Today'));
      await tester.pumpAndSettle();
      expect(find.text('No plans today'), findsOneWidget);
      await tester.tap(_pill('Meal'));
      await tester.pumpAndSettle();
      expect(find.text('No meal plans today'), findsOneWidget);

      await tester.tap(find.text('See all plans'));
      await tester.pumpAndSettle();
      expect(find.text('Far away'), findsOneWidget);
      expect(_on(tester, 'Today'), isFalse);
      expect(_on(tester, 'All'), isTrue);
    });

    test('the empty words', () {
      const activity = pb.BeaconActivity.BEACON_ACTIVITY_COFFEE;
      expect(plansFilteredEmptyTitle(activity), 'No coffee plans yet');
      expect(
        plansFilteredEmptyTitle(activity, PlanDay.weekend),
        'No coffee plans this weekend',
      );
      expect(
        plansFilteredEmptyTitle(
          pb.BeaconActivity.BEACON_ACTIVITY_OTHER,
          PlanDay.nextWeek,
        ),
        'No plans in Others next week',
      );
    });
  });

  group('the place', () {
    testWidgets('public alone and location off: the pill says so, with '
        'nothing to choose', (tester) async {
      final rig = PlansTabletRig();
      await rig.pump(tester, width: 360);
      final pill = tester.widget<AppFilterPill>(_pill('All public plans'));
      expect(pill.opens, isFalse);
      await tester.tap(_pill('All public plans'));
      await tester.pumpAndSettle();
      expect(find.text('Whose plans'), findsNothing);
    });

    for (final width in const <double>[360, 1024]) {
      testWidgets('at ${width.toInt()}: the pill names the area; its list '
          'goes to the public plans', (tester) async {
        final rig = _near([beaconView(startAt: soon, title: 'Near tea')]);
        await rig.pump(tester, width: width);
        expect(find.text('Near tea'), findsOneWidget);

        await tester.tap(_pill('Alpha Nagar'));
        await tester.pumpAndSettle();
        expect(find.text('Change your area'), findsOneWidget);
        await tester.tap(find.text('All public plans'));
        await tester.pumpAndSettle();

        expect(_pill('All public plans'), findsOneWidget);
        expect(find.text('Near tea'), findsNothing);
        expect(find.text(kRigPlans[0].$2), findsOneWidget);
      });
    }

    testWidgets('the day stays when the place changes', (tester) async {
      final rig = _near([beaconView(startAt: soon, title: 'Near tea')]);
      await rig.pump(tester);
      await tester.tap(_pill('Next week'));
      await tester.pumpAndSettle();
      await tester.tap(_pill('Alpha Nagar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('All public plans'));
      await tester.pumpAndSettle();
      expect(_on(tester, 'Next week'), isTrue);
      expect(rig.server.windows.last, isNot((from: null, before: null)));
    });
  });

  group('beside the cards', () {
    testWidgets('the area and how many plans it has', (tester) async {
      final rig = _near([
        beaconView(startAt: soon),
      ], count: pb.NearbyCount(plans: 12));
      await rig.pump(tester);
      expect(find.byType(AreaMap), findsOneWidget);
      expect(find.text('12 plans in and around Alpha Nagar'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Drawing of a map around Alpha Nagar'),
        findsOneWidget,
      );
    });

    testWidgets('no number under five, and nothing at all with none', (
      tester,
    ) async {
      final rig = _near([
        beaconView(startAt: soon),
      ], count: pb.NearbyCount(few: true));
      await rig.pump(tester);
      expect(
        find.text('A few plans in and around Alpha Nagar'),
        findsOneWidget,
      );

      rig.server.nearbyCount = pb.NearbyCount();
      await rig.session!.list.load();
      await tester.pumpAndSettle();
      expect(find.textContaining('in and around'), findsNothing);
    });

    testWidgets('no drawing for the public plans, and none on a phone', (
      tester,
    ) async {
      final public = PlansTabletRig();
      await public.pump(tester);
      expect(find.byType(AreaMap), findsNothing);
      await public.resize(tester, 360);
      expect(find.byType(AreaMap), findsNothing);
    });
  });

  testWidgets('one column: each day once, as a heading, over its cards', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final rig = PlansTabletRig();
    final next = far.add(const Duration(days: 1));
    rig.server.public
      ..clear()
      ..addAll([
        beaconView(startAt: far, id: '1', title: 'One'),
        beaconView(startAt: far, id: '2', title: 'Two'),
        beaconView(startAt: next, id: '3', title: 'Three'),
      ]);
    await rig.pump(tester, width: 390, height: 1400);

    final now = DateTime.now();
    final first = find.text(formatDayHeading(far, now));
    final second = find.text(formatDayHeading(next, now));
    expect(first, findsOneWidget);
    expect(second, findsOneWidget);
    expect(tester.getSemantics(first), isSemantics(isHeader: true));
    double top(Finder f) => tester.getRect(f).top;
    Finder card(String title) =>
        find.ancestor(of: find.text(title), matching: find.byType(BeaconRow));
    expect(top(first), lessThan(top(card('One'))));
    expect(top(card('Two')), lessThan(top(second)));
    expect(top(second), lessThan(top(card('Three'))));
    handle.dispose();
  });

  testWidgets('large text on a phone: the title stays, New plan is a round '
      'button', (tester) async {
    final rig = PlansTabletRig();
    await rig.pump(tester, width: 360, textScale: 2);
    expectNoOverflow(tester);
    expect(tester.getSize(find.text('Plans').first).width, greaterThan(80));
    expect(find.byUiTooltip('New plan'), findsOneWidget);
  });
}
