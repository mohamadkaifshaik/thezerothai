import 'package:dzeroth/features/search/data/search_repository.dart';
import 'package:dzeroth/features/search/domain/search_results_tab.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/fixtures/posts_fixtures.dart';
import '../support/fixtures/suggestions_fixtures.dart';
import '../support/helpers/screen_golden.dart';
import '../support/helpers/screen_looks.dart';
import '../support/rigs/search_directory_rig.dart';

// How the search results look, tab by tab. The rig has no shell, so the wide
// pictures show the page alone.

void main() {
  setUpAll(() async {
    registerFallbackValue(searchList('x'));
    await loadScreenFonts();
  });

  Future<void> open(
    WidgetTester tester,
    ScreenLook look,
    SearchResultsTab tab,
  ) async {
    final rig = SearchDirectoryRig();
    rig.search
      ..postsResult = SearchPostsPage(
        posts: [
          postView(1, text: 'Third Wave opens at eight'),
          postView(2, text: 'Best coffee near Cubbon Park?'),
        ],
        normalizedTag: 'coffee',
      )
      ..peopleResult = SearchPeopleResult(
        users: [for (var i = 1; i <= 3; i++) suggestedUser(i)],
      )
      ..listsResult = SearchListsPage(
        lists: [
          searchList('l1'),
          searchList('l2', name: 'Roasters'),
        ],
      )
      ..communitiesResult = SearchCommunitiesPage(
        communities: [
          searchCommunity('c1'),
          searchCommunity('c2', name: 'Home baristas'),
        ],
      );
    await rig.pump(
      tester,
      tab: tab,
      size: look.size,
      brightness: look.brightness,
      textScale: look.textScale,
    );
  }

  for (final (name, tab) in [
    ('search_top', SearchResultsTab.top),
    ('search_people', SearchResultsTab.people),
    ('search_lists', SearchResultsTab.lists),
    ('search_communities', SearchResultsTab.communities),
  ]) {
    pictureScreen(
      name,
      (tester, look) => open(tester, look, tab),
      looks: tab == SearchResultsTab.top ? kScreenLooks : kOverlayLooks,
    );
  }
}
