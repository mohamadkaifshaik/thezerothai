import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/beacons/presentation/beacons_error_messages.dart';
import 'package:dzeroth/features/beacons/presentation/bloc/edit_beacon_cubit.dart';
import 'package:dzeroth/features/beacons/presentation/edit_beacon_screen.dart';
import 'package:dzeroth/features/communities/data/communities_repository.dart';
import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/communities/v1/communities.pb.dart' as cpb;
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

import 'package:dzeroth/shared/widgets/primitives/overlays/sheet_option_row.dart';

import '../../../../support/helpers/plan_form.dart';
import '../../../../support/fixtures/beacons_fixtures.dart';
import '../../../../support/rigs/beacons_rig.dart';
import '../../../../support/fakes/fake_beacons_server.dart';
import '../../../../support/helpers/geometry.dart';

class _MockCommunities extends Mock implements CommunitiesRepository {}

/// F28b: the edit form's "Who can see it" offers only the plan's audience
/// and wider ones (community < public), says why, and sends `public`.
void main() {
  const community = '1234567890123456789';
  late FakeBeaconsServer server;
  final start = DateTime.now().add(const Duration(hours: 2));

  void seed({
    String communityId = '',
    pb.BeaconStatus status = pb.BeaconStatus.BEACON_STATUS_OPEN,
  }) => server.public.add(
    beaconView(
      startAt: start,
      communityId: communityId,
      status: status,
      canManage: true,
    ),
  );

  setUp(() => server = FakeBeaconsServer());

  Future<GoRouter> open(WidgetTester tester) => pumpPlansRouter(
    tester,
    beacons: server,
    initialLocation: '/plans/$kBeaconIdA/edit',
    routes: [
      GoRoute(
        path: '/plans/:id',
        builder: (_, state) => stubPage('plan ${state.pathParameters['id']}'),
      ),
      GoRoute(
        path: '/plans/:id/edit',
        builder: (_, state) =>
            EditBeaconScreen(beaconId: state.pathParameters['id']!),
      ),
    ],
  );

  const who = 'Who can see it';

  AppPillButton save(WidgetTester tester) => tester.widget<AppPillButton>(
    find.widgetWithText(AppPillButton, 'Save changes'),
  );

  testWidgets('a public plan offers Public alone, with the note', (
    tester,
  ) async {
    seed();
    await open(tester);
    expectNoOverflow(tester);
    expect(planAnswer(who, 'Everyone'), findsOneWidget);
    // One answer: nothing opens, and no rule is told.
    await tester.ensureVisible(planChoice(who));
    await tester.pumpAndSettle();
    await tester.tap(planChoice(who));
    await tester.pumpAndSettle();
    expect(find.byType(SheetOptionRow), findsNothing);
    expect(find.text(kPlanAudienceWidenNote), findsNothing);
    expect(save(tester).onPressed, isNull);
  });

  testWidgets('a community plan offers community and the wider Public', (
    tester,
  ) async {
    seed(communityId: community);
    await open(tester);
    expectNoOverflow(tester);
    expect(planAnswer(who, 'Community'), findsOneWidget);
    // The rule is over the answers.
    await tester.ensureVisible(planChoice(who));
    await tester.pumpAndSettle();
    await tester.tap(planChoice(who));
    await tester.pumpAndSettle();
    expect(find.text(kPlanAudienceWidenNote), findsOneWidget);
    await tester.tap(find.widgetWithText(SheetOptionRow, 'Community'));
    await tester.pumpAndSettle();
    expect(find.text('Who can see it: Community'), findsNothing);
    expect(save(tester).onPressed, isNull);

    await choosePlan(tester, who, 'Everyone');
    expect(planAnswer(who, 'Everyone'), findsOneWidget);
    expect(save(tester).onPressed, isNotNull);
    // Back to Community: nothing to save again.
    await choosePlan(tester, who, 'Community');
    expect(save(tester).onPressed, isNull);
  });

  testWidgets('making it public sends public = true and nothing else', (
    tester,
  ) async {
    seed(communityId: community);
    final router = await open(tester);
    await choosePlan(tester, who, 'Everyone');
    await tester.tap(find.widgetWithText(AppPillButton, 'Save changes'));
    await tester.pumpAndSettle();

    final sent = server.lastUpdate!;
    expect(sent.hasPublic(), isTrue);
    expect(sent.public, isTrue);
    expect(sent.hasCommunityId(), isFalse);
    expect(sent.hasTitle(), isFalse);
    expect(sent.hasStartAt(), isFalse);
    expect(server.public.single.beacon.communityId, isEmpty);
    expect(router.state.uri.path, '/plans/$kBeaconIdA');
  });

  testWidgets('a server that ignores public keeps the form with its copy', (
    tester,
  ) async {
    seed(communityId: community);
    server.ignoresAudience = true;
    await open(tester);
    await choosePlan(tester, who, 'Everyone');
    await tester.tap(find.widgetWithText(AppPillButton, 'Save changes'));
    await tester.pumpAndSettle();
    expect(find.text(kPlanAudienceNotSaved), findsOneWidget);
    expect(find.text('Edit plan'), findsOneWidget);
  });

  testWidgets('a narrowing refusal reads as the widen-only note', (
    tester,
  ) async {
    seed(communityId: community);
    await open(tester);
    // The refusal answers the Save, not the load.
    server.refusals.add(ValidationException('narrowing', field: 'audience'));
    await choosePlan(tester, who, 'Everyone');
    await tester.tap(find.widgetWithText(AppPillButton, 'Save changes'));
    await tester.pumpAndSettle();
    expect(find.text(kPlanAudienceWidenNote), findsOneWidget);
  });

  testWidgets('a cancelled plan is read-only with Back, no form', (
    tester,
  ) async {
    seed(
      communityId: community,
      status: pb.BeaconStatus.BEACON_STATUS_CANCELLED,
    );
    await open(tester);
    expect(find.text(kPlanEditCancelled), findsOneWidget);
    expect(find.widgetWithText(AppPillButton, 'Back'), findsOneWidget);
    expect(find.widgetWithText(AppPillButton, 'Save changes'), findsNothing);
    expect(planChoice(who), findsNothing);
    expect(find.byKey(const ValueKey('field-Title')), findsNothing);
  });

  testWidgets('an ended plan is read-only', (tester) async {
    seed(status: pb.BeaconStatus.BEACON_STATUS_ENDED);
    await open(tester);
    expect(find.text(kPlanEditEnded), findsOneWidget);
    expect(find.widgetWithText(AppPillButton, 'Save changes'), findsNothing);
  });

  testWidgets('someone who is not the organiser gets no form', (tester) async {
    server.public.add(beaconView(startAt: start));
    await open(tester);
    expect(find.text(kPlanEditNotOrganiser), findsOneWidget);
    expect(find.widgetWithText(AppPillButton, 'Save changes'), findsNothing);
    expect(find.byKey(const ValueKey('field-Title')), findsNothing);
    await tester.tap(find.widgetWithText(AppPillButton, 'Back'));
    await tester.pumpAndSettle();
    expect(find.text('plan $kBeaconIdA'), findsOneWidget);
  });

  testWidgets('a community plan names its community under who can see it', (
    tester,
  ) async {
    seed(communityId: community);
    final communities = _MockCommunities();
    when(() => communities.enabled).thenReturn(true);
    when(() => communities.myCommunities(refresh: any(named: 'refresh')))
        .thenAnswer(
          (_) async => MyCommunities(
            communities: [
              cpb.Community(
                communityId: community,
                name: 'Gardeners',
                viewerRole: cpb.CommunityRole.COMMUNITY_ROLE_MEMBER,
              ),
            ],
            canCreate: false,
          ),
        );
    await pumpPlansRouter(
      tester,
      beacons: server,
      communities: communities,
      initialLocation: '/plans/$kBeaconIdA/edit',
      routes: [
        GoRoute(
          path: '/plans/:id/edit',
          builder: (_, state) =>
              EditBeaconScreen(beaconId: state.pathParameters['id']!),
        ),
      ],
    );
    expect(planAnswer(who, 'Gardeners'), findsOneWidget);
  });
}
