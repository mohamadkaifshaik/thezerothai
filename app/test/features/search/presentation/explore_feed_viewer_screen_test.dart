import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/share/native_share.dart';
import 'package:dzeroth/core/share/share_links.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/engagement/data/engagement_repository.dart';
import 'package:dzeroth/features/engagement/presentation/bloc/engagement_cubit.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/features/posts/presentation/post_video_viewer.dart';
import 'package:dzeroth/features/search/domain/explore_feed.dart';
import 'package:dzeroth/features/search/presentation/bloc/explore_feed_cubit.dart';
import 'package:dzeroth/features/search/presentation/explore_feed_viewer_screen.dart';
import 'package:dzeroth/features/search/presentation/widgets/explore_feed_grid.dart';
import 'package:dzeroth/features/search/presentation/widgets/explore_feed_tile.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/user/follow_button.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../../support/explore_feed_fixtures.dart';
import '../../../support/fake_explore_feed_repository.dart';
import '../../../support/fake_video_controller.dart';

class _MockEngagementRepository extends Mock implements EngagementRepository {}

class _MockOnboarding extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

class _MockPosts extends Mock implements PostsRepository {}

class _MockGraph extends Mock implements GraphRepository {}

class _FakeNativeShare implements NativeShare {
  @override
  bool get isAvailable => false;

  @override
  Future<NativeShareStatus> shareUrl(String url, {Rect? anchor}) async =>
      NativeShareStatus.completed;
}

/// Post [n] of the feed, by "Author n".
pb.PostView _post(
  int n, {
  String contentType = 'image/webp',
  int videoLabels = 0,
  String text = '',
  String? authorId,
}) {
  final view = exploreMediaPost(
    n,
    contentType: contentType,
    videoLabels: videoLabels,
    displayName: 'Author $n',
    handle: 'a$n',
  );
  view.post.text = text;
  if (authorId != null) view.post.author.userId = authorId;
  return view;
}

List<ExploreFeedItem> _items(
  int count, {
  int from = 1,
  ExploreFeedSource source = ExploreFeedSource.recommended,
}) => [
  for (var n = from; n < from + count; n++)
    ExploreFeedItem(post: _post(n), source: source),
];

