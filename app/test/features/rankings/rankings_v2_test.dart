import 'dart:async';

import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/rankings/data/rankings_board_store.dart';
import 'package:dzeroth/features/rankings/data/rankings_repository.dart';
import 'package:dzeroth/features/rankings/domain/ranking_models.dart';
import 'package:dzeroth/features/rankings/presentation/bloc/rankings_cubit.dart';
import 'package:dzeroth/features/rankings/presentation/bloc/rankings_state.dart';
import 'package:dzeroth/features/rankings/presentation/rankings_error_messages.dart';
import 'package:dzeroth/features/rankings/presentation/screens/rankings_screen.dart';
import 'package:dzeroth/features/rankings/presentation/widgets/rank_row_card.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/rigs/theme_harness.dart';

LeaderboardEntry _entry(int rank, String uid, {int prev = 0, int pts = 100}) =>
    LeaderboardEntry(
      rank: rank,
      previousRank: prev,
      userId: uid,
      handle: uid,
      displayName: 'Creator $uid',
      avatarUrl: '',
      verified: false,
      subscriptionVerified: false,
      primaryStrength: 'Post Creator',
      totalPoints: pts,
      breakdown: ScoreBreakdown(postsPoints: pts, totalPoints: pts),
    );

/// A scriptable repository: [next] builds each answer, [error] fails it.
class _Repo implements RankingsRepository {
  final List<String> geoCodes = [];
  final List<RankingScope> scopes = [];
  Completer<ViewerRank>? save;
  AppException? error;
  DateTime? nextRefreshAt;
  int scored = 5;
  List<LeaderboardEntry> entries = [
    _entry(1, 'a', prev: 4, pts: 300),
    _entry(2, 'b', prev: 2, pts: 200),
    _entry(2, 'c', prev: 1, pts: 200),
    _entry(4, 'd', pts: 50),
  ];

  @override
  Future<LeaderboardData> getLeaderboard({
    required RankingScope scope,
    required RankingWindow window,
    required RankingCategory category,
    String geoCode = '',
  }) async {
    geoCodes.add(geoCode);
    scopes.add(scope);
    if (error != null) throw error!;
    final geo = geoCode.isNotEmpty
        ? geoCode
        : switch (scope) {
            RankingScope.district => 'in.hyd',
            RankingScope.state => 'IN-TG',
            RankingScope.country => 'IN',
            RankingScope.global => 'GLOBAL',
          };
    final sparse = scored < 3;
    return LeaderboardData(
      scope: scope,
      geoCode: geo,
      regionLabel: geo == 'in.blr' ? 'Bengaluru' : 'Hyderabad',
      window: window,
      category: category,
      entries: sparse ? const [] : entries,
      viewerRank: const ViewerRank(
        optedIn: true,
        rank: 2,
        geoCode: 'in.hyd',
        regionLabel: 'Hyderabad',
      ),
      updatedAt: DateTime.now(),
      nextRefreshAt: nextRefreshAt,
      scoredCreators: scored,
      minCreators: 3,
    );
  }

  @override
  Future<ViewerRank> setRankingRegion({required String areaId}) async =>
      save?.future ?? const ViewerRank(optedIn: true);

  @override
  Future<ViewerRank> clearRankingRegion() async => const ViewerRank();

  @override
  Future<bool> recordContentSignal({
    required String postId,
    required bool isVideoWatch,
  }) async => true;
}

Future<void> _pumpScreen(
  WidgetTester tester,
  RankingsCubit cubit, {
  Size size = const Size(390, 844),
}) async {
  await pumpThemed(
    tester,
    BlocProvider<RankingsCubit>.value(
      value: cubit,
      child: const RankingsScreen(),
    ),
    size: size,
    useScaffold: false,
  );
}

