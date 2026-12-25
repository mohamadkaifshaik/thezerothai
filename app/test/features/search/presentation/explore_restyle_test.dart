import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:dzeroth/features/search/presentation/widgets/explore/explore_trends_section.dart';
import 'package:dzeroth/features/search/data/search_repository.dart';
import 'package:dzeroth/features/search/domain/explore_feed.dart';
import 'package:dzeroth/features/search/domain/explore_tab.dart';
import 'package:dzeroth/features/search/domain/explore_media.dart';
import 'package:dzeroth/features/search/presentation/explore_screen.dart';
import 'package:dzeroth/features/search/presentation/explore_trending_screen.dart';
import 'package:dzeroth/features/search/presentation/widgets/explore/explore_feed_tile.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pbenum.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/app_side_column.dart';
import 'package:fixnum/fixnum.dart' show Int64;
import 'package:flutter_bloc/flutter_bloc.dart' show RepositoryProvider;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

import '../../../support/helpers/app_fonts.dart';
import '../../../support/rigs/context_pane_rig.dart';
import '../../../support/fixtures/explore_feed_fixtures.dart';
import '../../../support/fakes/failing_image_cache.dart';
import '../../../support/fakes/fake_explore_feed_repository.dart';
import '../../../support/fakes/fake_search_repository.dart';
import '../../../support/rigs/search_field_rig.dart';

// Explore at three widths, light and dark: the For you tab (Trending's top
// rows, People to follow), the Explore tab's feed grid, and the standalone
// Trending page (the full list).

const _screenshots = bool.fromEnvironment('EXPLORE_SCREENSHOTS');

