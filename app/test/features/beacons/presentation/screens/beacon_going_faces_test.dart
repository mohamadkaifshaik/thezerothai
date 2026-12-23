import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/beacons/data/beacons_repository.dart';
import 'package:dzeroth/features/beacons/domain/beacon_labels.dart';
import 'package:dzeroth/features/beacons/presentation/bloc/beacon_detail_cubit.dart';
import 'package:dzeroth/features/beacons/presentation/bloc/beacon_detail_state.dart';
import 'package:dzeroth/features/beacons/presentation/beacon_screen.dart';
import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/primitives/display/app_avatar.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_seats.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/fixtures/beacons_fixtures.dart';
import '../../../../support/rigs/beacons_rig.dart';
import '../../../../support/fakes/fake_beacons_server.dart';
import '../../../../support/helpers/geometry.dart';
import '../../../../support/rigs/theme_harness.dart';

class _MockBeacons extends Mock implements BeaconsRepository {}

/// The plan page's "Riya and 2 others are going" with a face stack, for a
/// viewer who may list participants. Not in the design mocks.
void main() {
  late FakeBeaconsServer server;
  final start = DateTime.now().add(const Duration(hours: 2));

  setUp(() => server = FakeBeaconsServer());

  pb.BeaconView plan({required bool lister, int accepted = 4}) {
    final v = beaconView(
      startAt: start,
      canManage: lister,
      accepted: accepted,
      openSpots: 6,
    );
    v.viewer = pb.ViewerState(
      role: lister
          ? pb.ViewerRole.VIEWER_ROLE_ORGANISER
          : pb.ViewerRole.VIEWER_ROLE_NONE,
      canManage: lister,
      canRequest: !lister,
    );
    return v;
  }

  void goers() {
    server.going[kBeaconIdA] = [
      for (final n in ['Riya', 'Sam', 'Lee', 'Max'])
        participant(userId: n, name: n),
    ];
  }

  Future<void> open(WidgetTester tester, MatrixEnv env) => pumpPlansRouter(
    tester,
    beacons: server,
    env: env,
    initialLocation: '/plans/$kBeaconIdA',
    routes: [
      GoRoute(
        path: '/plans/:id',
        builder: (_, s) => BeaconScreen(beaconId: s.pathParameters['id']!),
      ),
    ],
  );

  forEachThemeAndWidth(
    'a lister sees the faces on the seats and the going line',
    (tester, env) async {
      server.public.add(plan(lister: true));
      goers();
      await open(tester, env);
      await tester.pumpAndSettle();
      expectNoOverflow(tester);
      expect(find.text('Riya and 3 others are going'), findsOneWidget);
      expect(find.text('2 spots left of 7'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AppSeats),
          matching: find.byType(AppAvatar),
        ),
        findsNWidgets(5), // the organiser and the four going
      );
    },
    heights: kRedesignHeights,
    widths: const [360, 834, 1440],
  );

  testWidgets('a visitor makes no ListParticipants call and sees the count', (
    tester,
  ) async {
    server.public.add(plan(lister: false));
    goers();
    await open(
      tester,
      MatrixEnv(
        brightness: Brightness.light,
        size: const Size(360, 800),
        textScale: 1,
      ),
    );
    await tester.pumpAndSettle();
    expect(server.calls, isNot(contains('people:accepted')));
    // The organiser alone has a face; the others are filled seats.
    final seats = find.byType(AppSeats);
    expect(
      find.descendant(of: seats, matching: find.byType(AppAvatar)),
      findsOneWidget,
    );
    expect(find.textContaining('others are going'), findsNothing);
    expect(find.text('2 spots left of 7'), findsOneWidget);
  });

  group('cubit', () {
    late _MockBeacons repo;
    setUp(() => repo = _MockBeacons());

    Future<void> stubFaces(Object? answer) async {
      when(
        () => repo.listParticipants(
          beaconId: kBeaconIdA,
          filter: pb.ParticipantFilter.PARTICIPANT_FILTER_ACCEPTED,
          limit: 7,
        ),
      ).thenAnswer((_) async {
        if (answer is Exception) throw answer;
        return answer! as ParticipantsPage;
      });
    }

    test('a lister loads the first people going', () async {
      when(() => repo.getBeacon(kBeaconIdA))
          .thenAnswer((_) async => plan(lister: true));
      await stubFaces(
        ParticipantsPage(
          participants: [
            for (final n in ['a', 'b', 'c']) participant(userId: n),
          ],
          nextPageToken: '',
        ),
      );
      final cubit = BeaconDetailCubit(repository: repo, beaconId: kBeaconIdA);
      await cubit.load();
      expect(cubit.state.faces.map((p) => p.user.userId), ['a', 'b', 'c']);
      await cubit.close();
    });

    for (final refusal in [const NotFoundException('x')]) {
      test(
        '${refusal.runtimeType} on the faces read leaves the count',
        () async {
          when(() => repo.getBeacon(kBeaconIdA))
              .thenAnswer((_) async => plan(lister: true));
          await stubFaces(refusal);
          final cubit = BeaconDetailCubit(
            repository: repo,
            beaconId: kBeaconIdA,
          );
          await cubit.load();
          expect(cubit.state.status, BeaconDetailStatus.ready);
          expect(cubit.state.faces, isEmpty);
          await cubit.close();
        },
      );
    }

    test('a visitor never reads the people', () async {
      when(() => repo.getBeacon(kBeaconIdA))
          .thenAnswer((_) async => plan(lister: false));
      final cubit = BeaconDetailCubit(repository: repo, beaconId: kBeaconIdA);
      await cubit.load();
      verifyNever(
        () => repo.listParticipants(
          beaconId: kBeaconIdA,
          filter: pb.ParticipantFilter.PARTICIPANT_FILTER_ACCEPTED,
          limit: 7,
        ),
      );
      expect(cubit.state.faces, isEmpty);
      await cubit.close();
    });
  });

  group('goingSentence', () {
    test('forms', () {
      expect(
        goingSentence(['Riya', 'Sam', 'Lee'], 3),
        'Riya and 2 others are going',
      );
      expect(goingSentence(['Riya', 'Sam'], 2), 'Riya and 1 other are going');
      expect(goingSentence(['Riya'], 1), 'Riya is going');
      expect(goingSentence([], 5), '5 are going');
      expect(goingSentence([], 1), '1 is going');
    });
  });
}
