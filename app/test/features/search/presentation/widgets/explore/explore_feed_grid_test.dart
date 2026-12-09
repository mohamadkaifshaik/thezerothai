import 'dart:async';

import 'package:dzeroth/core/widgets/shell/explore_retap_signal.dart';
import 'package:dzeroth/features/search/data/search_repository.dart';
import 'package:dzeroth/features/search/domain/explore_feed.dart';
import 'package:dzeroth/features/search/presentation/bloc/explore_feed_cubit.dart';
import 'package:dzeroth/features/search/presentation/bloc/trending_paged_cubit.dart';
import 'package:dzeroth/features/search/presentation/widgets/explore/explore_feed_grid.dart';
import 'package:dzeroth/features/search/presentation/widgets/explore/explore_feed_tile.dart';
import 'package:dzeroth/features/search/presentation/widgets/explore/explore_media_grid_skeleton.dart';
import 'package:dzeroth/features/search/presentation/widgets/trends/trending_section_views.dart';
import 'package:dzeroth/features/settings/presentation/bloc/data_usage_cubit.dart';
import 'package:dzeroth/shared/widgets/post/media/feed_autoplay.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../../../../support/fixtures/explore_feed_fixtures.dart';
import '../../../../../support/fakes/fake_explore_feed_repository.dart';
import '../../../../../support/fakes/fake_network_type_service.dart';
import '../../../../../support/fakes/fake_video_controller.dart';
import '../../../../../support/rigs/theme_harness.dart';

class _Store implements DataUsageStore {
  _Store(this.values);

  final Map<String, String> values;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;
}