Future<void> _capture(WidgetTester tester, String name) async {
  if (!_screenshots) return;
  // Let the (real) image loads finish, then paint them.
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 250)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
  await tester.runAsync(() async {
    final image = await captureImage(tester.element(find.byType(MaterialApp)));
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('build/artifacts/explore/$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

pb.PostView _photo(
  String id,
  int seconds, {
  int images = 1,
  PostKind kind = PostKind.POST_KIND_POST,
  bool thumbs = true,
}) => pb.PostView(
  post: pb.Post(
    postId: id,
    kind: kind,
    createdAt: Timestamp(seconds: Int64(seconds)),
    media: [
      for (var i = 0; i < images; i++)
        common.MediaRef(
          url: 'https://m.test/$id-$i.webp',
          thumbUrl: thumbs ? 'https://m.test/$id-$i-t.webp' : '',
        ),
    ],
  ),
);

SearchPostsPage _byTag(String query, String? token) {
  switch (query) {
    case '#tag1':
      return SearchPostsPage(posts: [_photo('10', 10), _photo('dup', 30)]);
    case '#tag2':
      return SearchPostsPage(posts: [_photo('20', 20), _photo('dup', 30)]);
    case '#tag3':
      return SearchPostsPage(posts: [_photo('5', 5)]);
  }
  return const SearchPostsPage();
}

FakeSearchRepository _repo({int trends = 6}) {
  final repo = FakeSearchRepository()
    ..trendsResult = TrendsResult(
      trends: [
        for (var i = 1; i <= trends; i++)
          searchTrend('tag$i', 1000 * (trends - i + 1), i),
      ],
      computedAt: DateTime.now().subtract(const Duration(hours: 2)),
    )
    ..postsHandler = (q, tab, token) => _byTag(q, token);
  return repo;
}

int _postCalls(FakeSearchRepository r) =>
    r.calls.where((c) => c.startsWith('posts:')).length;

const _sizes = <String, Size>{
  'phone': Size(390, 844),
  'tablet': Size(1024, 768),
  'desktop': Size(1440, 900),
};

const _flags = {...kContextPaneFlags, 'media'};

Future<ContextPaneRig> _open(
  WidgetTester tester,
  Size size, {
  FakeSearchRepository? repo,
  Set<String> flags = _flags,
  double textScale = 1,
  Brightness brightness = Brightness.light,
  String location = '/explore',
  bool forYou = false,
}) async {
  useFailingImageCache();
  late ContextPaneRig rig;
  rig = ContextPaneRig(search: repo ?? _repo());
  await rig.pump(
    tester,
    location: location,
    width: size.width,
    height: size.height,
    flags: flags,
    textScale: textScale,
    brightness: brightness,
    wrap: (app) => RepositoryProvider<ExploreFeedRepository>.value(
      // A full first page, so the Explore tab draws its grid.
      value: FakeExploreFeedRepository(
        pages: {null: ExploreFeedPage(items: exploreFeedItems(30))},
      ),
      child: app,
    ),
    page: (path) => switch (path) {
      '/explore' => ExploreScreen(
        initialTab: forYou ? ExploreTab.forYou : ExploreTab.photos,
      ),
      '/explore/trending' => const ExploreTrendingScreen(),
      _ => Text('$path body'),
    },
  );
  return rig;
}

void main() {
  setUpAll(() async {
    if (_screenshots) await loadAppFonts();
  });

  group('exploreMediaTileOf', () {
    test('the first image with a thumbnail, as a photo tile', () {
      final tile = exploreMediaTileOf(_photo('5', 5, images: 2))!;
      expect(tile.postId, '5');
      expect(tile.index, 0);
      expect(tile.kind, ExploreMediaKind.photo);
    });

    test('skips reposts, posts without a thumbnail and without media', () {
      expect(
        exploreMediaTileOf(_photo('1', 1, kind: PostKind.POST_KIND_REPOST)),
        isNull,
      );
      expect(exploreMediaTileOf(_photo('2', 2, thumbs: false)), isNull);
      expect(exploreMediaTileOf(_photo('3', 3, images: 0)), isNull);
      expect(exploreMediaTileOf(pb.PostView()), isNull);
      expect(exploreMediaTileOf(_photo('4', 4))!.postId, '4');
    });
  });

  for (final MapEntry(key: name, value: size) in _sizes.entries) {
    final desktop = size.width >= 1200;
    group('$name (${size.width.toInt()} dp)', () {
      testWidgets('For you: top 3 trends, one fetch, no media call', (
        tester,
      ) async {
        final repo = _repo();
        final rig = await _open(tester, size, repo: repo, forYou: true);
        expect(find.text('Talked about today'), findsOneWidget);
        expect(find.byType(Tab), findsNothing);
        for (final i in [1, 2, 3]) {
          expect(find.text('#tag$i'), findsOneWidget);
        }
        // The page has the first three, the side column has five.
        final beside = size.width >= 1024;
        expect(find.text('#tag4'), beside ? findsOneWidget : findsNothing);
        expect(find.text('6K posts'), findsOneWidget);
        expect(find.text('Media'), findsNothing);
        // The photos come from the feed, never from a search: the trends are
        // the one call here, however often the page is built again.
        expect(_postCalls(repo), 0);
        expect(rig.trendCalls, 1);
        await rig.trends.ensureLoaded(force: true);
        await tester.pumpAndSettle();
        await tester.binding.setSurfaceSize(Size(size.width + 1, size.height));
        await tester.pumpAndSettle();
        expect(_postCalls(repo), 0);
        expect(rig.trendCalls, 2);
        await tester.binding.setSurfaceSize(null);
      });

      testWidgets('For you: a trend row is at least 48 dp tall', (
        tester,
      ) async {
        await _open(tester, size, forYou: true);
        final box = tester.getSize(
          find
              .ancestor(of: find.text('#tag1'), matching: find.byType(InkWell))
              .first,
        );
        expect(box.height, greaterThanOrEqualTo(48));
      });

      testWidgets('For you: a trend opens its results, Back returns', (
        tester,
      ) async {
        final rig = await _open(tester, size, forYou: true);
        await tester.tap(find.text('#tag2'));
        await tester.pumpAndSettle();
        expect(rig.router.state.uri.path, '/search');
        expect(rig.router.state.uri.queryParameters['q'], '#tag2');
        rig.router.pop();
        await tester.pumpAndSettle();
        expect(rig.router.state.uri.path, '/explore');
        expect(find.byType(ExploreScreen), findsOneWidget);
        expect(find.text('#tag2'), findsOneWidget);
      });

      testWidgets('the trends stand once: beside Explore, or on it', (
        tester,
      ) async {
        await _open(tester, size, forYou: true);
        final side = find.byType(AppSideColumn);
        expect(find.text('Talked about today'), findsOneWidget);
        if (desktop) {
          expect(side, findsOneWidget);
          expect(
            find.descendant(
              of: side,
              matching: find.text("Talked about today"),
            ),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: side,
              matching: find.text('People to follow'),
            ),
            findsOneWidget,
          );
        } else {
          await tester.scrollUntilVisible(
            find.text('People to follow'),
            200,
            scrollable: find
                .descendant(
                  of: find.byKey(const PageStorageKey('explore-for-you')),
                  matching: find.byType(Scrollable),
                )
                .first,
          );
        }
      });

      for (final brightness in Brightness.values) {
        testWidgets('${brightness.name}: no overflow at 1x and 2x text, '
            'on both tabs', (tester) async {
          for (final forYou in [false, true]) {
            for (final scale in [1.0, 2.0]) {
              await _open(
                tester,
                size,
                brightness: brightness,
                textScale: scale,
                forYou: forYou,
              );
              if (!forYou) {
                // The grid is on screen, not an empty page.
                expect(find.byType(ExploreFeedTile), findsWidgets);
              }
              expect(
                tester.takeException(),
                isNull,
                reason: '${forYou ? 'For you' : 'Explore'} x$scale',
              );
              await _capture(
                tester,
                'explore-${forYou ? 'for-you-' : ''}$name-${brightness.name}'
                '${scale == 2 ? '-x2' : ''}',
              );
            }
          }
        });
      }

      testWidgets('Trending page: the full list, up to 30 rows', (
        tester,
      ) async {
        final repo = _repo(trends: 35);
        final rig = await _open(
          tester,
          size,
          repo: repo,
          location: '/explore/trending',
        );
        expect(rig.router.state.uri.path, '/explore/trending');
        expect(find.text('#tag1'), findsOneWidget);
        expect(find.text('#tag4'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('#tag30'),
          300,
          scrollable: find.descendant(
            of: find.byType(ExploreTrendingScreen),
            matching: find.byType(Scrollable),
          ),
        );
        expect(find.text('#tag30'), findsOneWidget);
        expect(find.text('#tag31'), findsNothing);
        expect(rig.trendCalls, 1, reason: 'the shared list, no second call');
        await _capture(tester, 'trending-$name');
        await tester.tap(find.text('#tag30'));
        await tester.pumpAndSettle();
        expect(rig.router.state.uri.queryParameters['q'], '#tag30');
      });
    });
  }

  group('Trending page states', () {
    testWidgets('loading skeleton, then rows', (tester) async {
      final gate = Completer<void>();
      final repo = _repo()..trendsGate = gate;
      final rig = await _open(
        tester,
        _sizes['phone']!,
        repo: repo,
        location: '/explore/trending',
      );
      expect(find.bySemanticsLabel('Loading trends'), findsOneWidget);
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.text('#tag1'), findsOneWidget);
      expect(rig.trendCalls, 1);
    });

    testWidgets('failed: message and Retry', (tester) async {
      final repo = _repo()..error = Exception('boom');
      await _open(
        tester,
        _sizes['phone']!,
        repo: repo,
        location: '/explore/trending',
      );
      expect(find.text("Trends couldn't be loaded right now."), findsOneWidget);
      repo.error = null;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('#tag1'), findsOneWidget);
    });

    testWidgets('empty', (tester) async {
      final repo = _repo(trends: 0);
      await _open(
        tester,
        _sizes['phone']!,
        repo: repo,
        location: '/explore/trending',
      );
      expect(find.text('Nothing is trending yet'), findsOneWidget);
    });
  });

  group('flags and empty data', () {
    testWidgets('trends off: For you has no Trending section', (tester) async {
      await _open(
        tester,
        _sizes['phone']!,
        forYou: true,
        flags: {...kContextPaneFlags, 'media'}..remove('trends'),
      );
      expect(find.byType(ExploreTrendsSection), findsNothing);
      expect(find.text('People to follow'), findsOneWidget);
    });
  });
}
