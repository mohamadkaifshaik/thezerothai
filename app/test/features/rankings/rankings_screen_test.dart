import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/home/presentation/widgets/home_notifications_button.dart';
import 'package:dzeroth/features/notifications/presentation/bloc/unread_badge_cubit.dart';
import 'package:dzeroth/features/rankings/data/rankings_repository.dart';
import 'package:dzeroth/features/rankings/domain/ranking_models.dart';
import 'package:dzeroth/features/rankings/presentation/bloc/rankings_cubit.dart';
import 'package:dzeroth/features/rankings/presentation/screens/rankings_screen.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakeRankingsRepository implements RankingsRepository {
  _FakeRankingsRepository({this.optedIn = true});

  bool optedIn;
  int getCalls = 0;
  String? lastOptInArea;

  @override
  Future<LeaderboardData> getLeaderboard({
    required RankingScope scope,
    required RankingWindow window,
    required RankingCategory category,
    String geoCode = '',
  }) async {
    getCalls++;
    final label = switch (scope) {
      RankingScope.district => 'Hyderabad',
      RankingScope.state => 'Telangana',
      RankingScope.country => 'India',
      RankingScope.global => 'Global',
    };
    return LeaderboardData(
      scope: scope,
      geoCode: scope == RankingScope.district ? 'in.hyd' : 'IN-TG',
      regionLabel: label,
      window: window,
      category: category,
      updatedAt: DateTime.now(),
      entries: [
        LeaderboardEntry(
          rank: 1,
          previousRank: 2,
          userId: 'u1',
          handle: 'suresh_k',
          displayName: 'Suresh K.',
          avatarUrl: '',
          verified: true,
          subscriptionVerified: false,
          primaryStrength: 'Video Creator',
          totalPoints: 24500,
          breakdown: const ScoreBreakdown(
            plansPoints: 6200,
            videosPoints: 12400,
            articlesPoints: 3100,
            postsPoints: 2800,
            totalPoints: 24500,
          ),
          activePlan: ActivePlanPreview(
            beaconId: '1000000000000000001',
            title: 'Sunday Morning Run',
            venue: 'KBR Park',
            startAt: DateTime.now().add(const Duration(hours: 18)),
          ),
        ),
        const LeaderboardEntry(
          rank: 2,
          previousRank: 1,
          userId: 'u2',
          handle: 'ananya_r',
          displayName: 'Ananya R.',
          avatarUrl: '',
          verified: false,
          subscriptionVerified: false,
          primaryStrength: 'Plan Host',
          totalPoints: 18200,
          breakdown: ScoreBreakdown(
            plansPoints: 11200,
            videosPoints: 3200,
            articlesPoints: 2100,
            postsPoints: 1700,
            totalPoints: 18200,
          ),
        ),
        const LeaderboardEntry(
          rank: 3,
          previousRank: 3,
          userId: 'u3',
          handle: 'rahul_m',
          displayName: 'Rahul M.',
          avatarUrl: '',
          verified: false,
          subscriptionVerified: false,
          primaryStrength: 'Post Creator',
          totalPoints: 15800,
          breakdown: ScoreBreakdown(
            plansPoints: 2800,
            videosPoints: 3900,
            articlesPoints: 2900,
            postsPoints: 6200,
            totalPoints: 15800,
          ),
        ),
        const LeaderboardEntry(
          rank: 4,
          previousRank: 5,
          userId: 'u4',
          handle: 'priya_s',
          displayName: 'Priya Sharma',
          avatarUrl: '',
          verified: false,
          subscriptionVerified: false,
          primaryStrength: 'Plan Host',
          totalPoints: 12400,
          breakdown: ScoreBreakdown(
            plansPoints: 4500,
            videosPoints: 3400,
            articlesPoints: 2500,
            postsPoints: 2000,
            totalPoints: 12400,
          ),
        ),
      ],
      viewerRank: optedIn
          ? ViewerRank(
              optedIn: true,
              rank: 42,
              totalPoints: 1240,
              pointsToTop10: 6660,
              geoCode: 'in.hyd',
              regionLabel: label,
            )
          : const ViewerRank(
              optedIn: false,
              suggestedCityId: 'in.hyd',
              suggestedCityName: 'Hyderabad',
            ),
    );
  }

  @override
  Future<ViewerRank> setRankingRegion({required String areaId}) async {
    optedIn = true;
    lastOptInArea = areaId;
    return const ViewerRank(
      optedIn: true,
      geoCode: 'in.hyd',
      regionLabel: 'Hyderabad',
    );
  }

  @override
  Future<ViewerRank> clearRankingRegion() async {
    optedIn = false;
    return const ViewerRank(optedIn: false);
  }

  @override
  Future<bool> recordContentSignal({
    required String postId,
    required bool isVideoWatch,
  }) async => true;
}

