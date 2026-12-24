import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/features/beacons/domain/beacon_labels.dart';
import 'package:dzeroth/features/beacons/presentation/widgets/cards/upcoming_plans_card.dart';
import 'package:dzeroth/features/beacons/presentation/widgets/detail/plan_overview.dart';
import 'package:dzeroth/features/messages/domain/messaging_feature_flag.dart';
import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/fixtures/beacons_fixtures.dart';
import '../../../../support/helpers/geometry.dart';
import '../../../../support/rigs/plans_tablet_rig.dart';

/// My plans on the design: Upcoming, Organising and Past at every size, the
/// next plan large, the rest under their days, and the requests that wait
/// for an answer on their plan and, where there is room, beside the list.
void main() {
  late PlansTabletRig rig;
  final today = DateTime.now();
  DateTime day(int n) => DateTime(today.year, today.month, today.day + n, 12);

  pb.BeaconView plan(
    String id,
    String title,
    int days, {
    bool host = false,
    pb.ParticipantState? state,
    pb.BeaconStatus status = pb.BeaconStatus.BEACON_STATUS_OPEN,
  }) {
    final v = beaconView(
      startAt: day(days),
      id: id,
      title: title,
      canManage: host,
      status: status,
    );
    if (state != null) {
      v.viewer = pb.ViewerState(
        role: pb.ViewerRole.VIEWER_ROLE_PARTICIPANT,
        participantState: state,
        canLeave: state == pb.ParticipantState.PARTICIPANT_STATE_ACCEPTED,
      );
    }
    return v;
  }

  setUp(() {
    rig = PlansTabletRig();
    rig.server.mine
      ..clear()
      ..addAll([
        plan(
          '1',
          'Doubles',
          3,
          state: pb.ParticipantState.PARTICIPANT_STATE_ACCEPTED,
        ),
        plan(
          '2',
          'Weekend loop',
          4,
          state: pb.ParticipantState.PARTICIPANT_STATE_REQUESTED,
        ),
        plan('3', 'Quiet study hour', 5, host: true),
      ]);
    rig.server.requests['3'] = [
      for (final name in ['Arjun', 'Sana'])
        participant(
          userId: name,
          name: name,
          state: pb.ParticipantState.PARTICIPANT_STATE_REQUESTED,
        ),
    ];
  });

  Future<void> open(
    WidgetTester tester,
    double width, {
    double textScale = 1,
    Set<String> more = const {},
    TextDirection textDirection = TextDirection.ltr,
  }) async {
    await rig.pump(
      tester,
      location: AppRouter.plansMinePath,
      width: width,
      height: 1200,
      textScale: textScale,
      flags: {...kPlansTabletFlags, ...more},
      textDirection: textDirection,
    );
    expect(tester.takeException(), isNull);
    expectNoOverflow(tester);
  }

  for (final width in [390.0, 834.0, 1024.0, 1440.0]) {
    testWidgets('${width.toInt()}: the next plan is large, the others stand '
        'under their days', (tester) async {
      await open(tester, width);
      double top(Finder f) => tester.getTopLeft(f).dy;
      expect(find.text('Next, in 3 days'), findsOneWidget);
      expect(find.byType(PlanCover), findsOneWidget);
      expect(top(find.byType(PlanCover)), lessThan(top(find.text('Doubles'))));
      expect(
        top(find.text('Doubles')),
        lessThan(top(find.text('Weekend loop'))),
      );
      expect(find.text('Requested'), findsOneWidget);
      expect(find.text('2 requests'), findsOneWidget);
      // One read of the plans, one of the requests of the one plan hosted.
      expect(rig.count('mine'), 1);
      expect(rig.count('people:requested'), 1);
    });
  }

  testWidgets('going: Open chat on the next plan, with messaging', (
    tester,
  ) async {
    await open(tester, 390);
    expect(find.text("You're going"), findsOneWidget);
    await open(tester, 390, more: {kFeatureMessaging});
    expect(find.widgetWithText(AppPillButton, 'Open chat'), findsOneWidget);
  });

  testWidgets('a cancelled plan is never the next one', (tester) async {
    rig.server.mine.insert(
      0,
      plan(
        '0',
        'Called off',
        1,
        state: pb.ParticipantState.PARTICIPANT_STATE_ACCEPTED,
        status: pb.BeaconStatus.BEACON_STATUS_CANCELLED,
      ),
    );
    await open(tester, 390);
    expect(find.text('Next, in 3 days'), findsOneWidget);
    expect(find.text('Cancelled'), findsOneWidget);
  });

  testWidgets('the three tabs ask for their plans', (tester) async {
    await open(tester, 390);
    await tester.tap(find.text('Organising'));
    await tester.pumpAndSettle();
    expect(rig.server.lastMine, (
      pb.MyBeaconsRole.MY_BEACONS_ROLE_ORGANISER,
      pb.MyBeaconsWindow.MY_BEACONS_WINDOW_UPCOMING,
    ));
    expect(find.byType(PlanCover), findsNothing);
    await tester.tap(find.text('Past'));
    await tester.pumpAndSettle();
    expect(rig.server.lastMine, (
      pb.MyBeaconsRole.MY_BEACONS_ROLE_ALL,
      pb.MyBeaconsWindow.MY_BEACONS_WINDOW_PAST,
    ));
    expect(find.textContaining('Next, '), findsNothing);
    expect(find.text('2 requests'), findsNothing);
  });

  testWidgets('the requests on the card open the people, and are read again '
      'on the way back', (tester) async {
    await open(tester, 390);
    await tester.tap(find.text('2 requests'));
    await tester.pumpAndSettle();
    expect(rig.uri.path, AppRouter.planPeoplePath('3'));
    rig.server.requests['3']!.removeLast();
    rig.router.pop();
    await tester.pumpAndSettle();
    expect(find.text('1 request'), findsOneWidget);
  });

  testWidgets('beside: who waits for an answer, with Review', (tester) async {
    await open(tester, 1440);
    expect(find.text('Waiting for your answer'), findsOneWidget);
    expect(find.text(kUpcomingPlansTitle), findsOneWidget);
    expect(find.text('Arjun'), findsOneWidget);
    expect(find.text('Sana'), findsOneWidget);
    await tester.tap(find.widgetWithText(AppPillButton, 'Review').first);
    await tester.pumpAndSettle();
    expect(rig.uri.path, AppRouter.planPeoplePath('3'));
  });

  testWidgets('beside: no box while nobody waits', (tester) async {
    rig.server.requests.clear();
    await open(tester, 1440);
    expect(find.text('Waiting for your answer'), findsNothing);
    expect(find.text('Organising'), findsNWidgets(2));
  });

  testWidgets('nothing planned: the ways to a plan', (tester) async {
    rig.server.mine.clear();
    await open(tester, 390);
    expect(find.text('Nothing planned yet'), findsOneWidget);
    await tester.tap(find.widgetWithText(AppPillButton, 'Find a plan'));
    await tester.pumpAndSettle();
    expect(rig.uri.path, AppRouter.plansPath);
  });

  test('how far away the next plan is', () {
    final now = DateTime(2099, 6, 5, 15);
    expect(nextPlanHeading(DateTime(2099, 6, 5, 14), now), 'Now');
    expect(nextPlanHeading(DateTime(2099, 6, 5, 23), now), 'Next, today');
    expect(nextPlanHeading(DateTime(2099, 6, 6, 1), now), 'Next, tomorrow');
    expect(nextPlanHeading(DateTime(2099, 6, 8), now), 'Next, in 3 days');
  });

  for (final (width, scale, rtl) in [
    (320.0, 2.0, false),
    (390.0, 1.3, true),
    (834.0, 2.0, false),
    (1024.0, 2.0, true),
    (1440.0, 2.0, false),
  ]) {
    testWidgets('${width.toInt()} at text $scale${rtl ? ' RTL' : ''}: whole', (
      tester,
    ) async {
      await open(
        tester,
        width,
        textScale: scale,
        more: {kFeatureMessaging},
        textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
      );
      expect(find.text('Doubles'), findsOneWidget);
    });
  }
}
