import 'dart:async';

import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/beacons/data/beacons_repository.dart';
import 'package:dzeroth/features/beacons/domain/beacons_feature_flag.dart';
import 'package:dzeroth/features/beacons/presentation/widgets/cards/plan_card.dart';
import 'package:dzeroth/features/onboarding/data/identity_repository.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/rankings/data/rankings_repository.dart';
import 'package:dzeroth/features/rankings/domain/ranking_models.dart';
import 'package:dzeroth/features/rankings/presentation/bloc/creator_rank_cubit.dart';
import 'package:dzeroth/features/rankings/presentation/bloc/rankings_cubit.dart';
import 'package:dzeroth/features/rankings/presentation/screens/creator_rank_screen.dart';
import 'package:dzeroth/features/rankings/presentation/widgets/place_history.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../support/fakes/fake_rankings_repository.dart';
import '../../support/fakes/lists_flags_support.dart';
import '../../support/fixtures/beacons_fixtures.dart';
import '../../support/rigs/theme_harness.dart';

class _PendingRanks extends FakeRankingsRepository {
  final week = Completer<CreatorRank>();
  final month = Completer<CreatorRank>();

  @override
  Future<CreatorRank> getCreatorRank({
    required String userId,
    required RankingWindow window,
  }) {
    ranksAsked.add((userId, window));
    return (window == RankingWindow.week ? week : month).future;
  }
}

class _MockIdentity extends Mock implements IdentityRepository {}

class _Plans extends Mock implements BeaconsRepository {}

