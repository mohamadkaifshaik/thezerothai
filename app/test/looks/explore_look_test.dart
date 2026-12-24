import 'package:dzeroth/features/search/domain/explore_feed.dart';
import 'package:dzeroth/features/search/data/search_repository.dart';
import 'package:dzeroth/features/search/domain/explore_tab.dart';
import 'package:dzeroth/features/search/presentation/explore_screen.dart';
import 'package:dzeroth/features/search/presentation/explore_trending_screen.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:fixnum/fixnum.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes/fake_explore_feed_repository.dart';
import '../support/fakes/fake_search_repository.dart';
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

void main() {
  setUpAll(loadScreenFonts);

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
        value: FakeExploreFeedRepository(),
        child: app,
      ),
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
