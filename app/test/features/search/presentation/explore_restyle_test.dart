import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/features/search/presentation/widgets/explore_trends_section.dart';
import 'package:dzeroth/features/search/data/search_repository.dart';
import 'package:dzeroth/features/search/domain/explore_feed.dart';
import 'package:dzeroth/features/search/domain/explore_tab.dart';
import 'package:dzeroth/features/search/domain/explore_media.dart';
import 'package:dzeroth/features/search/presentation/bloc/explore_media_cubit.dart';
import 'package:dzeroth/features/search/presentation/bloc/explore_media_state.dart';
import 'package:dzeroth/features/search/presentation/explore_media_screen.dart';
import 'package:dzeroth/features/search/presentation/explore_screen.dart';
import 'package:dzeroth/features/search/presentation/explore_trending_screen.dart';
import 'package:dzeroth/features/search/presentation/widgets/explore_feed_tile.dart';
import 'package:dzeroth/features/search/presentation/widgets/explore_media_tile.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pbenum.dart';
import 'package:dzeroth/shared/widgets/primitives/app_side_column.dart';
import 'package:fixnum/fixnum.dart' show Int64;
import 'package:flutter_bloc/flutter_bloc.dart' show RepositoryProvider;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

import '../../../support/app_fonts.dart';
import '../../../support/context_pane_rig.dart';
import '../../../support/explore_feed_fixtures.dart';
import '../../../support/failing_image_cache.dart';
import '../../../support/fake_explore_feed_repository.dart';
import '../../../support/fake_search_repository.dart';
import '../../../support/search_field_rig.dart';

// Explore at three widths, light and dark: the For you tab (Trending's top
// rows, People to follow), the Explore tab's feed grid, and the standalone
// Trending (the full list) and Media (a grid of the top trends' photos) pages.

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
        initialTab: forYou ? ExploreTab.forYou : null,
      ),
      '/explore/trending' => const ExploreTrendingScreen(),
      '/explore/media' => ExploreMediaScreen(
        cubit: rig.router.state.extra is ExploreMediaCubit
            ? rig.router.state.extra as ExploreMediaCubit
            : null,
      ),
      _ => Text('$path body'),
    },
  );
  return rig;
}