void main() {
  late FakeExploreFeedRepository feed;
  late ExploreFeedCubit cubit;
  late EngagementCubit engagement;
  late _MockOnboarding onboarding;
  late _MockPosts posts;
  late _MockGraph graphRepo;
  late ScrollController scroll;
  late List<MethodCall> platformCalls;
  late GoRouter router;

  setUp(() {
    feed = FakeExploreFeedRepository();
    cubit = ExploreFeedCubit(repository: feed);
    engagement = EngagementCubit(repository: _MockEngagementRepository());
    onboarding = _MockOnboarding();
    posts = _MockPosts();
    when(() => posts.subFeatureEnabled(any())).thenReturn(true);
    when(() => posts.removedPosts).thenAnswer((_) => const Stream.empty());
    graphRepo = _MockGraph();
    when(() => graphRepo.relationshipChanges)
        .thenAnswer((_) => const Stream.empty());
    when(
      () => graphRepo.cached(any()),
    ).thenAnswer((i) => graph.Relationship(userId: i.positionalArguments[0]));
    scroll = ScrollController();
    platformCalls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          platformCalls.add(call);
          return null;
        });
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    await cubit.close();
    await engagement.close();
    scroll.dispose();
  });

  /// The app: the grid (or a plain page) at `/`, the viewer at its path, the
  /// post and profile pages, under the providers the real app has.
  Future<void> pumpApp(
    WidgetTester tester, {
    required List<ExploreFeedItem> items,
    String? token,
    bool grid = false,
    Set<String> features = const {},
    Size size = const Size(360, 800),
    double textScale = 1.0,
    int? openAt,
  }) async {
    feed.pages[null] = ExploreFeedPage(items: items, nextPageToken: token);
    whenListen(
      onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(
        status: OnboardingStatus.ready,
        profile: identity.Profile(userId: 'me', handle: 'me'),
        enabledFeatures: features,
      ),
    );
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => Scaffold(
            body: grid
                ? CustomScrollView(
                    controller: scroll,
                    slivers: [
                      ExploreFeedBody(
                        cubit: cubit,
                        onOpenEntry: (i) => context.push(
                          AppRouter.exploreViewerPath,
                          extra: ExploreFeedViewerArgs(
                            cubit: cubit,
                            initialIndex: i,
                          ),
                        ),
                      ),
                    ],
                  )
                : const Text('home page'),
          ),
        ),
        GoRoute(
          path: AppRouter.exploreViewerPath,
          builder: (context, state) => ExploreFeedViewerScreen(
            args: state.extra! as ExploreFeedViewerArgs,
            createVideoController: (url) => FakeVideoController(Uri.parse(url)),
          ),
        ),
        GoRoute(
          path: '/post/:id',
          builder: (context, state) =>
              Scaffold(body: Text('post page ${state.pathParameters['id']}')),
        ),
        GoRoute(
          path: '/u/:id',
          builder: (context, state) =>
              const Scaffold(body: Text('profile page')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ShareLinksScope(
        links: ShareLinks(
          origin: 'https://dzeroth.com',
          nativeShare: _FakeNativeShare(),
        ),
        child: MultiRepositoryProvider(
          providers: [
            RepositoryProvider<PostsRepository>.value(value: posts),
            RepositoryProvider<GraphRepository>.value(value: graphRepo),
          ],
          child: MultiBlocProvider(
            providers: [
              BlocProvider<OnboardingBloc>.value(value: onboarding),
              BlocProvider<EngagementCubit>.value(value: engagement),
            ],
            child: MaterialApp.router(
              routerConfig: router,
              theme: buildAppTheme(brightness: Brightness.light),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(textScale)),
                child: child!,
              ),
            ),
          ),
        ),
      ),
    );
    await cubit.start();
    await tester.pumpAndSettle();
    if (openAt != null) {
      unawaited(
        router.push(
          AppRouter.exploreViewerPath,
          extra: ExploreFeedViewerArgs(cubit: cubit, initialIndex: openAt),
        ),
      );
      await tester.pumpAndSettle();
    }
  }

  Finder pages() => find.byKey(const ValueKey('explore-viewer-pages'));
  Finder source() => find.byKey(const ValueKey('explore-viewer-source'));

  Future<void> swipeUp(WidgetTester tester) async {
    await tester.fling(pages(), const Offset(0, -500), 1500);
    await tester.pumpAndSettle();
  }

  Future<void> swipeDown(WidgetTester tester) async {
    await tester.fling(pages(), const Offset(0, 500), 1500);
    await tester.pumpAndSettle();
  }

  /// A video post of [count] clips.
  pb.PostView videoPost(int n, {int count = 1}) {
    final view = _post(n, contentType: 'video/mp4');
    for (var i = 1; i < count; i++) {
      view.post.media.add(
        common.MediaRef(
          url: 'https://m.test/$n-$i.mp4',
          thumbUrl: 'https://m.test/$n-$i-t.webp',
          contentType: 'video/mp4',
        ),
      );
    }
    return view;
  }

  bool immersiveIssued() => platformCalls.any(
    (c) =>
        c.method == 'SystemChrome.setEnabledSystemUIMode' &&
        c.arguments == 'SystemUiMode.immersiveSticky',
  );

  group('paging', () {
    testWidgets('opens at the initial index', (tester) async {
      await pumpApp(tester, items: _items(5), openAt: 2);
      expect(find.byType(ExploreFeedViewerScreen), findsOneWidget);
      expect(find.text('Author 3'), findsOneWidget);
      expect(find.text('Author 1'), findsNothing);
      expect(find.text('Explore'), findsOneWidget);
    });

    testWidgets('swiping up shows the next entry', (tester) async {
      await pumpApp(tester, items: _items(5), openAt: 1);
      expect(find.text('Author 2'), findsOneWidget);
      await swipeUp(tester);
      expect(find.text('Author 3'), findsOneWidget);
      expect(find.text('Author 2'), findsNothing);
    });

    testWidgets('3 pages from the end it asks for more, once', (tester) async {
      feed.pages['t2'] = ExploreFeedPage(items: _items(4, from: 9));
      await pumpApp(tester, items: _items(8), token: 't2', openAt: 0);
      expect(feed.calls, 1);
      for (var i = 1; i <= 4; i++) {
        await swipeUp(tester);
      }
      expect(find.text('Author 5'), findsOneWidget);
      expect(feed.calls, 1, reason: 'index 4 of 8 is 4 from the end');
      await swipeUp(tester);
      expect(find.text('Author 6'), findsOneWidget);
      expect(feed.calls, 2);
      expect(feed.tokens.last, 't2');
      await swipeUp(tester);
      await swipeUp(tester);
      expect(feed.calls, 2);
    });

    testWidgets('a post hidden before the current one keeps the current post', (
      tester,
    ) async {
      await pumpApp(tester, items: _items(5), openAt: 2);
      expect(find.text('Author 3'), findsOneWidget);
      cubit.hide(_post(1).post.postId);
      await tester.pumpAndSettle();
      expect(find.text('Author 3'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await swipeUp(tester);
      expect(find.text('Author 4'), findsOneWidget);
    });

    testWidgets('entries growing in front keep the current post', (
      tester,
    ) async {
      await pumpApp(tester, items: _items(4), openAt: 1);
      expect(find.text('Author 2'), findsOneWidget);
      feed.pages[null] = ExploreFeedPage(
        items: [..._items(3, from: 20), ..._items(4)],
      );
      await cubit.refresh();
      await tester.pumpAndSettle();
      expect(cubit.state.entries.length, 7);
      expect(find.text('Author 2'), findsOneWidget);
      await swipeUp(tester);
      expect(find.text('Author 3'), findsOneWidget);
    });

    testWidgets('the current post hidden shows the one now in its place', (
      tester,
    ) async {
      await pumpApp(tester, items: _items(3), openAt: 2);
      cubit.hide(_post(3).post.postId);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Author 2'), findsOneWidget);
    });

    testWidgets('no entries left closes the viewer', (tester) async {
      await pumpApp(tester, items: _items(1), openAt: 0);
      expect(find.byType(ExploreFeedViewerScreen), findsOneWidget);
      cubit.hide(_post(1).post.postId);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(ExploreFeedViewerScreen), findsNothing);
      expect(find.text('home page'), findsOneWidget);
    });
  });

  group('source label', () {
    const labels = {
      ExploreFeedSource.following: 'Following',
      ExploreFeedSource.viral: 'Trending',
      ExploreFeedSource.recommended: 'Suggested',
    };

    test('each source has its label', () {
      for (final MapEntry(:key, :value) in labels.entries) {
        expect(exploreFeedSourceLabel(key), value);
      }
    });

    testWidgets('each entry shows its source near the author', (tester) async {
      final sources = labels.keys.toList();
      await pumpApp(
        tester,
        items: [
          for (var i = 0; i < sources.length; i++)
            ExploreFeedItem(post: _post(i + 1), source: sources[i]),
        ],
        openAt: 0,
      );
      for (var i = 0; i < sources.length; i++) {
        if (i > 0) await swipeUp(tester);
        expect(source(), findsOneWidget);
        expect(
          tester.widget<Text>(source()).data,
          labels[sources[i]],
          reason: '$i',
        );
        // On a small dark pill, so it reads over a bright frame.
        final scrim = tester.widget<DecoratedBox>(
          find.byKey(const ValueKey('explore-viewer-source-scrim')),
        );
        expect(
          (scrim.decoration as BoxDecoration).color,
          AppPalette.photoScrim,
        );
        final pill = tester.getRect(
          find.byKey(const ValueKey('explore-viewer-source-scrim')),
        );
        expect(pill.contains(tester.getCenter(source())), isTrue);
        expect(pill.width, lessThan(200), reason: 'a label, not a band');
      }
    });

    testWidgets('the grid tile and the preview show no source label', (
      tester,
    ) async {
      await pumpApp(
        tester,
        items: [
          ExploreFeedItem(post: _post(1), source: ExploreFeedSource.following),
          ExploreFeedItem(post: _post(2), source: ExploreFeedSource.viral),
          ExploreFeedItem(
            post: _post(3),
            source: ExploreFeedSource.recommended,
          ),
        ],
        grid: true,
        features: const {'engagement'},
      );
      void noLabels() {
        for (final text in labels.values) {
          expect(find.text(text), findsNothing, reason: text);
        }
        expect(source(), findsNothing);
      }

      expect(find.byType(ExploreFeedTile), findsNWidgets(3));
      noLabels();
      for (var i = 0; i < 3; i++) {
        await tester.longPress(find.byType(ExploreFeedTile).at(i));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('explore-feed-preview')),
          findsOneWidget,
        );
        noLabels();
        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();
      }
    });
  });

  group('media', () {
    testWidgets('a video entry builds the video viewer', (tester) async {
      await pumpApp(
        tester,
        items: [
          ExploreFeedItem(
            post: _post(1, contentType: 'video/mp4'),
            source: ExploreFeedSource.recommended,
          ),
        ],
        openAt: 0,
      );
      final viewer = tester.widget<PostVideoViewer>(
        find.byType(PostVideoViewer),
      );
      expect(viewer.index, 0);
      expect(viewer.discoveryEnabled, isFalse);
      expect(viewer.nearbyVideos, isEmpty);
      expect(viewer.view.post.postId, _post(1).post.postId);
      expect(source(), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    });

    testWidgets('a sensitive video shows the placeholder, no player', (
      tester,
    ) async {
      await pumpApp(
        tester,
        items: [
          ExploreFeedItem(
            post: _post(1, contentType: 'video/mp4', videoLabels: 1),
            source: ExploreFeedSource.recommended,
          ),
        ],
        openAt: 0,
      );
      expect(
        find.byKey(const ValueKey('explore-viewer-sensitive')),
        findsOneWidget,
      );
      expect(find.byType(PostVideoViewer), findsNothing);
      expect(find.byType(CachedNetworkImage), findsNothing);
    });

    testWidgets('a photo is drawn whole from its full image', (tester) async {
      await pumpApp(tester, items: _items(1), openAt: 0);
      final image = tester.widget<CachedNetworkImage>(
        find.byType(CachedNetworkImage),
      );
      expect(image.imageUrl, 'https://m.test/1.webp');
      expect(image.fit, BoxFit.contain);
    });

    testWidgets('a multi-image post pages sideways with dots', (tester) async {
      final view = _post(1);
      view.post.media.addAll([
        common.MediaRef(
          url: 'https://m.test/1b.webp',
          thumbUrl: 'https://m.test/1b-t.webp',
          contentType: 'image/webp',
        ),
        common.MediaRef(
          url: 'https://m.test/1c.webp',
          thumbUrl: 'https://m.test/1c-t.webp',
          contentType: 'image/webp',
        ),
      ]);
      await pumpApp(
        tester,
        items: [
          ExploreFeedItem(post: view, source: ExploreFeedSource.viral),
          ..._items(1, from: 2),
        ],
        openAt: 0,
      );
      final dots = find.byKey(const ValueKey('explore-viewer-dots'));
      expect(dots, findsOneWidget);
      int active() => tester.widget<ExploreViewerDots>(dots).current;
      expect(tester.widget<ExploreViewerDots>(dots).count, 3);
      expect(active(), 0);
      final images = find.byKey(const ValueKey('explore-viewer-images'));
      await tester.fling(images, const Offset(-300, 0), 1500);
      await tester.pumpAndSettle();
      expect(active(), 1);
      expect(find.text('Author 1'), findsOneWidget);
      // A single-image post has no dots.
      await swipeUp(tester);
      expect(find.text('Author 2'), findsOneWidget);
      expect(dots, findsNothing);
    });
  });

  group('chrome', () {
    testWidgets('a long caption is clamped to two lines with more', (
      tester,
    ) async {
      final long = List.filled(40, 'word').join(' ');
      await pumpApp(
        tester,
        items: [
          ExploreFeedItem(
            post: _post(1, text: long),
            source: ExploreFeedSource.recommended,
          ),
        ],
        openAt: 0,
      );
      Text caption() => tester.widget<Text>(find.text(long));
      expect(caption().maxLines, 2);
      await tester.tap(find.text('more'));
      await tester.pumpAndSettle();
      expect(caption().maxLines, isNull);
    });

    testWidgets('Reply opens the post', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpApp(
        tester,
        items: _items(2),
        features: const {'engagement', 'replies'},
        openAt: 1,
      );
      expect(find.bySemanticsLabel(RegExp('^Like')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('^Repost')), findsOneWidget);
      expect(find.bySemanticsLabel('Share'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel(RegExp('^Reply')));
      await tester.pumpAndSettle();
      expect(find.text('post page ${_post(2).post.postId}'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('without engagement there is no like or repost', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpApp(
        tester,
        items: _items(1),
        features: const {'replies'},
        openAt: 0,
      );
      expect(find.bySemanticsLabel(RegExp('^Like')), findsNothing);
      expect(find.bySemanticsLabel(RegExp('^Repost')), findsNothing);
      expect(find.bySemanticsLabel(RegExp('^Bookmark')), findsNothing);
      expect(find.bySemanticsLabel(RegExp('^Reply')), findsOneWidget);
      expect(find.bySemanticsLabel('Share'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('Follow shows for others, not on my own post', (tester) async {
      await pumpApp(
        tester,
        items: [
          ExploreFeedItem(
            post: _post(1),
            source: ExploreFeedSource.recommended,
          ),
          ExploreFeedItem(
            post: _post(2, authorId: 'me'),
            source: ExploreFeedSource.recommended,
          ),
        ],
        features: const {'graph'},
        openAt: 0,
      );
      expect(find.byType(FollowButton), findsOneWidget);
      await swipeUp(tester);
      expect(find.text('Author 2'), findsOneWidget);
      expect(find.byType(FollowButton), findsNothing);
    });

    testWidgets('no overflow at 360x640 with text scale 1.3', (tester) async {
      final long = List.filled(60, 'word').join(' ');
      await pumpApp(
        tester,
        items: [
          ExploreFeedItem(
            post: _post(1, text: long),
            source: ExploreFeedSource.following,
          ),
        ],
        features: const {'engagement', 'replies', 'graph'},
        size: const Size(360, 640),
        textScale: 1.3,
        openAt: 0,
      );
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('more'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('the system bars hide on a phone and come back on close', (
      tester,
    ) async {
      await pumpApp(tester, items: _items(2), openAt: 0);
      expect(
        platformCalls.where(
          (c) =>
              c.method == 'SystemChrome.setEnabledSystemUIMode' &&
              c.arguments == 'SystemUiMode.immersiveSticky',
        ),
        isNotEmpty,
      );
      platformCalls.clear();
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(ExploreFeedViewerScreen), findsNothing);
      expect(
        platformCalls.where(
          (c) => c.method == 'SystemChrome.setEnabledSystemUIOverlays',
        ),
        isNotEmpty,
      );
    });

    testWidgets('the bars hide again after a full-screen round trip', (
      tester,
    ) async {
      await pumpApp(tester, items: _items(2), openAt: 0);
      expect(immersiveIssued(), isTrue);
      platformCalls.clear();
      // The video viewer's full screen turns the phone to landscape and,
      // leaving it, back to portrait with the bars shown.
      tester.view.physicalSize = const Size(800, 360);
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(360, 800);
      await tester.pumpAndSettle();
      expect(immersiveIssued(), isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the bars hide again when the viewer is back on top', (
      tester,
    ) async {
      await pumpApp(tester, items: _items(2), openAt: 0);
      unawaited(router.push('/post/1'));
      await tester.pumpAndSettle();
      expect(find.text('post page 1'), findsOneWidget);
      platformCalls.clear();
      router.pop();
      await tester.pumpAndSettle();
      expect(find.byType(ExploreFeedViewerScreen), findsOneWidget);
      expect(immersiveIssued(), isTrue);
    });
  });

  group('videos and swipes', () {
    for (final clips in [1, 2]) {
      testWidgets('a post of $clips clip(s) swipes to its neighbours', (
        tester,
      ) async {
        await pumpApp(
          tester,
          items: [
            ExploreFeedItem(
              post: _post(1),
              source: ExploreFeedSource.recommended,
            ),
            ExploreFeedItem(
              post: videoPost(2, count: clips),
              source: ExploreFeedSource.recommended,
            ),
            ExploreFeedItem(
              post: _post(3),
              source: ExploreFeedSource.recommended,
            ),
          ],
          openAt: 1,
        );
        expect(find.byType(PostVideoViewer), findsOneWidget);
        await swipeUp(tester);
        expect(find.byType(PostVideoViewer), findsNothing);
        expect(find.text('Author 3'), findsOneWidget);
        await swipeDown(tester);
        expect(find.byType(PostVideoViewer), findsOneWidget);
        await swipeDown(tester);
        expect(find.byType(PostVideoViewer), findsNothing);
        expect(find.text('Author 1'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
      });
    }

    testWidgets('the video viewer gets only the entry clip', (tester) async {
      final view = videoPost(1, count: 3);
      await pumpApp(
        tester,
        items: [ExploreFeedItem(post: view, source: ExploreFeedSource.viral)],
        openAt: 0,
      );
      final viewer = tester.widget<PostVideoViewer>(
        find.byType(PostVideoViewer),
      );
      expect(viewer.index, 0);
      final playable = [
        for (final m in viewer.view.post.media)
          if (m.contentType == 'video/mp4' && m.url.isNotEmpty) m,
      ];
      expect(playable, hasLength(1));
      expect(playable.single.url, view.post.media.first.url);
      // The feed's own post is left as it was.
      expect(view.post.media[1].url, isNotEmpty);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    });

    testWidgets('a sensitive video page has the author, Follow and rail', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpApp(
        tester,
        items: [
          ExploreFeedItem(
            post: _post(1, contentType: 'video/mp4', videoLabels: 2),
            source: ExploreFeedSource.recommended,
          ),
        ],
        features: const {'engagement', 'replies', 'graph'},
        openAt: 0,
      );
      expect(
        find.byKey(const ValueKey('explore-viewer-sensitive')),
        findsOneWidget,
      );
      expect(find.byType(PostVideoViewer), findsNothing);
      expect(find.byType(CachedNetworkImage), findsNothing);
      expect(find.text('Author 1'), findsOneWidget);
      expect(find.byType(FollowButton), findsOneWidget);
      expect(source(), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('^Like')), findsOneWidget);
      await tester.tap(find.bySemanticsLabel(RegExp('^Reply')));
      await tester.pumpAndSettle();
      expect(find.text('post page ${_post(1).post.postId}'), findsOneWidget);
      handle.dispose();
    });
  });

  testWidgets('back returns to the grid where it was scrolled', (tester) async {
    await pumpApp(tester, items: _items(30), grid: true);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
    await tester.pumpAndSettle();
    final before = scroll.offset;
    expect(before, greaterThan(300));
    final id = _post(13).post.postId;
    await tester.tap(find.byKey(ValueKey('explore-feed-$id')));
    await tester.pumpAndSettle();
    expect(find.byType(ExploreFeedViewerScreen), findsOneWidget);
    expect(find.text('Author 13'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.byType(ExploreFeedViewerScreen), findsNothing);
    expect(scroll.offset, before);
    expect(cubit.isClosed, isFalse);
  });
}