void main() {
  test('a region completion after reset leaves the next board alone', () async {
    final repo = _FakeRankingsRepository();
    var uid = 'a';
    final c = RankingsCubit(repository: repo, uid: () => uid);
    addTearDown(c.close);
    final write = c.clearRegion();
    uid = 'b';
    c.reset();
    await c.setScope(RankingScope.state);
    await write;
    expect(c.state.scope, RankingScope.state);
    expect(c.state.submittingRegion, isFalse);
    expect(repo.getCalls, 1);
  });

  test('RankingsCubit caches per board and switches scopes/windows', () async {
    final repo = _FakeRankingsRepository();
    final cubit = RankingsCubit(repository: repo);

    await cubit.load();
    expect(cubit.state.data?.regionLabel, 'Hyderabad');
    expect(repo.getCalls, 1);

    // Cached hit for same scope/window/category.
    await cubit.load();
    expect(repo.getCalls, 1);

    // Switching to State fetches State board.
    await cubit.setScope(RankingScope.state);
    expect(cubit.state.data?.regionLabel, 'Telangana');
    expect(repo.getCalls, 2);

    // Switching to Month fetches Month board.
    await cubit.setWindow(RankingWindow.month);
    expect(cubit.state.window, RankingWindow.month);
    expect(repo.getCalls, 3);

    await cubit.close();
  });

  testWidgets('RankingsScreen renders phone layout and opens breakdown sheet', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final repo = _FakeRankingsRepository(optedIn: true);
    final cubit = RankingsCubit(repository: repo);

    await tester.pumpWidget(
      MaterialApp(
        theme: appLightTheme,
        home: BlocProvider<RankingsCubit>.value(
          value: cubit,
          child: const RankingsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Top 10'), findsOneWidget);
    expect(find.text('Your rank: #42'), findsOneWidget);
    expect(find.text('Suresh K.'), findsOneWidget);
    expect(find.text('Ananya R.'), findsOneWidget);
    expect(find.text('Rahul M.'), findsOneWidget);
    expect(find.text('Priya Sharma'), findsOneWidget);
    expect(find.text('+ Host Plan'), findsOneWidget);

    // Tap #1 creator to open bottom sheet Score Breakdown + Join Plan CTA.
    await tester.tap(find.text('Suresh K.'));
    await tester.pumpAndSettle();
    expect(find.text('SCORE BREAKDOWN'), findsOneWidget);
    expect(find.text('Join Plan'), findsOneWidget);

    await cubit.close();
  });

  testWidgets(
    'RankingsScreen shows pre-filled LocationService opt-in when not opted in',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final repo = _FakeRankingsRepository(optedIn: false);
      final cubit = RankingsCubit(repository: repo);

      await tester.pumpWidget(
        MaterialApp(
          theme: appLightTheme,
          home: BlocProvider<RankingsCubit>.value(
            value: cubit,
            child: const RankingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Join regional rankings'), findsOneWidget);
      expect(find.text('Opt in'), findsOneWidget);

      // Opting in asks first and says what becomes public.
      await tester.tap(find.text('Opt in'));
      await tester.pumpAndSettle();
      expect(find.text('Show you on public rankings?'), findsOneWidget);
      expect(find.textContaining('never your exact location'), findsOneWidget);

      // Cancelling writes nothing.
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(repo.lastOptInArea, isNull);

      await tester.tap(find.text('Opt in'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Join rankings'));
      await tester.pumpAndSettle();

      expect(repo.lastOptInArea, 'in.hyd');
      expect(find.text('+ Host Plan'), findsOneWidget);

      await cubit.close();
    },
  );

  testWidgets(
    'RankingsScreen desktop layout shows persistent breakdown panel',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final repo = _FakeRankingsRepository(optedIn: true);
      final cubit = RankingsCubit(repository: repo);

      await tester.pumpWidget(
        MaterialApp(
          theme: appLightTheme,
          home: BlocProvider<RankingsCubit>.value(
            value: cubit,
            child: const RankingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Persistent breakdown panel is visible immediately on desktop without tapping.
      expect(find.text('SCORE BREAKDOWN'), findsOneWidget);
      expect(find.text('Join Plan'), findsOneWidget);

      await cubit.close();
    },
  );

  testWidgets('HomeNotificationsButton shows unread badge', (tester) async {
    final badgeCubit = UnreadBadgeCubit()..seed(5);
    await tester.pumpWidget(
      MaterialApp(
        theme: appLightTheme,
        home: Scaffold(
          body: BlocProvider<UnreadBadgeCubit>.value(
            value: badgeCubit,
            child: const HomeNotificationsButton(),
          ),
        ),
      ),
    );
    expect(find.text('5'), findsOneWidget);
    await badgeCubit.close();
  });
}
