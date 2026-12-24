import 'package:cached_network_image/cached_network_image.dart';
import 'package:dzeroth/features/beacons/data/beacons_repository.dart';
import 'package:dzeroth/features/beacons/domain/beacons_feature_flag.dart';
import 'package:dzeroth/features/location/domain/location_feature_flag.dart';
import 'package:dzeroth/features/location/domain/location_models.dart';
import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import 'package:dzeroth/features/search/domain/explore_feed.dart';
import 'package:dzeroth/features/search/data/search_repository.dart';
import 'package:dzeroth/features/search/domain/explore_tab.dart';
import 'package:dzeroth/features/search/presentation/explore_screen.dart';
import 'package:dzeroth/features/search/presentation/explore_trending_screen.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:fixnum/fixnum.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes/failing_image_cache.dart';
import '../support/fakes/fake_beacons_server.dart';
import '../support/fakes/fake_explore_feed_repository.dart';
import '../support/fakes/fake_search_repository.dart';
import '../support/fixtures/beacons_fixtures.dart';
import '../support/fixtures/explore_feed_fixtures.dart';
import '../support/fixtures/posts_fixtures.dart';
import '../support/helpers/screen_golden.dart';
import '../support/helpers/screen_looks.dart';
import '../support/rigs/context_pane_rig.dart';

// How Explore's For you and the whole list of trends look.

Trend _trend(int rank, String tag, int posts, {int? before}) => Trend(
  tag: tag,
  rank: rank,
  postCount: Int64(posts),
  previousRank: before,
  people: [
    for (final name in ['Vikram Shetty', 'Meera Pillai', 'Ananya Rao'])
      common.AuthorSnapshot(userId: name, handle: name, displayName: name),
  ],
);

/// Plans near Indiranagar, on days that are always ahead.
FakeBeaconsServer _plans() => FakeBeaconsServer()
  ..nearbyArea = const AreaRef(
    id: 'in.blr.indiranagar',
    name: 'Indiranagar',
    type: AreaType.area,
    cityId: 'in.blr',
    cityName: 'Bengaluru',
  )
  ..nearby.addAll([
    for (final (i, (title, activity)) in const [
      ('Filter coffee and sketching', pb.BeaconActivity.BEACON_ACTIVITY_COFFEE),
      ('Doubles, all levels', pb.BeaconActivity.BEACON_ACTIVITY_SPORTS),
      ('Sunrise walk', pb.BeaconActivity.BEACON_ACTIVITY_WALK),
      ('Dosa trail', pb.BeaconActivity.BEACON_ACTIVITY_MEAL),
    ].indexed)
      pb.NearbyBeacon(
        view: beaconView(
          startAt: DateTime(2099, 6, 5 + i, 9),
          id: '$i',
          title: title,
          activity: activity,
        ),
      ),
  ]);

void main() {
  setUpAll(() async {
    await loadScreenFonts();
    CachedNetworkImageProvider.defaultCacheManager = FailingImageCacheManager();
  });

  Future<void> open(
    WidgetTester tester,
    ScreenLook look, {
    String location = '/explore',
  }) async {
    final rig = ContextPaneRig(
      search: FakeSearchRepository()
        ..trendsResult = TrendsResult(
          trends: [
            _trend(1, 'WeekendBadminton', 2100, before: 9),
            _trend(2, 'FilterCoffee', 1400, before: 2),
            _trend(3, 'CubbonPark', 980, before: 0),
            _trend(4, 'NammaMetro', 760, before: 1),
            _trend(5, 'BookSwap', 410, before: 5),
          ],
          // Long ago, so the page names the day; Explore names none.
          computedAt: location == '/explore'
              ? DateTime.now()
              : DateTime(2024, 3, 5, 9),
          latest: Trend(tag: 'NammaMetro'),
        )
        ..postsHandler = (_, _, _) => SearchPostsPage(
          posts: [postView(1, text: 'Metro at 6 AM is the best seat in town.')],
        ),
    );
    await rig.pump(
      tester,
      location: location,
      width: look.width,
      height: look.height,
      brightness: look.brightness,
      textScale: look.textScale,
      textDirection: look.direction,
      page: (path) => path == '/explore'
          ? const ExploreScreen(initialTab: ExploreTab.forYou)
          : const ExploreTrendingScreen(),
      wrap: (app) => RepositoryProvider<ExploreFeedRepository>.value(
        value: FakeExploreFeedRepository(
          pages: {null: ExploreFeedPage(items: exploreFeedItems(9))},
        ),
        child: RepositoryProvider<BeaconsRepository>.value(
          value: _plans(),
          child: app,
        ),
      ),
      flags: const {...kContextPaneFlags, kFeatureBeacons, kFeatureLocation},
    );
    await tester.pumpAndSettle();
  }

  pictureScreen('explore', open);
  pictureScreen(
    'trending',
    (tester, look) => open(tester, look, location: '/explore/trending'),
    looks: [...kScreenLooks, kPhoneLargeText],
  );
}