void main() {
  late FakeRankingsRepository repo;
  late RankingsCubit board;
  late _MockIdentity people;

  CreatorRank rank(String id, RankingWindow window) => CreatorRank(
    userId: id,
    handle: 'a',
    displayName: 'Ananya Rao',
    avatarUrl: '',
    regionLabel: 'Bengaluru',
    rank: window == RankingWindow.week ? 1 : 3,
    breakdown: const ScoreBreakdown(
      plansPoints: 700,
      plansCount: 28,
      postsPoints: 380,
      videosPoints: 8,
      videosCount: 1,
      totalPoints: 1088,
    ),
    activePlan: ActivePlanPreview(
      beaconId: '7',
      title: 'Sunrise walk',
      venue: 'Ulsoor Lake',
      startAt: DateTime.now().add(const Duration(days: 2)),
    ),
    weeks: window == RankingWindow.week
        ? const []
        : [
            for (final (i, r) in [9, 7, 1].indexed)
              (monday: DateTime(2026, 11, 30 + 7 * i), rank: r),
          ],
  );

  setUp(() {
    repo = FakeRankingsRepository()..creator = rank;
    board = RankingsCubit(repository: repo);
    people = _MockIdentity();
    when(() => people.getProfile(handle: any(named: 'handle')))
        .thenAnswer((_) async => identity.Profile(userId: 'u-link'));
  });
  tearDown(() => board.close());

  Future<void> open(
    WidgetTester tester, {
    RankingWindow window = RankingWindow.week,
    Size size = const Size(390, 1400),
    double textScale = 1,
  }) => pumpThemed(
    tester,
    MultiRepositoryProvider(
      providers: [
        RepositoryProvider<RankingsRepository>.value(value: repo),
        RepositoryProvider<IdentityRepository>.value(value: people),
      ],
      child: BlocProvider<RankingsCubit>.value(
        value: board,
        child: CreatorRankScreen(handle: 'a', window: window),
      ),
    ),
    size: size,
    textScale: textScale,
    useScaffold: false,
  );

  testWidgets('the place, what earned it and the plan to join', (tester) async {
    await board.load();
    await open(tester);
    // The board knows who this is.
    expect(repo.ranksAsked, [('u-a', RankingWindow.week)]);
    verifyNever(() => people.getProfile(handle: any(named: 'handle')));
    expect(find.text('1st'), findsOneWidget);
    expect(find.text('this week'), findsOneWidget);
    expect(find.text('@a, Bengaluru'), findsOneWidget);
    expect(find.text('What earned 1,088 points'), findsOneWidget);
    expect(find.text('28 check-ins'), findsOneWidget);
    expect(find.text('1 response'), findsOneWidget);
    // The posts' points came partly before responses were counted.
    expect(find.textContaining('responses'), findsNothing);
    expect(find.byType(PlaceHistory), findsNothing);
    expect(find.text('Sunrise walk'), findsOneWidget);
  });

  testWidgets('the plan to join is the card of every list, once read', (
    tester,
  ) async {
    final plans = _Plans();
    when(() => plans.getBeacon('7')).thenAnswer(
      (_) async => beaconView(
        id: '7',
        title: 'Sunrise walk',
        startAt: DateTime.now().add(const Duration(days: 2)),
      ),
    );
    await board.load();
    await tester.pumpWidget(
      BlocProvider<OnboardingBloc>.value(
        value: listsFlags(const {kFeatureBeacons}),
        child: RepositoryProvider<BeaconsRepository>.value(
          value: plans,
          child: MaterialApp(
            theme: buildAppTheme(brightness: Brightness.light),
            home: MultiRepositoryProvider(
              providers: [
                RepositoryProvider<RankingsRepository>.value(value: repo),
                RepositoryProvider<IdentityRepository>.value(value: people),
              ],
              child: BlocProvider<RankingsCubit>.value(
                value: board,
                child: const CreatorRankScreen(
                  handle: 'a',
                  window: RankingWindow.week,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byType(PlanCard), 200);
    expect(find.text('3 spots left'), findsOneWidget);
    expect(find.text('Ask to join'), findsOneWidget);
  });

  testWidgets('a link finds the person by their handle', (tester) async {
    await open(tester);
    expect(repo.ranksAsked, [('u-link', RankingWindow.week)]);
  });

  for (final lateError in [false, true]) {
    test(
      'week-month-week shares a load, late month error = $lateError',
      () async {
        final pending = _PendingRanks();
        var lookups = 0;
        final cubit = CreatorRankCubit(
          repository: pending,
          userId: () async {
            lookups++;
            return 'u';
          },
        );
        addTearDown(cubit.close);
        final first = cubit.load();
        final other = cubit.show(RankingWindow.month);
        final again = cubit.show(RankingWindow.week);
        pending.week.complete(rank('u', RankingWindow.week));
        await Future.wait([first, again]);
        if (lateError) {
          pending.month.completeError(const NetworkException('offline'));
        } else {
          pending.month.complete(rank('u', RankingWindow.month));
        }
        await other;
        expect(cubit.state.rank?.rank, 1);
        expect(cubit.state.error, isNull);
        expect(lookups, 1);
        expect(pending.ranksAsked, [
          ('u', RankingWindow.week),
          ('u', RankingWindow.month),
        ]);
        if (!lateError) {
          await cubit.show(RankingWindow.month);
          await cubit.show(RankingWindow.week);
          expect(cubit.state.rank?.rank, 1);
          expect(pending.ranksAsked, hasLength(2));
        }
      },
    );
  }

  testWidgets('ranked dates span a missing week and a year boundary', (
    tester,
  ) async {
    final first = DateTime(2026, 12, 21);
    final last = DateTime(2027, 1, 4);
    expect(rankedDaysBetween(first, last), 14);
    expect(rankedDaysBetween(first, DateTime(2026, 12, 28)), 7);
    await pumpThemed(
      tester,
      Scaffold(
        body: PlaceHistory(
          weeks: [(monday: first, rank: 9), (monday: last, rank: 2)],
        ),
      ),
    );
    expect(
      find.bySemanticsLabel(
        'Ranked weeks. Dec 21, 2026, 9th. Jan 4, 2027, 2nd',
      ),
      findsOneWidget,
    );
  });

  testWidgets('the month has the weeks before; each period is asked for once', (
    tester,
  ) async {
    await open(tester, window: RankingWindow.month);
    expect(find.text('Recent ranked weeks'), findsOneWidget);
    expect(
      find.bySemanticsLabel(
        'Ranked weeks. Nov 30, 2026, 9th. Dec 7, 2026, 7th. Dec 14, 2026, 1st',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('This week'));
    await tester.pumpAndSettle();
    expect(find.text('1st'), findsOneWidget);
    await tester.tap(find.text('This month'));
    await tester.pumpAndSettle();
    expect(find.text('3rd'), findsOneWidget);
    expect(repo.ranksAsked.map((a) => a.$2), [
      RankingWindow.month,
      RankingWindow.week,
    ]);
  });

  testWidgets('someone who takes no part, and a failure', (tester) async {
    repo.error = const NotFoundException('no');
    await open(tester);
    expect(find.text("@a isn't on the rankings"), findsOneWidget);

    repo.error = const NetworkException('down');
    await tester.pumpWidget(const SizedBox());
    await open(tester);
    repo.error = null;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Ananya Rao'), findsOneWidget);
  });

  for (final width in [320.0, 820.0]) {
    testWidgets('fits at ${width.toInt()} dp with text at 2.0', (tester) async {
      await open(
        tester,
        window: RankingWindow.month,
        size: Size(width, 2600),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      expect(find.byType(PlaceHistory), findsOneWidget);
    });
  }
}