void main() {
  late FakeExploreFeedRepository repo;
  late ExploreFeedCubit cubit;
  late ScrollController scroll;
  late ExploreRetapSignal retap;
  late List<int> opened;

  setUp(() {
    repo = FakeExploreFeedRepository();
    cubit = ExploreFeedCubit(repository: repo);
    scroll = ScrollController();
    retap = ExploreRetapSignal();
    opened = [];
  });

  tearDown(() async {
    await cubit.close();
    scroll.dispose();
    retap.dispose();
  });

  Future<void> pumpGrid(
    WidgetTester tester, {
    Size size = const Size(360, 800),
    bool active = true,
    bool disableAnimations = false,
    Widget Function(Widget grid)? wrap,
  }) async {
    final Widget grid = CustomScrollView(
      controller: scroll,
      slivers: [
        ExploreFeedBody(
          cubit: cubit,
          onOpenEntry: opened.add,
          active: active,
          retapSignal: retap,
        ),
      ],
    );
    await pumpThemed(
      tester,
      wrap?.call(grid) ?? grid,
      size: size,
      useScaffold: false,
      disableAnimations: disableAnimations,
    );
  }

  Finder tiles() => find.byType(ExploreFeedTile);

  /// The first page holds [count] posts; [token] is the next page's token.
  void firstPage(int count, {String? token}) {
    repo.pages[null] = ExploreFeedPage(
      items: exploreFeedItems(count),
      nextPageToken: token,
    );
  }

  group('states', () {
    testWidgets('shows the skeleton while the first page loads', (
      tester,
    ) async {
      final gate = Completer<ExploreFeedPage>();
      repo.handler = (_) => gate.future;
      await pumpGrid(tester);
      unawaited(cubit.start());
      await tester.pump();
      expect(find.byType(ExploreMediaGridSkeleton), findsOneWidget);
      expect(tiles(), findsNothing);
      gate.complete(const ExploreFeedPage());
      await tester.pumpAndSettle();
      expect(find.byType(ExploreMediaGridSkeleton), findsNothing);
    });

    testWidgets('every source switched off shows the empty view', (
      tester,
    ) async {
      repo.error = const SearchUnavailableException();
      await pumpGrid(tester);
      await cubit.start();
      await tester.pumpAndSettle();
      expect(cubit.state.status, PagedStatus.unavailable);
      expect(tiles(), findsNothing);
      expect(find.byType(ExploreMediaGridSkeleton), findsNothing);
      expect(find.byType(TrendingFailureView), findsNothing);
      expect(find.byType(TrendingEmptyView), findsOneWidget);
      expect(find.text('No photos yet'), findsOneWidget);
      // Nothing to retry: the feed is off, not failed.
      expect(find.text('Retry'), findsNothing);
    });

    testWidgets('a failed first page shows Retry, which asks again', (
      tester,
    ) async {
      repo.errorOnCall[0] = Exception('boom');
      firstPage(3);
      await pumpGrid(tester);
      await cubit.start();
      await tester.pumpAndSettle();
      expect(find.byType(TrendingFailureView), findsOneWidget);
      expect(tiles(), findsNothing);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(repo.calls, 2);
      expect(find.byType(TrendingFailureView), findsNothing);
      expect(tiles(), findsNWidgets(3));
    });

    testWidgets('a ready, empty feed shows the empty view', (tester) async {
      await pumpGrid(tester);
      await cubit.start();
      await tester.pumpAndSettle();
      expect(find.byType(TrendingEmptyView), findsOneWidget);
      expect(find.text('No photos yet'), findsOneWidget);
      expect(tiles(), findsNothing);
    });

    testWidgets(
      'a failed later page shows the footer, whose Retry asks again',
      (tester) async {
        firstPage(12, token: 't2');
        repo.errorOnCall[1] = Exception('boom');
        await pumpGrid(tester);
        await cubit.start();
        await tester.pumpAndSettle();
        expect(find.byType(TrendingFooter), findsOneWidget);
        expect(find.text("More photos couldn't be loaded."), findsOneWidget);
        expect(tiles(), findsNWidgets(12));
        final before = repo.calls;
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(repo.calls, before + 1);
        expect(find.text("More photos couldn't be loaded."), findsNothing);
      },
    );
  });

  group('layout', () {
    testWidgets('12 entries sit in 3 columns, 2 dp apart, edge to edge', (
      tester,
    ) async {
      firstPage(12);
      await pumpGrid(tester);
      await cubit.start();
      await tester.pumpAndSettle();
      expect(tiles(), findsNWidgets(12));
      final rects = [
        for (var i = 0; i < 12; i++) tester.getRect(tiles().at(i)),
      ];
      final width = (360 - 2 * 2) / 3;
      expect(rects[0].left, 0);
      expect(rects[2].right, closeTo(360, 0.01));
      for (final r in rects) {
        expect(r.width, closeTo(width, 0.01));
        expect(r.width / r.height, closeTo(3 / 4, 0.001));
      }
      // The columns, then the rows.
      expect(rects[1].left - rects[0].right, closeTo(2, 0.01));
      expect(rects[2].left - rects[1].right, closeTo(2, 0.01));
      expect(rects[3].left, rects[0].left);
      expect(rects[3].top - rects[0].bottom, closeTo(2, 0.01));
      expect(rects[1].top, rects[0].top);
      expect(rects[11].top - rects[8].bottom, closeTo(2, 0.01));
    });

    testWidgets('tapping a tile opens its index in the feed', (tester) async {
      firstPage(12);
      await pumpGrid(tester);
      await cubit.start();
      await tester.pumpAndSettle();
      await tester.tap(tiles().at(4));
      expect(opened, [4]);
    });
  });

  group('paging', () {
    testWidgets('reaching the last 6 items asks for more, once', (
      tester,
    ) async {
      firstPage(30, token: 't2');
      repo.pages['t2'] = ExploreFeedPage(items: exploreFeedItems(12, from: 31));
      await pumpGrid(tester, size: const Size(360, 400));
      await cubit.start();
      await tester.pumpAndSettle();
      // Far from the end: nothing asked beyond the first page.
      expect(repo.calls, 1);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -1500));
      await tester.pumpAndSettle();
      expect(repo.tokens, [null, 't2']);
      expect(cubit.state.entries.length, 42);
    });

    testWidgets('hiding every loaded tile while a page remains asks for it', (
      tester,
    ) async {
      firstPage(30, token: 't2');
      repo.pages['t2'] = ExploreFeedPage(items: exploreFeedItems(5, from: 31));
      await pumpGrid(tester, size: const Size(360, 400));
      await cubit.start();
      await tester.pumpAndSettle();
      // Far from the end: nothing asked beyond the first page.
      expect(repo.tokens, [null]);
      for (final e in List.of(cubit.state.entries)) {
        cubit.hide(e.tile.postId);
      }
      await tester.pumpAndSettle();
      expect(repo.tokens, [null, 't2']);
      expect(tiles(), findsNWidgets(5));
      expect(find.byType(ExploreMediaGridSkeleton), findsNothing);
      expect(find.byType(TrendingEmptyView), findsNothing);
    });

    testWidgets('a short list asks for more by itself', (tester) async {
      firstPage(4, token: 't2');
      repo.pages['t2'] = ExploreFeedPage(items: exploreFeedItems(4, from: 5));
      await pumpGrid(tester);
      await cubit.start();
      await tester.pumpAndSettle();
      expect(repo.tokens, [null, 't2']);
    });
  });

  group('an expired token restarts the feed', () {
    testWidgets('the grid and the header above it jump back to the top', (
      tester,
    ) async {
      final outer = ScrollController();
      addTearDown(outer.dispose);
      firstPage(60, token: 't2');
      repo.errorOnCall[1] = const SearchInvalidQueryException(
        field: 'page_token',
      );
      await pumpThemed(
        tester,
        NestedScrollView(
          controller: outer,
          headerSliverBuilder: (context, _) => const [
            SliverToBoxAdapter(child: SizedBox(height: 200)),
          ],
          body: CustomScrollView(
            slivers: [
              ExploreFeedBody(
                cubit: cubit,
                onOpenEntry: opened.add,
                outerController: outer,
              ),
            ],
          ),
        ),
        size: const Size(360, 600),
        useScaffold: false,
      );
      await cubit.start();
      await tester.pumpAndSettle();
      ScrollPosition inner() => tester
          .state<ScrollableState>(
            find
                .descendant(
                  of: find.byType(CustomScrollView),
                  matching: find.byType(Scrollable),
                )
                .first,
          )
          .position;

      // Near the end: the next page is asked, its token has expired, and
      // the cubit starts again from page one.
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -3000));
      await tester.pumpAndSettle();
      expect(repo.tokens.take(3), [null, 't2', null]);
      expect(cubit.state.resetSerial, 1);

      expect(outer.offset, 0);
      expect(inner().pixels, 0);
    });
  });

  testWidgets('a restart while the grid is hidden waits until it is shown '
      'before jumping', (tester) async {
    final active = ValueNotifier(true);
    addTearDown(active.dispose);
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    firstPage(60, token: 't2');
    repo.errorOnCall[1] = const SearchInvalidQueryException(
      field: 'page_token',
    );
    await pumpThemed(
      tester,
      ValueListenableBuilder<bool>(
        valueListenable: active,
        builder: (context, shown, _) => CustomScrollView(
          controller: scroll,
          slivers: [
            ExploreFeedBody(
              cubit: cubit,
              onOpenEntry: opened.add,
              active: shown,
            ),
          ],
        ),
      ),
      size: const Size(360, 600),
    );
    await cubit.start();
    await tester.pumpAndSettle();
    scroll.jumpTo(900);
    await tester.pumpAndSettle();

    active.value = false;
    await tester.pumpAndSettle();
    // A page asked just before the tab was left comes back expired.
    await cubit.loadMore();
    await tester.pumpAndSettle();
    expect(cubit.state.resetSerial, 1);
    expect(scroll.offset, 900);

    active.value = true;
    await tester.pumpAndSettle();
    expect(scroll.offset, 0);
  });

  group('re-tapping Explore', () {
    testWidgets('scrolled down, it animates back to the top', (tester) async {
      firstPage(60);
      await pumpGrid(tester, size: const Size(360, 400));
      await cubit.start();
      await tester.pumpAndSettle();
      scroll.jumpTo(900);
      await tester.pumpAndSettle();
      expect(scroll.offset, 900);
      retap.retap();
      await tester.pump();
      // Animating, not jumping.
      expect(scroll.offset, greaterThan(0));
      await tester.pumpAndSettle();
      expect(scroll.offset, 0);
      expect(repo.calls, 1);
    });

    testWidgets('with reduced motion it jumps to the top', (tester) async {
      firstPage(60);
      await pumpGrid(
        tester,
        size: const Size(360, 400),
        disableAnimations: true,
      );
      await cubit.start();
      await tester.pumpAndSettle();
      scroll.jumpTo(900);
      await tester.pumpAndSettle();
      retap.retap();
      await tester.pump();
      expect(scroll.offset, 0);
      expect(repo.calls, 1);
    });

    testWidgets('already at the top, it refreshes the feed', (tester) async {
      firstPage(12);
      await pumpGrid(tester);
      await cubit.start();
      await tester.pumpAndSettle();
      expect(repo.calls, 1);
      retap.retap();
      await tester.pumpAndSettle();
      expect(repo.calls, 2);
      expect(repo.tokens.last, isNull);
    });

    testWidgets('an inactive grid ignores it', (tester) async {
      firstPage(60);
      await pumpGrid(tester, size: const Size(360, 400), active: false);
      await cubit.start();
      await tester.pumpAndSettle();
      scroll.jumpTo(900);
      await tester.pumpAndSettle();
      retap.retap();
      await tester.pumpAndSettle();
      expect(scroll.offset, 900);
      scroll.jumpTo(0);
      await tester.pumpAndSettle();
      retap.retap();
      await tester.pumpAndSettle();
      expect(repo.calls, 1);
    });

    testWidgets('it stops listening once removed', (tester) async {
      firstPage(12);
      await pumpGrid(tester);
      await cubit.start();
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
      retap.retap();
      await tester.pumpAndSettle();
      expect(repo.calls, 1);
    });
  });

  group('video autoplay', () {
    late List<FakeVideoController> players;

    setUp(() => players = []);

    /// The grid of [count] video posts under the app's autoplay, with the
    /// Data usage settings read. [video]: which posts are videos (the others
    /// photos); all by default.
    Future<void> pumpVideos(
      WidgetTester tester,
      int count, {
      bool Function(int n)? video,
    }) async {
      repo.pages[null] = ExploreFeedPage(
        items: [
          for (var n = 1; n <= count; n++)
            ExploreFeedItem(
              post: exploreMediaPost(
                n,
                contentType: (video?.call(n) ?? true)
                    ? 'video/mp4'
                    : 'image/webp',
              ),
              source: ExploreFeedSource.recommended,
            ),
        ],
      );
      final network = FakeNetworkTypeService();
      final usage = DataUsageCubit(_Store({}), network);
      addTearDown(() async {
        await usage.close();
        network.dispose();
      });
      await usage.load();
      await pumpGrid(
        tester,
        wrap: (grid) => FeedAutoplayScope(
          createController: (url) {
            final player = FakeVideoController(url);
            players.add(player);
            return player;
          },
          child: BlocProvider<DataUsageCubit>.value(value: usage, child: grid),
        ),
      );
      await cubit.start();
      await tester.pumpAndSettle();
    }

    Iterable<FakeVideoController> playing() =>
        players.where((player) => !player.disposed && player.value.isPlaying);

    Rect tileOf(WidgetTester tester, FakeVideoController player) {
      // https://m.test/<n>.webp is post n, tile n - 1.
      final n = int.parse(player.dataSource.split('/').last.split('.').first);
      return tester.getRect(tiles().at(n - 1));
    }

    testWidgets('two clips play, apart, and one more loads ahead', (
      tester,
    ) async {
      await pumpVideos(tester, 30);
      final now = playing().toList();
      expect(now, hasLength(2));
      for (final player in now) {
        expect(player.value.volume, 0);
        expect(player.value.isLooping, isTrue);
      }
      expect(
        tileOf(
          tester,
          now[0],
        ).inflate(8).overlaps(tileOf(tester, now[1]).inflate(8)),
        isFalse,
        reason: 'the two playing tiles must not touch',
      );
      final live = players.where((player) => !player.disposed).toList();
      expect(live, hasLength(3));
      expect(
        live.where((p) => p.value.isInitialized && !p.value.isPlaying),
        hasLength(1),
      );
      expect(find.byType(VideoPlayer), findsNWidgets(3));
    });

    testWidgets('scrolling down hands the slots on and lets the clips that '
        'left go', (tester) async {
      await pumpVideos(tester, 60);
      final first = playing().toList();
      scroll.jumpTo(1600);
      await tester.pumpAndSettle();
      for (final player in first) {
        expect(player.disposed, isTrue);
      }
      expect(playing(), hasLength(2));
      expect(players.where((player) => !player.disposed), hasLength(3));
    });

    testWidgets('a post hidden above a playing clip leaves its player '
        'playing, not made again', (tester) async {
      // Post 5 (the second row) is the one video.
      await pumpVideos(tester, 12, video: (n) => n == 5);
      final player = players.single;
      expect(player.value.isPlaying, isTrue);

      // Not interested in post 1: every tile after it moves back one.
      cubit.hide(cubit.state.entries.first.tile.postId);
      await tester.pumpAndSettle();
      expect(tiles(), findsNWidgets(11));
      expect(players, [player]);
      expect(player.disposed, isFalse);
      expect(player.value.isPlaying, isTrue);
    });

    testWidgets('grid clips stay muted whatever the feed sound is', (
      tester,
    ) async {
      await pumpVideos(tester, 60);
      final autoplay = FeedAutoplayScope.maybeOf(
        tester.element(tiles().first),
      )!;
      // The viewer unmuted a feed clip: new grid clips still have no sound.
      autoplay.muted.value = false;
      scroll.jumpTo(1600);
      await tester.pumpAndSettle();
      expect(playing(), hasLength(2));
      for (final player in playing()) {
        expect(player.value.volume, 0);
      }
      // Nor does a later change reach the playing ones.
      autoplay.muted.value = true;
      autoplay.muted.value = false;
      await tester.pumpAndSettle();
      for (final player in playing()) {
        expect(player.value.volume, 0);
      }
      expect(autoplay.muted.value, isFalse);
    });

    testWidgets('a route over the grid stops its clips, and removing the '
        'grid leaves no player alive', (tester) async {
      await pumpVideos(tester, 30);
      expect(playing(), hasLength(2));
      unawaited(
        tester
            .state<NavigatorState>(find.byType(Navigator))
            .push(MaterialPageRoute<void>(builder: (_) => const Text('over'))),
      );
      await tester.pumpAndSettle();
      expect(playing(), isEmpty);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      expect(players.where((player) => !player.disposed), isEmpty);
    });
  });
}
