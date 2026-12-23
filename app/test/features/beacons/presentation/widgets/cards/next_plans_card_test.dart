import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/beacons/presentation/bloc/plans_session.dart';
import 'package:dzeroth/features/beacons/presentation/widgets/cards/next_plans_card.dart';
import 'package:dzeroth/features/beacons/presentation/widgets/cards/plan_line.dart';
import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../support/fakes/fake_beacons_server.dart';
import '../../../../../support/fixtures/beacons_fixtures.dart';

void main() {
  late FakeBeaconsServer server;
  late DateTime start;

  setUp(() {
    server = FakeBeaconsServer();
    final day = DateTime.now().add(const Duration(days: 3));
    start = DateTime(day.year, day.month, day.day, 7);
  });

  pb.BeaconView mine(String title, pb.ParticipantState state) => beaconView(
    startAt: start,
    id: title,
    title: title,
    organiserName: 'Rahul Nair',
  )..viewer.participantState = state;

  Future<GoRouter> pump(WidgetTester tester) async {
    final session = PlansSession(repository: server);
    addTearDown(session.dispose);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => Scaffold(
            body: SizedBox(width: 304, child: NextPlansCard(session: session)),
          ),
        ),
        GoRoute(path: '/plans/mine', builder: (_, _) => const Text('mine')),
        GoRoute(path: '/plans/:id', builder: (_, _) => const Text('plan')),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    return router;
  }

  testWidgets('the next two, with the day, the time and your part', (
    tester,
  ) async {
    server.mine.addAll([
      mine('Doubles', pb.ParticipantState.PARTICIPANT_STATE_ACCEPTED),
      mine('Loop', pb.ParticipantState.PARTICIPANT_STATE_REQUESTED),
      mine('Third', pb.ParticipantState.PARTICIPANT_STATE_ACCEPTED),
    ]);
    await pump(tester);

    expect(find.text('Your next plans'), findsOneWidget);
    expect(find.byType(PlanLine), findsNWidgets(2));
    // "My plans" ends where the card's content does.
    expect(tester.getRect(find.text('My plans')).right, closeTo(304 - 16, 6));
    expect(find.text(DateFormat.E().format(start)), findsNWidgets(2));
    expect(find.text('${start.day}'), findsNWidgets(2));
    expect(find.textContaining("you're going"), findsOneWidget);
    expect(find.textContaining('waiting for Rahul Nair'), findsOneWidget);
    expect(server.mineLimits, [2]);
  });

  testWidgets('your own plan says you are hosting', (tester) async {
    server.mine.add(beaconView(startAt: start, title: 'Mine', canManage: true));
    await pump(tester);
    expect(find.textContaining("you're hosting"), findsOneWidget);
  });

  testWidgets('a cancelled plan says so', (tester) async {
    server.mine.add(
      mine('Off', pb.ParticipantState.PARTICIPANT_STATE_ACCEPTED)
        ..beacon.status = pb.BeaconStatus.BEACON_STATUS_CANCELLED,
    );
    await pump(tester);
    expect(find.textContaining('cancelled'), findsOneWidget);
    expect(find.textContaining("you're going"), findsNothing);
  });

  testWidgets('one label per plan, with the full date', (tester) async {
    final handle = tester.ensureSemantics();
    server.mine.add(
      mine('Doubles', pb.ParticipantState.PARTICIPANT_STATE_ACCEPTED),
    );
    await pump(tester);
    final label = tester.getSemantics(find.byType(PlanLine)).label;
    expect(label, startsWith('Doubles, '));
    expect(label, contains(DateFormat.MMMEd().format(start)));
    expect(label, endsWith("you're going"));
    handle.dispose();
  });

  testWidgets('a plan opens; My plans opens the list', (tester) async {
    server.mine.add(
      mine('Doubles', pb.ParticipantState.PARTICIPANT_STATE_ACCEPTED),
    );
    final router = await pump(tester);
    await tester.tap(find.text('Doubles'));
    await tester.pumpAndSettle();
    expect(find.text('plan'), findsOneWidget);
    router.pop();
    await tester.pumpAndSettle();
    await tester.tap(find.text('My plans'));
    await tester.pumpAndSettle();
    expect(find.text('mine'), findsOneWidget);
  });

  testWidgets('no plans, or no answer: no box', (tester) async {
    await pump(tester);
    expect(find.text('Your next plans'), findsNothing);

    server.mineRefusals.add(const NetworkException('offline'));
    await pump(tester);
    expect(find.text('Your next plans'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a plan that is over leaves the box', (tester) async {
    server.mine.add(
      beaconView(
        startAt: DateTime.now().subtract(const Duration(hours: 5)),
        title: 'Yesterday',
      ),
    );
    await pump(tester);
    expect(find.text('Yesterday'), findsNothing);
    expect(find.text('Your next plans'), findsNothing);
  });
}
