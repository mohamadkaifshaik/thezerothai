import 'package:dzeroth/features/search/data/search_repository.dart';
import 'package:dzeroth/features/search/presentation/explore_trending_screen.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pbenum.dart';
import 'package:fixnum/fixnum.dart' show Int64;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

import '../../../support/rigs/context_pane_rig.dart';
import '../../../support/fakes/failing_image_cache.dart';
import '../../../support/fakes/fake_search_repository.dart';
import '../../../support/rigs/search_field_rig.dart';

pb.PostView _photo(String id, int seconds) => pb.PostView(
  post: pb.Post(
    postId: id,
    kind: PostKind.POST_KIND_POST,
    createdAt: Timestamp(seconds: Int64(seconds)),
    media: [
      common.MediaRef(
        url: 'https://m.test/$id.webp',
        thumbUrl: 'https://m.test/$id-t.webp',
      ),
    ],
  ),
);

/// The Trending page at phone width. [sectionFlags] are the retired
/// `trending_posts` / `trending_media` flags: they must change nothing now.
Future<ContextPaneRig> _open(
  WidgetTester tester, {
  required FakeSearchRepository repo,
  Set<String> sectionFlags = const {},
}) async {
  useFailingImageCache();
  final rig = ContextPaneRig(search: repo);
  await rig.pump(
    tester,
    location: '/explore/trending',
    width: 390,
    height: 844,
    flags: {...kContextPaneFlags, ...sectionFlags},
    page: (path) => switch (path) {
      '/explore/trending' => const ExploreTrendingScreen(),
      _ => Text('$path body'),
    },
  );
  await tester.pumpAndSettle();
  return rig;
}

FakeSearchRepository _repo() => FakeSearchRepository()
  ..trendsResult = TrendsResult(
    trends: [searchTrend('tag1', 1000, 1)],
    computedAt: DateTime.now().subtract(const Duration(hours: 2)),
  )
  ..exploreMediaResult = SearchPostsPage(
    posts: [_photo('a', 30), _photo('b', 20)],
  );

void main() {
  group('Trending page (See all)', () {
    testWidgets('has no media feed, and asks for none', (tester) async {
      final repo = _repo();
      await _open(
        tester,
        repo: repo,
        sectionFlags: const {'trending_posts', 'trending_media'},
      );
      expect(find.text('Media'), findsNothing);
      expect(find.byKey(const ValueKey('trending-media-a')), findsNothing);
      expect(repo.exploreMediaTokens, isEmpty);
      expect(find.text('#tag1'), findsOneWidget);
    });

    for (final (name, flags) in const <(String, Set<String>)>[
      ('both section flags on', {'trending_posts', 'trending_media'}),
      ('Posts alone', {'trending_posts'}),
      ('both section flags off', <String>{}),
    ]) {
      testWidgets('$name: a row pushes the results, and Back returns to the '
          'Trending page', (tester) async {
        final rig = await _open(tester, repo: _repo(), sectionFlags: flags);
        await tester.tap(find.text('#tag1'));
        await tester.pumpAndSettle();
        expect(rig.router.state.uri.path, '/search');
        expect(rig.router.state.uri.queryParameters['q'], '#tag1');
        expect(find.text('/search body'), findsOneWidget);
        expect(find.byType(ExploreTrendingScreen), findsNothing);

        rig.router.pop();
        await tester.pumpAndSettle();
        expect(rig.router.state.uri.path, '/explore/trending');
        expect(find.byType(ExploreTrendingScreen), findsOneWidget);
        expect(find.text('#tag1'), findsOneWidget);
      });
    }
  });
}
