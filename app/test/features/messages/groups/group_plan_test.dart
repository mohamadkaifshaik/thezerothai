import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/features/beacons/data/beacons_repository.dart';
import 'package:dzeroth/features/messages/groups/domain/group_chats.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_copy.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_cubits.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_info_screen.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_thread_screen.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pb.dart' as beacons;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/primitives/display/app_seats.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/fakes/fake_beacons_server.dart';
import '../../../support/fakes/scheduled_flags.dart';
import '../../../support/fixtures/beacons_fixtures.dart';
import 'fake_group_chats.dart';

/// The plan a group is about: under its name in the chat, and in its info.
void main() {
  late FakeGroupChats chats;
  late FakeBeaconsServer server;
  final soon = DateTime.now().add(const Duration(days: 2));

  setUp(() {
    chats = FakeGroupChats();
    server = FakeBeaconsServer()
      ..public.addAll([
        beaconView(
          title: 'Doubles, all levels',
          venue: 'Koramangala Indoor Courts',
          startAt: soon,
          accepted: 2,
        ),
        beaconView(id: kBeaconIdB, title: 'Sunrise walk', startAt: soon),
      ]);
  });

  Future<void> pump(
    WidgetTester tester,
    pb.Group group,
    Widget page, {
    Set<String> flags = const {'beacons'},
  }) async {
    tester.view.physicalSize = const Size(600, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    chats.thread = GroupThread(group: group, items: const []);
    final cubit = GroupThreadCubit(chats, kGroupId);
    addTearDown(cubit.close);
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => page),
        GoRoute(
          path: '/plans/:id',
          builder: (_, state) =>
              Scaffold(body: Text('plan ${state.pathParameters['id']}')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          BlocProvider<OnboardingBloc>.value(value: onboardingWithFlags(flags)),
          RepositoryProvider<BeaconsRepository>.value(value: server),
          BlocProvider<GroupThreadCubit>.value(value: cubit..load()),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }

  Widget thread() =>
      GroupThreadScreen(ownUserId: kOwnId, onOpenInfo: () {}, onBack: () {});
  Widget info({beacons.BeaconView? picks, bool canPick = true}) =>
      GroupInfoScreen(
        ownUserId: kOwnId,
        onBack: () {},
        onLeft: () {},
        pickPeople: (_, {exclude = const {}, max = 31}) async => null,
        pickPlan: canPick ? (_) async => picks : null,
      );
  pb.Group about(String id, {bool admin = true}) =>
      aGroup(admin: admin)..beaconId = id;

  testWidgets('the chat: when, where and the seats; a tap opens the plan', (
    tester,
  ) async {
    await pump(tester, about(kBeaconIdA), thread());
    expect(find.text('Doubles, all levels'), findsOneWidget);
    expect(find.textContaining('Koramangala Indoor Courts'), findsOneWidget);
    expect(find.byType(AppSeats), findsOneWidget);
    expect(server.calls.where((c) => c == 'get'), hasLength(1));
    await tester.tap(find.text('Doubles, all levels'));
    await tester.pumpAndSettle();
    expect(find.text('plan $kBeaconIdA'), findsOneWidget);
    expect(AppRouter.planPath(kBeaconIdA), '/plans/$kBeaconIdA');
  });

  testWidgets('no strip: no plan, plans off, one this member may not see, and '
      'one that is over', (tester) async {
    await pump(tester, aGroup(), thread());
    expect(server.calls, isEmpty);
    await pump(tester, about(kBeaconIdA), thread(), flags: const {});
    expect(server.calls, isEmpty);
    await pump(tester, about('999'), thread());
    expect(find.byType(AppSeats), findsNothing);
    expect(tester.takeException(), isNull);
    server.public.first.beacon.status =
        beacons.BeaconStatus.BEACON_STATUS_ENDED;
    await pump(tester, about(kBeaconIdA), thread());
    expect(find.text('Doubles, all levels'), findsNothing);
  });

  testWidgets('a cancelled plan says so', (tester) async {
    server.public.first.beacon.status =
        beacons.BeaconStatus.BEACON_STATUS_CANCELLED;
    await pump(tester, about(kBeaconIdA), thread());
    expect(find.textContaining('cancelled'), findsOneWidget);
    expect(find.byType(AppSeats), findsNothing);
  });

  testWidgets('info: a plan is added, changed and taken off', (tester) async {
    await pump(tester, aGroup(), info(picks: server.public.first));
    await tester.tap(find.byKey(GroupInfoScreen.menuKey));
    await tester.pumpAndSettle();
    await tester.tap(find.text(kGroupChoosePlan));
    await tester.pumpAndSettle();
    expect(chats.calls, contains('settings plan=$kBeaconIdA'));
    expect(find.text('Doubles, all levels'), findsOneWidget);

    // The same one again changes nothing.
    final before = chats.calls.length;
    await tester.tap(find.byKey(GroupInfoScreen.menuKey));
    await tester.pumpAndSettle();
    await tester.tap(find.text(kGroupChangePlan));
    await tester.pumpAndSettle();
    expect(chats.calls, hasLength(before));

    await tester.tap(find.byKey(GroupInfoScreen.menuKey));
    await tester.pumpAndSettle();
    await tester.tap(find.text(kGroupPlanOff));
    await tester.pumpAndSettle();
    expect(chats.calls, contains('settings plan='));
    expect(find.text('Doubles, all levels'), findsNothing);
  });

  testWidgets('info: who may not edit the group sees the plan, no menu', (
    tester,
  ) async {
    await pump(
      tester,
      about(kBeaconIdA, admin: false)..infoAdminsOnly = true,
      info(),
    );
    expect(find.text('Doubles, all levels'), findsOneWidget);
    expect(find.byKey(GroupInfoScreen.menuKey), findsNothing);
    await pump(tester, aGroup(admin: false)..infoAdminsOnly = true, info());
    expect(find.text(kGroupChoosePlan), findsNothing);
  });

  testWidgets('info: a plan that cannot be seen can still be changed', (
    tester,
  ) async {
    await pump(tester, about('999'), info());
    expect(find.text(kGroupPlanUnseen), findsOneWidget);
    expect(find.byKey(GroupInfoScreen.menuKey), findsOneWidget);
    await pump(
      tester,
      about('999', admin: false)..infoAdminsOnly = true,
      info(),
    );
    expect(find.text(kGroupPlanUnseen), findsNothing);
  });

  testWidgets('info: Leave stands last, after the people and the settings', (
    tester,
  ) async {
    await pump(tester, about(kBeaconIdA), info());
    double top(Finder f) => tester.getTopLeft(f).dy;
    final order = [
      top(find.text('Doubles, all levels')),
      top(find.text('Ada')),
      top(find.byKey(GroupInfoScreen.muteKey)),
      top(find.text('Leave group')),
    ];
    expect(order, [...order]..sort());
  });
}
