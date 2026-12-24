import 'package:dzeroth/app/session_wiring.dart' show UnexpectedErrorReporter;
import 'package:dzeroth/features/beacons/data/beacons_repository.dart';
import 'package:dzeroth/features/search/data/search_repository.dart';
import 'package:dzeroth/features/search/domain/search_results_tab.dart';
import 'package:dzeroth/features/search/presentation/search_results_screen.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/fakes/fake_beacons_server.dart';
import '../support/fakes/fake_search_repository.dart';
import '../support/fixtures/beacons_fixtures.dart';
import '../support/fixtures/posts_fixtures.dart';
import '../support/fixtures/suggestions_fixtures.dart';
import '../support/helpers/screen_golden.dart';
import '../support/helpers/screen_looks.dart';
import '../support/rigs/context_pane_rig.dart';
import '../support/rigs/search_directory_rig.dart';

// How the search results look, tab by tab. Top and Posts stand in the shell,
// so the wide pictures have the filters beside them; the others are the page
// alone.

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

  Future<void> openInShell(
    WidgetTester tester,
    ScreenLook look,
    SearchResultsTab tab,
  ) async {
    final rig = ContextPaneRig(
      search: FakeSearchRepository()
        ..postsResult = SearchPostsPage(
          posts: [
            postView(
              1,
              text:
                  'Best coffee near Cubbon Park? Somewhere that opens '
                  'before eight.',
            ),
            postView(
              2,
              text:
                  'Third Wave opens at eight. The #coffee cart by the '
                  'library is there from six.',
            ),
          ],
          normalizedTag: 'coffee',
        )
        ..peopleResult = SearchPeopleResult(
          users: [for (var i = 1; i <= 2; i++) suggestedUser(i)],
        ),
    );
    await rig.pump(
      tester,
      location: '/search',
      width: look.width,
      height: look.height,
      brightness: look.brightness,
      textScale: look.textScale,
      flags: const {...kContextPaneFlags, 'beacons', 'search_filters'},
      wrap: (app) => MultiRepositoryProvider(
        providers: [
          RepositoryProvider<UnexpectedErrorReporter>.value(value: (_, _) {}),
          RepositoryProvider<BeaconsRepository>.value(
            value: FakeBeaconsServer()
              ..public.add(
                beaconView(
                  startAt: DateTime(2099, 6, 5, 17, 30),
                  title: 'Filter coffee and sketching',
                  venue: 'Third Wave, Indiranagar',
                ),
              ),
          ),
        ],
        child: app,
      ),
      page: (_) => SearchResultsScreen(query: 'coffee', initialTab: tab),
    );
  }

  pictureScreen(
    'search_top',
    (tester, look) => openInShell(tester, look, SearchResultsTab.top),
    looks: [...kScreenLooks, kPhoneLargeText],
  );
  pictureScreen(
    'search_posts',
    (tester, look) => openInShell(tester, look, SearchResultsTab.latest),
    looks: [kPhoneLight, kDesktopDark],
  );
  for (final (name, tab) in [
    ('search_people', SearchResultsTab.people),
    ('search_lists', SearchResultsTab.lists),
    ('search_communities', SearchResultsTab.communities),
  ]) {
    pictureScreen(
      name,
      (tester, look) => open(tester, look, tab),
      looks: kOverlayLooks,
    );
  }
}
