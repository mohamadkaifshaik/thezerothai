import 'package:dzeroth/core/share/share_links.dart';
import 'package:dzeroth/features/beacons/data/beacons_repository.dart';
import 'package:dzeroth/features/beacons/domain/beacons_feature_flag.dart';
import 'package:dzeroth/features/onboarding/data/identity_repository.dart';
import 'package:dzeroth/features/rankings/data/rankings_repository.dart';
import 'package:dzeroth/features/rankings/domain/ranking_models.dart';
import 'package:dzeroth/features/rankings/presentation/bloc/rankings_cubit.dart';
import 'package:dzeroth/features/rankings/presentation/screens/creator_rank_screen.dart';
import 'package:dzeroth/features/rankings/presentation/screens/rankings_screen.dart';
import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pbenum.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/fakes/fake_rankings_repository.dart';
import '../support/fixtures/beacons_fixtures.dart';
import '../support/helpers/screen_golden.dart';
import '../support/helpers/screen_looks.dart';
import '../support/rigs/context_pane_rig.dart';

// How the boards and one person's place look.

class _MockIdentity extends Mock implements IdentityRepository {}

class _Plans extends Mock implements BeaconsRepository {}

final _people = [
  rankEntry(1, 'ananya', prev: 1, points: 1460, name: 'Ananya Rao'),
  rankEntry(2, 'vik', prev: 3, points: 1240, name: 'Vikram Shetty'),
  rankEntry(3, 'meera', prev: 2, points: 1180, name: 'Meera Pillai'),
  rankEntry(4, 'rahuln', prev: 6, points: 1020, name: 'Rahul Nair'),
  rankEntry(5, 'priyas', prev: 5, points: 960, name: 'Priya Suresh'),
  rankEntry(6, 'devshah', points: 915, name: 'Dev Shah'),
  rankEntry(7, 'tara', prev: 5, points: 880, name: 'Tara Iyer'),
  rankEntry(8, 'sana.a', prev: 9, points: 790, name: 'Sana Ali'),
  rankEntry(9, 'nikb', prev: 9, points: 655, name: 'Nikhil Bose'),
  rankEntry(10, 'leela', points: 610, name: 'Leela Thomas'),
];

CreatorRank _rank(String userId, RankingWindow window) {
  final month = window == RankingWindow.month;
  return CreatorRank(
    userId: userId,
    handle: 'ananya',
    displayName: 'Ananya Rao',
    avatarUrl: '',
    regionLabel: 'Bengaluru',
    rank: month ? 3 : 1,
    breakdown: month
        ? const ScoreBreakdown(
            plansPoints: 2100,
            plansCount: 84,
            postsPoints: 1314,
            videosPoints: 704,
            videosCount: 88,
            articlesPoints: 492,
            articlesCount: 82,
            totalPoints: 4610,
          )
        : const ScoreBreakdown(
            plansPoints: 700,
            plansCount: 28,
            postsPoints: 380,
            postsCount: 112,
            videosPoints: 224,
            videosCount: 28,
            articlesPoints: 156,
            articlesCount: 26,
            totalPoints: 1460,
          ),
    activePlan: ActivePlanPreview(
      beaconId: '7',
      title: 'Sunrise walk around the lake',
      venue: 'Ulsoor Lake, east gate',
      startAt: DateTime(2099, 6, 7, 6, 15),
    ),
    weeks: [
      if (month)
        for (final (i, place) in [9, 7, 7, 4, 2, 1].indexed)
          (monday: DateTime(2026, 11, 16 + 7 * i), rank: place),
    ],
  );
}

void main() {
  setUpAll(loadScreenFonts);

  Future<void> open(
    WidgetTester tester,
    ScreenLook look, {
    String location = '/rankings',
    ViewerRank viewer = const ViewerRank(
      optedIn: true,
      rank: 18,
      totalPoints: 860,
      geoCode: 'in.blr',
      regionLabel: 'Bengaluru',
    ),
  }) async {
    final repo = FakeRankingsRepository()
      ..entries = _people
      ..viewer = viewer
      ..creator = _rank
      ..updatedAt = DateTime(2024, 3, 5, 9);
    final cubit = RankingsCubit(repository: repo);
    addTearDown(cubit.close);
    final plans = _Plans();
    when(() => plans.getBeacon('7')).thenAnswer(
      (_) async => beaconView(
        id: '7',
        title: 'Sunrise walk around the lake',
        venue: 'Ulsoor Lake, east gate',
        activity: BeaconActivity.BEACON_ACTIVITY_WALK,
        startAt: DateTime(2099, 6, 7, 6, 15),
        accepted: 2,
      ),
    );
    await cubit.browseRegion('in.blr', label: 'Bengaluru');
    await ContextPaneRig().pump(
      tester,
      location: location,
      width: look.width,
      height: look.height,
      brightness: look.brightness,
      textScale: look.textScale,
      textDirection: look.direction,
      flags: const {...kContextPaneFlags, kFeatureBeacons},
      page: (path) => switch (path.split('/')) {
        ['', 'rankings', 'creator', final handle, final window] =>
          CreatorRankScreen(handle: handle, window: rankingWindowOf(window)),
        _ => const RankingsScreen(),
      },
      wrap: (app) => ShareLinksScope(
        links: ShareLinks(origin: 'https://dzeroth.test'),
        child: MultiRepositoryProvider(
          providers: [
            RepositoryProvider<RankingsRepository>.value(value: repo),
            RepositoryProvider<BeaconsRepository>.value(value: plans),
            RepositoryProvider<IdentityRepository>.value(
              value: _MockIdentity(),
            ),
          ],
          child: BlocProvider<RankingsCubit>.value(value: cubit, child: app),
        ),
      ),
    );
  }

  pictureScreen('rankings', open, looks: [...kScreenLooks, kPhoneLargeText]);
  pictureScreen(
    'rankings_no_city',
    (tester, look) => open(tester, look, viewer: const ViewerRank()),
    looks: [kPhoneDark, kDesktopDark],
  );
  pictureScreen(
    'rankings_points_rules',
    (tester, look) async {
      await open(tester, look, location: '/rankings/creator/ananya/week');
      final button = find.text('How points work');
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
    },
    looks: [kPhoneLight, kDesktopDark, kPhoneLargeText],
  );
  pictureScreen(
    'creator_rank',
    (tester, look) =>
        open(tester, look, location: '/rankings/creator/ananya/week'),
    looks: [...kScreenLooks, kPhoneLargeText],
  );
  pictureScreen(
    'creator_rank_month',
    (tester, look) =>
        open(tester, look, location: '/rankings/creator/ananya/month'),
  );
}
