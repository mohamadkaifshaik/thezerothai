import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/features/beacons/presentation/widgets/cards/plan_card.dart';
import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/communities/v1/communities.pb.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/fakes/fake_beacons_server.dart';
import '../../../../support/fixtures/beacons_fixtures.dart';
import '../../../../support/helpers/geometry.dart';
import '../../../../support/rigs/communities_tablet_rig.dart';

/// The plans of a community on its page: a tab for its members, and the next
/// one on top of Posts.
void main() {
  late CommunitiesTabletRig rig;
  late FakeBeaconsServer plans;
  late List<pb.BeaconView> here;
  final now = DateTime.now();

  setUp(() {
    rig = CommunitiesTabletRig()..beacons = plans = FakeBeaconsServer();
    here = plans.byCommunity[kRigCommunityId] = [];
  });

  pb.BeaconView plan(int n, String title, {int days = 1}) => beaconView(
    id: '$n'.padLeft(19, '0'),
    title: title,
    communityId: kRigCommunityId,
    startAt: DateTime(now.year, now.month, now.day + days, 12),
  );

  Future<void> open(
    WidgetTester tester, {
    double width = 390,
    double textScale = 1,
    Set<String> flags = const {...kCommunitiesTabletFlags, 'beacons'},
  }) async {
    await rig.pump(
      tester,
      location: AppRouter.communityPath(kRigCommunityId),
      width: width,
      height: 1200,
      textScale: textScale,
      flags: flags,
    );
    expect(tester.takeException(), isNull);
    expectNoOverflow(tester);
  }

  for (final width in [390.0, 1024.0, 1440.0]) {
    testWidgets('${width.toInt()}: the next plan is on top of Posts, all of '
        'them under Plans by day', (tester) async {
      here.addAll([plan(1, 'Sketch meet'), plan(2, 'Zoo day', days: 3)]);
      await open(tester, width: width);
      expect(find.text('Plans, 2'), findsOneWidget);
      expect(find.byType(PlanCard), findsOneWidget);
      expect(find.text('Sketch meet'), findsOneWidget);
      expect(plans.calls, ['list:$kRigCommunityId']);

      await tester.tap(find.text('Plans, 2'));
      await tester.pumpAndSettle();
      expectNoOverflow(tester);
      expect(find.byType(PlanCard), findsNWidgets(2));
      expect(find.textContaining('Tomorrow, '), findsWidgets);
      expect(plans.calls, hasLength(1), reason: 'the tab reads nothing again');
    });
  }

  testWidgets('no plan: the tab says so and makes one here', (tester) async {
    await open(tester);
    expect(find.byType(PlanCard), findsNothing);
    await tester.tap(find.text('Plans'));
    await tester.pumpAndSettle();
    expect(find.text('No plans yet'), findsOneWidget);
    await tester.tap(find.widgetWithText(AppPillButton, 'New plan'));
    await tester.pumpAndSettle();
    expect(rig.uri.toString(), '/plans/new?community=$kRigCommunityId');
  });

  testWidgets('on Plans the floating button makes a plan, elsewhere it posts', (
    tester,
  ) async {
    here.add(plan(1, 'Sketch meet'));
    await open(tester);
    expect(find.byTooltip('Post in Chess club'), findsOneWidget);
    await tester.tap(find.text('Plans, 1'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Post in Chess club'), findsNothing);
    await tester.tap(find.byTooltip('New plan'));
    await tester.pumpAndSettle();
    expect(rig.uri.toString(), '/plans/new?community=$kRigCommunityId');
  });

  testWidgets('not a member, or plans off: no tab and no request', (
    tester,
  ) async {
    here.add(plan(1, 'Sketch meet'));
    await open(tester, flags: kCommunitiesTabletFlags);
    expect(inCommunitiesPage(find.textContaining('Plans')), findsNothing);
    rig.server.viewerRole = CommunityRole.COMMUNITY_ROLE_NONE;
    await open(tester);
    expect(inCommunitiesPage(find.textContaining('Plans')), findsNothing);
    expect(plans.calls, isEmpty);
  });

  testWidgets('a failed read leaves Posts alone; the tab has Retry', (
    tester,
  ) async {
    here.add(plan(1, 'Sketch meet'));
    plans.refusals.add(const NetworkException('offline'));
    await open(tester);
    expect(find.byType(PlanCard), findsNothing);
    await tester.tap(find.text('Plans'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(AppPillButton, 'Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Sketch meet'), findsOneWidget);
    expect(find.text('Plans, 1'), findsOneWidget);
  });

  testWidgets('more than a page: "20+", and the rest as it scrolls', (
    tester,
  ) async {
    here.addAll([for (var i = 1; i <= 25; i++) plan(i, 'Plan no $i')]);
    await open(tester);
    await tester.tap(find.text('Plans, 20+'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Plan no 25'),
      500,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 80,
    );
    expect(plans.calls, hasLength(2));
  });

  testWidgets('leaving takes the tab away', (tester) async {
    here.add(plan(1, 'Sketch meet'));
    await open(tester, width: 1024);
    await tester.tap(find.text('Plans, 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Joined'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(AppPillButton, 'Leave'));
    await tester.pumpAndSettle();
    expect(inCommunitiesPage(find.textContaining('Plans')), findsNothing);
    expect(find.byType(PlanCard), findsNothing);
  });

  testWidgets('320 at text 2: whole', (tester) async {
    here.add(plan(1, 'Sketch meet'));
    await open(tester, width: 320, textScale: 2);
    await tester.ensureVisible(find.text('Plans, 1'));
    await tester.tap(find.text('Plans, 1'));
    await tester.pumpAndSettle();
    expectNoOverflow(tester);
  });
}
