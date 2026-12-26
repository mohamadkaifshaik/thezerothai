import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/beacons/presentation/my_beacons_screen.dart';
import 'package:dzeroth/shared/widgets/primitives/feedback/app_notice_banner.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../../../support/fixtures/beacons_fixtures.dart';
import '../../../../support/rigs/beacons_rig.dart';
import '../../../../support/fakes/fake_beacons_server.dart';
import '../../../../support/helpers/geometry.dart';

/// `/plans/mine` (R39): window tabs, role chips, rows with the status pill,
/// empty copy, Load more and row navigation.
void main() {
  late FakeBeaconsServer server;
  final now = DateTime.now();

  setUp(() {
    server = FakeBeaconsServer();
  });

  Future<GoRouter> open(WidgetTester tester) => pumpPlansRouter(
    tester,
    beacons: server,
    initialLocation: '/plans/mine',
    routes: [
      GoRoute(path: '/plans', builder: (_, _) => stubPage('plans')),
      GoRoute(path: '/plans/mine', builder: (_, _) => const MyBeaconsScreen()),
      GoRoute(
        path: '/plans/:id',
        builder: (_, state) => stubPage('plan ${state.pathParameters['id']}'),
      ),
      GoRoute(
        path: '/plans/:id/people',
        builder: (_, state) =>
            stubPage('requests ${state.pathParameters['id']}'),
      ),
    ],
  );

  testWidgets('a card opens its plan; more than a page of requests reads '
      '"50+"', (tester) async {
    server.mine.add(
      beaconView(startAt: now.add(const Duration(hours: 1)), canManage: true),
    );
    server.requests[kBeaconIdA] = [
      for (var i = 0; i < 51; i++)
        participant(userId: 'user$i', handle: 'user$i', name: 'User $i'),
    ];
    final router = await open(tester);

    expectNoOverflow(tester);
    expect(find.text('50+ requests'), findsOneWidget);
    expect(server.calls, ['mine', 'people:requested']);
    await tester.tap(find.text('Coffee'));
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/plans/$kBeaconIdA');
  });

  testWidgets('empty copy and Load more', (tester) async {
    await open(tester);
    expect(find.text('Nothing planned yet'), findsOneWidget);

    for (var i = 0; i < 25; i++) {
      server.mine.add(
        beaconView(
          startAt: now.add(Duration(hours: i + 1)),
          id: '12345678901234567${i.toString().padLeft(2, '0')}',
          title: 'Plan $i',
        ),
      );
    }
    await open(tester);
    // The plans list (R12's cards are taller; scoped to the list).
    final list = find
        .descendant(
          of: find.byType(RefreshIndicator),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('Plan 24'),
      300,
      scrollable: list,
    );
    await tester.pumpAndSettle();
    expect(find.text('Plan 24'), findsOneWidget);
    expect(find.text('Load more'), findsNothing);
  });

  testWidgets('a refresh that fails says so over the plans it keeps', (
    tester,
  ) async {
    server.mine.add(beaconView(startAt: now.add(const Duration(hours: 1))));
    await open(tester);
    expect(find.text('Coffee'), findsOneWidget);

    server.mineRefusals.add(const NetworkException('offline'));
    await tester.fling(find.text('Coffee'), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(find.text('Coffee'), findsOneWidget);
    expect(find.byType(AppNoticeBanner), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Coffee'), findsOneWidget);
    expect(find.byType(AppNoticeBanner), findsNothing);
  });
}