void main() {
  setUpAll(() async {
    if (_screenshots) await loadAppFonts();
  });

  group('mergeMediaTiles', () {
    test('newest first, one tile per post id, first image with a thumb', () {
      final tiles = mergeMediaTiles([
        [_photo('10', 10), _photo('dup', 30)],
        [_photo('20', 20), _photo('dup', 30)],
        [_photo('5', 5, images: 2)],
      ]);
      expect([for (final t in tiles) t.postId], ['dup', '20', '10', '5']);
    });

    test('skips reposts, posts without a thumbnail and without media', () {
      final tiles = mergeMediaTiles([
        [
          _photo('1', 1, kind: PostKind.POST_KIND_REPOST),
          _photo('2', 2, thumbs: false),
          _photo('3', 3, images: 0),
          pb.PostView(),
          _photo('4', 4),
        ],
      ]);
      expect([for (final t in tiles) t.postId], ['4']);
      expect(tiles.single.index, 0);
      expect(tiles.single.kind, ExploreMediaKind.photo);
    });

    test('equal times: the larger post id first', () {
      final tiles = mergeMediaTiles([
        [_photo('1', 5), _photo('2', 5)],
      ]);
      expect([for (final t in tiles) t.postId], ['2', '1']);
    });
  });

  group('ExploreMediaCubit', () {
    blocTest<ExploreMediaCubit, ExploreMediaState>(
      'start asks each of the top 3 tags once, MEDIA tab, and never again',
      build: () => ExploreMediaCubit(repository: _repo()),
      act: (c) async {
        await c.start(['tag1', 'tag2', 'tag3', 'tag4']);
        await c.start(['tag1', 'tag2', 'tag3']);
      },
      verify: (c) {
        expect(
          [for (final t in c.state.tiles) t.postId],
          ['dup', '20', '10', '5'],
        );
      },
      expect: () => [
        const ExploreMediaState(status: ExploreMediaStatus.loading),
        isA<ExploreMediaState>().having(
          (s) => s.status,
          'status',
          ExploreMediaStatus.ready,
        ),
      ],
    );

    test('asks exactly #tag1..3 on the media tab', () async {
      final repo = _repo();
      final cubit = ExploreMediaCubit(repository: repo);
      await cubit.start(['tag1', 'tag2', 'tag3', 'tag4']);
      expect(repo.calls, [
        'posts:#tag1:SEARCH_TAB_MEDIA',
        'posts:#tag2:SEARCH_TAB_MEDIA',
        'posts:#tag3:SEARCH_TAB_MEDIA',
      ]);
      await cubit.close();
    });

    test('empty tags: nothing asked, and a later start still works', () async {
      final repo = _repo();
      final cubit = ExploreMediaCubit(repository: repo);
      await cubit.start([]);
      expect(repo.calls, isEmpty);
      await cubit.start(['tag1']);
      expect(_postCalls(repo), 1);
      await cubit.close();
    });

    test('every first page failing: failed, nothing kept', () async {
      final repo = _repo()..error = const SearchRateLimitedException();
      final cubit = ExploreMediaCubit(repository: repo);
      await cubit.start(['tag1', 'tag2']);
      expect(cubit.state.status, ExploreMediaStatus.failed);
      expect(cubit.state.tiles, isEmpty);
      await cubit.close();
    });

    test('FEATURE_DISABLED: unavailable', () async {
      final repo = _repo()..error = const SearchUnavailableException('media');
      final cubit = ExploreMediaCubit(repository: repo);
      await cubit.start(['tag1']);
      expect(cubit.state.status, ExploreMediaStatus.unavailable);
      await cubit.close();
    });

    test(
      'loadMore follows tokens past empty pages, within the bound',
      () async {
        final repo = FakeSearchRepository();
        var served = 0;
        repo.postsHandler = (q, tab, token) {
          if (token == null) {
            return SearchPostsPage(
              posts: [_photo('first-$q', 100)],
              nextPageToken: 't0',
            );
          }
          served++;
          // Empty pages with a token, forever.
          return SearchPostsPage(nextPageToken: 't$served');
        };
        final cubit = ExploreMediaCubit(repository: repo);
        await cubit.start(['a', 'b', 'c']);
        expect(repo.calls, hasLength(3));
        await cubit.loadMore();
        // One loadMore: at most two rounds over the three tags.
        expect(repo.calls.length - 3, kExploreMediaMaxCallsPerMore);
        expect(cubit.state.hasMore, isTrue);
        expect(cubit.state.loadingMore, isFalse);
        expect(cubit.state.tiles, hasLength(3));
        await cubit.close();
      },
    );

    test(
      'loadMore merges new pages, drops duplicates and ends on no token',
      () async {
        final repo = FakeSearchRepository();
        repo.postsHandler = (q, tab, token) => token == null
            ? SearchPostsPage(
                posts: [_photo('a', 50)],
                nextPageToken: q == '#x' ? 'more' : null,
              )
            : SearchPostsPage(posts: [_photo('a', 50), _photo('b', 60)]);
        final cubit = ExploreMediaCubit(repository: repo);
        await cubit.start(['x', 'y']);
        expect(cubit.state.hasMore, isTrue);
        await cubit.loadMore();
        expect([for (final t in cubit.state.tiles) t.postId], ['b', 'a']);
        expect(cubit.state.hasMore, isFalse);
        final before = repo.calls.length;
        await cubit.loadMore();
        expect(repo.calls.length, before);
        await cubit.close();
      },
    );

    test(
      'a failed page keeps the tiles and halts paging until retryMore',
      () async {
        final repo = FakeSearchRepository();
        var fail = false;
        repo.postsHandler = (q, tab, token) {
          if (token != null && fail) throw const SearchRateLimitedException();
          return token == null
              ? SearchPostsPage(posts: [_photo('a', 1)], nextPageToken: 'n')
              : SearchPostsPage(posts: [_photo('b', 2)]);
        };
        final cubit = ExploreMediaCubit(repository: repo);
        await cubit.start(['x']);
        fail = true;
        await cubit.loadMore();
        expect(cubit.state.pagingFailed, isTrue);
        expect(cubit.state.tiles, hasLength(1));
        final calls = repo.calls.length;
        await cubit.loadMore();
        expect(repo.calls.length, calls, reason: 'halted until retryMore');
        fail = false;
        await cubit.retryMore();
        expect(cubit.state.tiles, hasLength(2));
        await cubit.close();
      },
    );
  });

  for (final MapEntry(key: name, value: size) in _sizes.entries) {
    final desktop = size.width >= 1200;
    group('$name (${size.width.toInt()} dp)', () {
      testWidgets('For you: top 4 trends, one fetch, no media call', (
        tester,
      ) async {
        final repo = _repo();
        final rig = await _open(tester, size, repo: repo, forYou: true);
        expect(find.text('Trending'), findsOneWidget);
        expect(find.byType(Tab), findsNothing);
        for (final i in [1, 2, 3, 4]) {
          expect(find.text('#tag$i'), findsOneWidget);
        }
        expect(find.text('#tag5'), findsNothing);
        expect(find.text('6,000 posts'), findsOneWidget);
        expect(find.text('Media'), findsNothing);
        expect(find.byType(ExploreMediaTileView), findsNothing);
        // For you never asks for photos: the trends list is its one call, and
        // a rebuild or a refreshed list adds none for media.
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

      testWidgets('side column: no What\'s happening beside Explore', (
        tester,
      ) async {
        await _open(tester, size, forYou: true);
        final side = find.byType(AppSideColumn);
        if (desktop) {
          expect(side, findsOneWidget);
          expect(
            find.descendant(
              of: side,
              matching: find.text("Talked about today"),
            ),
            findsNothing,
          );
          expect(
            find.descendant(of: side, matching: find.text('You might like')),
            findsOneWidget,
          );
        } else {
          expect(find.text('People to follow'), findsOneWidget);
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

      testWidgets('Media page: the top trends\' photos, a tap opens one', (
        tester,
      ) async {
        final repo = _repo();
        final rig = await _open(
          tester,
          size,
          repo: repo,
          location: '/explore/media',
        );
        expect(rig.router.state.uri.path, '/explore/media');
        expect(find.text('Media'), findsOneWidget);
        expect(find.byType(ExploreMediaTileView), findsNWidgets(4));
        final tile = tester.getSize(find.byType(ExploreMediaTileView).first);
        expect(tile.width, greaterThanOrEqualTo(48));
        expect(tile.height, greaterThanOrEqualTo(48));
        expect(_postCalls(repo), 3, reason: 'its own fetch: #tag1..3');
        await _capture(tester, 'media-$name');
        await tester.tap(find.byKey(const ValueKey('explore-media-20')));
        await tester.pumpAndSettle();
        expect(rig.router.state.uri.path, '/post/20/photo/1');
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

  group('Media page', () {
    testWidgets('opened by link: makes its own fetch and pages on scroll', (
      tester,
    ) async {
      final repo = FakeSearchRepository()
        ..trendsResult = TrendsResult(
          trends: [searchTrend('tag1', 10, 1)],
          computedAt: DateTime.now(),
        )
        ..postsHandler = (q, tab, token) => token == null
            ? SearchPostsPage(
                posts: [for (var i = 0; i < 12; i++) _photo('a$i', 100 + i)],
                nextPageToken: 'n1',
              )
            : SearchPostsPage(posts: [_photo('late', 1)]);
      await _open(
        tester,
        _sizes['phone']!,
        repo: repo,
        location: '/explore/media',
      );
      expect(repo.calls, contains('posts:#tag1:SEARCH_TAB_MEDIA'));
      await tester.dragUntilVisible(
        find.byKey(const ValueKey('explore-media-late')),
        find.descendant(
          of: find.byType(ExploreMediaScreen),
          matching: find.byType(Scrollable),
        ),
        const Offset(0, -300),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('explore-media-late')), findsOneWidget);
      expect(repo.postsPageTokens, [null, 'n1']);
    });

    testWidgets('empty and failed', (tester) async {
      final repo = FakeSearchRepository()
        ..trendsResult = TrendsResult(
          trends: [searchTrend('tag1', 10, 1)],
          computedAt: DateTime.now(),
        )
        ..postsResult = const SearchPostsPage();
      await _open(
        tester,
        _sizes['phone']!,
        repo: repo,
        location: '/explore/media',
      );
      expect(find.text('No photos yet'), findsOneWidget);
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