void main() {
  for (final fails in [true, false]) {
    test(
      'region write survives a cache hit and board switch (fails=$fails)',
      () async {
        final repo = _Repo()..save = Completer<ViewerRank>();
        final c = RankingsCubit(repository: repo, uid: () => 'a');
        addTearDown(c.close);
        await c.load();
        final pending = c.optInRegion('here');
        await c.load();
        await c.browseRegion('in.blr', label: 'Bengaluru');
        expect(c.state.submittingRegion, isTrue);
        if (fails) {
          repo.save!.completeError(const NetworkException('down'));
        } else {
          repo.save!.complete(const ViewerRank());
        }
        expect(await pending, fails ? isNotNull : isNull);
        expect(c.state.submittingRegion, isFalse);
        expect(c.state.browseGeoCode, 'in.blr');
        expect(repo.geoCodes.length, fails ? 2 : 3);
      },
    );
  }

  group('stale-while-revalidate', () {
    test(
      'promotion cannot extend the server deadline or mask rollback',
      () async {
        final expiry = DateTime.now().add(const Duration(hours: 1));
        final repo = _Repo()..nextRefreshAt = expiry;
        final store = MemoryRankingsBoardStore();
        var now = expiry.subtract(const Duration(seconds: 1));
        RankingsCubit build() => RankingsCubit(
          repository: repo,
          store: store,
          uid: () => 'u1',
          now: () => now,
        );
        final seed = build();
        await seed.load();
        await seed.close();
        final cubit = build();
        addTearDown(cubit.close);
        await cubit.load();
        expect(repo.geoCodes, hasLength(1));
        now = expiry;
        repo.nextRefreshAt = expiry.add(const Duration(hours: 1));
        await cubit.load();
        expect(repo.geoCodes, hasLength(2));
        now = now.subtract(const Duration(seconds: 2));
        await cubit.load();
        await cubit.load();
        expect(repo.geoCodes, hasLength(3));
      },
    );
    test('a saved board that is still current needs no RPC', () async {
      final repo = _Repo()
        ..nextRefreshAt = DateTime.now().add(const Duration(hours: 3));
      final store = MemoryRankingsBoardStore();
      final first = RankingsCubit(
        repository: repo,
        store: store,
        uid: () => 'u1',
      );
      await first.load();
      expect(repo.geoCodes, hasLength(1));
      await first.close();

      // A new session (app restart): paints from the device, no network.
      final second = RankingsCubit(
        repository: repo,
        store: store,
        uid: () => 'u1',
      );
      await second.load();
      expect(repo.geoCodes, hasLength(1));
      expect(second.state.status, RankingsStatus.ready);
      expect(second.state.data?.entries, hasLength(4));
      await second.close();
    });

    test(
      'a saved board past its refresh time paints, then refreshes',
      () async {
        final repo = _Repo()
          ..nextRefreshAt = DateTime.now().subtract(const Duration(minutes: 1));
        final store = MemoryRankingsBoardStore();
        final first = RankingsCubit(
          repository: repo,
          store: store,
          uid: () => 'u1',
        );
        await first.load();
        await first.close();

        final second = RankingsCubit(
          repository: repo,
          store: store,
          uid: () => 'u1',
        );
        final seen = <RankingsState>[];
        final sub = second.stream.listen(seen.add);
        await second.load();
        await sub.cancel();
        expect(repo.geoCodes, hasLength(2));
        // The cached board was on screen (ready + refreshing) before the RPC.
        expect(
          seen.any(
            (s) =>
                s.status == RankingsStatus.ready &&
                s.refreshing &&
                s.data != null,
          ),
          isTrue,
        );
        expect(seen.any((s) => s.status == RankingsStatus.loading), isFalse);
        expect(second.state.refreshing, isFalse);
        await second.close();
      },
    );

    test('offline keeps the saved board and reports the error', () async {
      final repo = _Repo();
      final store = MemoryRankingsBoardStore();
      final first = RankingsCubit(
        repository: repo,
        store: store,
        uid: () => 'u1',
      );
      await first.load();
      await first.close();

      repo.error = const NetworkException('down');
      final second = RankingsCubit(
        repository: repo,
        store: store,
        uid: () => 'u1',
      );
      await second.load();
      expect(second.state.status, RankingsStatus.failed);
      expect(second.state.data?.entries, hasLength(4));
      expect(second.state.errorMessage, isNotNull);
      await second.close();
    });

    test('another account never sees the saved board', () async {
      final repo = _Repo()
        ..nextRefreshAt = DateTime.now().add(const Duration(hours: 3));
      final store = MemoryRankingsBoardStore();
      var uid = 'u1';
      final cubit = RankingsCubit(
        repository: repo,
        store: store,
        uid: () => uid,
      );
      await cubit.load();
      cubit.reset();
      uid = 'u2';
      repo.error = const NetworkException('down');
      await cubit.load();
      expect(cubit.state.data, isNull);
      expect(cubit.state.status, RankingsStatus.failed);
      await cubit.close();
    });

    test('a failed load on a new board never shows the old one', () async {
      final repo = _Repo();
      final cubit = RankingsCubit(repository: repo);
      await cubit.load();
      repo.error = const NetworkException('down');
      await cubit.setScope(RankingScope.state);
      expect(cubit.state.data, isNull);
      expect(cubit.state.status, RankingsStatus.failed);
      await cubit.close();
    });
  });

  group('region switcher', () {
    test('browsing sends the geo code and a tier change resets it', () async {
      final repo = _Repo();
      final cubit = RankingsCubit(repository: repo);
      await cubit.load();
      await cubit.browseRegion('in.blr', label: 'Bengaluru');
      expect(repo.geoCodes.last, 'in.blr');
      expect(cubit.state.data?.regionLabel, 'Bengaluru');
      await cubit.setScope(RankingScope.state);
      expect(cubit.state.browseGeoCode, isEmpty);
      expect(repo.geoCodes.last, isEmpty);
      await cubit.browseRegion('');
      expect(repo.geoCodes, hasLength(3));
      await cubit.close();
    });

    testWidgets('picking a city loads its board', (tester) async {
      final repo = _Repo();
      final cubit = RankingsCubit(repository: repo);
      await _pumpScreen(tester, cubit);
      await tester.tap(find.byTooltip('Change region, now Hyderabad'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bengaluru').last);
      await tester.pumpAndSettle();
      expect(repo.geoCodes.last, 'in.blr');
      expect(find.text('Bengaluru'), findsWidgets);
      await cubit.close();
    });
  });

  group('board rows', () {
    testWidgets('ties share a rank and movement is announced', (tester) async {
      final repo = _Repo();
      final cubit = RankingsCubit(repository: repo);
      await _pumpScreen(tester, cubit);
      expect(find.text('=2'), findsNWidgets(2));
      expect(find.text('1'), findsWidgets); // rank 1, and "down 1"
      expect(find.text('New'), findsOneWidget); // d has no previous rank
      expect(
        find.bySemanticsLabel(
          RegExp(r'^Rank 2, tied, Creator c, .*down 1 place$'),
        ),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(RegExp(r'^Rank 1, Creator a, .*up 3 places$')),
        findsOneWidget,
      );
      await cubit.close();
    });

    test('semantics sentence', () {
      expect(
        RankRowCard.semanticsLabel(_entry(3, 'x', prev: 3, pts: 1200)),
        'Rank 3, Creator x, @x, 1,200 points, no change',
      );
      expect(
        RankRowCard.semanticsLabel(_entry(5, 'y'), tied: true),
        'Rank 5, tied, Creator y, @y, 100 points, new on the board',
      );
    });
  });

  group('empty states', () {
    testWidgets('a sparse board says how many creators it needs', (
      tester,
    ) async {
      final repo = _Repo()..scored = 2;
      final cubit = RankingsCubit(repository: repo);
      await _pumpScreen(tester, cubit);
      expect(find.text('Not enough creators yet'), findsOneWidget);
      expect(
        find.textContaining('once 3 creators in Hyderabad'),
        findsOneWidget,
      );
      expect(find.textContaining('2 so far'), findsOneWidget);
      // The period pill stays usable on an empty board.
      expect(find.text('This week'), findsOneWidget);
      await tester.tap(find.text('See the State board'));
      await tester.pumpAndSettle();
      expect(repo.scopes.last, RankingScope.state);
      await cubit.close();
    });

    testWidgets('an error with nothing saved offers Retry', (tester) async {
      final repo = _Repo()..error = const NetworkException('down');
      final cubit = RankingsCubit(repository: repo);
      await _pumpScreen(tester, cubit);
      expect(find.text('Unable to load rankings'), findsOneWidget);
      repo.error = null;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Creator a'), findsOneWidget);
      await cubit.close();
    });

    testWidgets('saved rows stay on screen with a banner when offline', (
      tester,
    ) async {
      final repo = _Repo();
      final cubit = RankingsCubit(repository: repo, cacheTtl: Duration.zero);
      await _pumpScreen(tester, cubit);
      repo.error = const NetworkException('down');
      await cubit.load(forceRefresh: true);
      await tester.pumpAndSettle();
      expect(find.text('Creator a'), findsOneWidget);
      expect(find.textContaining('Showing saved rankings.'), findsOneWidget);
      await cubit.close();
    });
  });

  group('layout', () {
    for (final size in const [
      Size(390, 844),
      Size(820, 1180),
      Size(1440, 900),
    ]) {
      for (final scale in const [1.0, 2.0]) {
        testWidgets('no overflow at ${size.width.toInt()} dp x$scale', (
          tester,
        ) async {
          final repo = _Repo();
          final cubit = RankingsCubit(repository: repo);
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          await pumpThemed(
            tester,
            BlocProvider<RankingsCubit>.value(
              value: cubit,
              child: const RankingsScreen(),
            ),
            size: size,
            textScale: scale,
            useScaffold: false,
          );
          expect(tester.takeException(), isNull);
          expect(find.text('Top 10'), findsOneWidget);
          expect(find.text('This week'), findsOneWidget);
          await cubit.close();
        });
      }
    }

    testWidgets('the rank bar clears the bottom inset the shell reports', (
      tester,
    ) async {
      final repo = _Repo();
      final cubit = RankingsCubit(repository: repo);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(390, 844),
              padding: EdgeInsets.only(bottom: 96),
            ),
            child: BlocProvider<RankingsCubit>.value(
              value: cubit,
              child: const RankingsScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final bar = tester.getRect(find.text('Your rank: #2'));
      expect(bar.bottom, lessThanOrEqualTo(844 - 96));
      await cubit.close();
    });
  });

  test('daily limit copy says tomorrow', () {
    expect(
      rankingsRegionErrorMessage(
        const RateLimitedException('x', limitName: 'rankings_region_daily'),
      ),
      contains('tomorrow'),
    );
    expect(
      rankingsRegionErrorMessage(const RateLimitedException('x')),
      contains('minute'),
    );
  });
}
