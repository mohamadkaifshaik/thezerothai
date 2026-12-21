import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/share/native_share.dart';
import 'package:dzeroth/core/share/share_links.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/engagement/data/engagement_repository.dart';
import 'package:dzeroth/features/engagement/presentation/bloc/engagement_cubit.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/features/search/domain/explore_feed.dart';
import 'package:dzeroth/features/search/presentation/bloc/explore_feed_cubit.dart';
import 'package:dzeroth/features/search/presentation/widgets/explore/explore_feed_grid.dart';
import 'package:dzeroth/features/search/presentation/widgets/explore/explore_feed_tile.dart';
import 'package:dzeroth/features/settings/presentation/bloc/data_usage_cubit.dart';
import 'package:dzeroth/gen/dzeroth/engagement/v1/engagement.pb.dart' as eng;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/post/media/feed_autoplay.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:video_player/video_player.dart';

import '../../../../../support/fixtures/explore_feed_fixtures.dart';
import '../../../../../support/fakes/fake_explore_feed_repository.dart';
import '../../../../../support/fakes/fake_network_type_service.dart';
import '../../../../../support/fakes/fake_video_controller.dart';

class _MockEngagementRepository extends Mock implements EngagementRepository {}

class _MockOnboarding extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

class _FakeNativeShare implements NativeShare {
  @override
  bool get isAvailable => false;

  @override
  Future<NativeShareStatus> shareUrl(String url, {Rect? anchor}) async =>
      NativeShareStatus.completed;
}

class _Store implements DataUsageStore {
  _Store(this.values);

  final Map<String, String> values;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;
}

/// A fake player that counts how often it was disposed.
class _CountedController extends FakeVideoController {
  _CountedController(super.url, {super.fails, super.loaded});

  int disposals = 0;

  @override
  Future<void> dispose() async {
    disposals++;
    await super.dispose();
  }
}

/// Any play glyph a preview might draw.
final _playGlyph = find.byWidgetPredicate(
  (widget) =>
      widget is Icon &&
      [
        Icons.play_arrow,
        Icons.play_arrow_rounded,
        Icons.play_circle,
        Icons.play_circle_fill,
        Icons.play_circle_outline,
      ].contains(widget.icon),
);

const _allFlags = {'engagement'};

class _MockPosts extends Mock implements PostsRepository {}

void main() {
  late _MockEngagementRepository repo;
  late _MockOnboarding onboarding;
  late FakeExploreFeedRepository feed;
  late ExploreFeedCubit cubit;
  late EngagementCubit engagement;
  late List<String> pushed;
  late List<MethodCall> haptics;
  late List<_CountedController> players;
  var failLoads = false;
  Completer<void>? loading;

  setUp(() {
    players = [];
    failLoads = false;
    loading = null;
    repo = _MockEngagementRepository();
    onboarding = _MockOnboarding();
    feed = FakeExploreFeedRepository();
    cubit = ExploreFeedCubit(repository: feed);
    engagement = EngagementCubit(repository: repo);
    pushed = [];
    haptics = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate') haptics.add(call);
          return null;
        });
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    await cubit.close();
    await engagement.close();
  });

  VideoPlayerController create(Uri url) {
    final player = _CountedController(
      url,
      fails: failLoads,
      loaded: loading?.future,
    );
    players.add(player);
    return player;
  }

  /// The Data usage choices (autoplay `mobile_and_wifi` unless [saved] says
  /// otherwise), read.
  Future<DataUsageCubit> settings({
    Map<String, String> saved = const {},
  }) async {
    final network = FakeNetworkTypeService();
    final cubit = DataUsageCubit(_Store({...saved}), network);
    addTearDown(() async {
      await cubit.close();
      network.dispose();
    });
    await cubit.load();
    return cubit;
  }

  eng.PostEngagement answer({bool liked = false, bool reposted = false}) =>
      eng.PostEngagement(likedByViewer: liked, repostedByViewer: reposted);

  void stubLike([Future<eng.PostEngagement> Function()? handler]) {
    when(
      () => repo.like(
        postId: any(named: 'postId'),
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    ).thenAnswer((_) => (handler ?? () async => answer(liked: true))());
    when(
      () => repo.unlike(
        postId: any(named: 'postId'),
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    ).thenAnswer((_) async => answer());
    when(
      () => repo.repost(
        postId: any(named: 'postId'),
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    ).thenAnswer((_) async => answer(reposted: true));
  }

  /// The grid with [posts] loaded, in an app shell with the providers the real
  /// app has above its router.
  Future<void> pumpGrid(
    WidgetTester tester,
    List<pb.PostView> posts, {
    Set<String> features = _allFlags,
    Size size = const Size(360, 800),
    double textScale = 1.0,
    bool disableAnimations = false,
    bool shareLinks = true,
    ValueNotifier<bool>? visible,
    DataUsageCubit? usage,
    PostsRepository? postsRepository,
  }) async {
    feed.pages[null] = ExploreFeedPage(
      items: [
        for (final p in posts)
          ExploreFeedItem(post: p, source: ExploreFeedSource.recommended),
      ],
    );
    whenListen(
      onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(enabledFeatures: features),
    );
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => Scaffold(
            body: CustomScrollView(
              slivers: [ExploreFeedBody(cubit: cubit, onOpenEntry: (_) {})],
            ),
          ),
        ),
        GoRoute(
          path: '/u/:id',
          builder: (context, state) {
            pushed.add(state.uri.toString());
            return const Scaffold(body: Text('profile page'));
          },
        ),
      ],
    );
    addTearDown(router.dispose);
    Widget app = MultiBlocProvider(
      providers: [
        BlocProvider<OnboardingBloc>.value(value: onboarding),
        BlocProvider<EngagementCubit>.value(value: engagement),
        if (usage != null) BlocProvider<DataUsageCubit>.value(value: usage),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        theme: buildAppTheme(brightness: Brightness.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: disableAnimations,
          ),
          child: child!,
        ),
      ),
    );
    // The app's autoplay (as in main) is there only when [usage] is given.
    if (usage != null) {
      app = FeedAutoplayScope(createController: create, child: app);
    }
    if (postsRepository != null) {
      app = RepositoryProvider<PostsRepository>.value(
        value: postsRepository,
        child: app,
      );
    }
    if (visible != null) {
      app = ValueListenableBuilder<bool>(
        valueListenable: visible,
        child: app,
        builder: (_, enabled, child) =>
            TickerMode(enabled: enabled, child: child!),
      );
    }
    await tester.pumpWidget(
      ShareLinksScope(
        links: shareLinks
            ? ShareLinks(
                origin: 'https://dzeroth.com',
                nativeShare: _FakeNativeShare(),
              )
            : null,
        child: app,
      ),
    );
    await cubit.start();
    await tester.pumpAndSettle();
  }

  Future<void> openPreview(WidgetTester tester, {int tile = 0}) async {
    await tester.longPress(find.byType(ExploreFeedTile).at(tile));
    await tester.pumpAndSettle();
  }

  Finder item(String label) => find.bySemanticsLabel(label);
  Finder preview() => find.byKey(const ValueKey('explore-feed-preview'));

  group('the menu', () {
    testWidgets('opens with the five items and the author', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpGrid(tester, [exploreMediaPost(1)]);
      expect(preview(), findsNothing);
      await openPreview(tester);
      expect(preview(), findsOneWidget);
      for (final label in [
        'Like',
        'Share',
        'View profile',
        'Repost',
        'Not interested',
      ]) {
        expect(item(label), findsOneWidget, reason: label);
      }
      expect(find.text('Ada'), findsOneWidget);
      expect(find.text('@ada'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('every item is a button at least 48 dp tall', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpGrid(tester, [exploreMediaPost(1)]);
      await openPreview(tester);
      for (final label in [
        'Like',
        'Share',
        'View profile',
        'Repost',
        'Not interested',
      ]) {
        expect(
          tester.getSemantics(item(label)),
          isSemantics(label: label, isButton: true, hasTapAction: true),
        );
        final size = tester.getSize(
          find.ancestor(of: find.text(label), matching: find.byType(InkWell)),
        );
        expect(size.height, greaterThanOrEqualTo(48), reason: label);
      }
      handle.dispose();
    });

    testWidgets('with engagement off, Like and Repost are absent', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpGrid(tester, [exploreMediaPost(1)], features: const {});
      await openPreview(tester);
      expect(item('Like'), findsNothing);
      expect(item('Repost'), findsNothing);
      expect(item('Share'), findsOneWidget);
      expect(item('View profile'), findsOneWidget);
      expect(item('Not interested'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('a light haptic tick on open, and nothing on close', (
      tester,
    ) async {
      await pumpGrid(tester, [exploreMediaPost(1)]);
      await openPreview(tester);
      // Exactly one tick: the tile's own long-press feedback is off.
      expect(haptics.map((c) => c.arguments), [
        'HapticFeedbackType.selectionClick',
      ]);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(haptics, hasLength(1));
    });
  });

  group('Like and Repost', () {
    testWidgets('Like calls the repository once with the post id', (
      tester,
    ) async {
      stubLike();
      final post = exploreMediaPost(1);
      await pumpGrid(tester, [post]);
      await openPreview(tester);
      await tester.tap(find.text('Like'));
      await tester.pumpAndSettle();
      verify(
        () => repo.like(
          postId: post.post.postId,
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      ).called(1);
      verifyNever(
        () => repo.unlike(
          postId: any(named: 'postId'),
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      );
      expect(preview(), findsNothing);
    });

    testWidgets('a liked post offers Unlike, which unlikes once', (
      tester,
    ) async {
      stubLike();
      final post = exploreMediaPost(1)..likedByViewer = true;
      await pumpGrid(tester, [post]);
      await openPreview(tester);
      expect(find.text('Like'), findsNothing);
      await tester.tap(find.text('Unlike'));
      await tester.pumpAndSettle();
      verify(
        () => repo.unlike(
          postId: post.post.postId,
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      ).called(1);
      verifyNever(
        () => repo.like(
          postId: any(named: 'postId'),
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      );
    });

    testWidgets('Repost reposts once, and a reposted post offers Undo repost', (
      tester,
    ) async {
      stubLike();
      final post = exploreMediaPost(1);
      await pumpGrid(tester, [post]);
      await openPreview(tester);
      await tester.tap(find.text('Repost'));
      await tester.pumpAndSettle();
      verify(
        () => repo.repost(
          postId: post.post.postId,
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      ).called(1);
      expect(preview(), findsNothing);
      // The session overlay now knows it is reposted.
      await openPreview(tester);
      expect(find.text('Undo repost'), findsOneWidget);
    });

    testWidgets('a failed like is told in a snackbar, never swallowed', (
      tester,
    ) async {
      stubLike(() async => throw const UnknownApiException('boom'));
      await pumpGrid(tester, [exploreMediaPost(1)]);
      await openPreview(tester);
      await tester.tap(find.text('Like'));
      await tester.pumpAndSettle();
      expect(preview(), findsNothing);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(engagement.state.failure, isNull);
    });
  });

  group('Share, View profile and Not interested', () {
    testWidgets('Share closes the preview and opens the share menu', (
      tester,
    ) async {
      await pumpGrid(tester, [exploreMediaPost(1)]);
      await openPreview(tester);
      await tester.tap(find.text('Share'));
      await tester.pumpAndSettle();
      expect(preview(), findsNothing);
      expect(find.text('Copy link'), findsOneWidget);
    });

    testWidgets('without share links there is no Share item', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpGrid(tester, [exploreMediaPost(1)], shareLinks: false);
      await openPreview(tester);
      expect(item('Share'), findsNothing);
      handle.dispose();
    });

    testWidgets("View profile closes the preview and opens the author's page", (
      tester,
    ) async {
      await pumpGrid(tester, [exploreMediaPost(7)]);
      await openPreview(tester);
      await tester.tap(find.text('View profile'));
      await tester.pumpAndSettle();
      expect(preview(), findsNothing);
      expect(pushed, ['/u/u7']);
      expect(find.text('profile page'), findsOneWidget);
    });

    testWidgets('Not interested closes and drops the tile, asking nothing', (
      tester,
    ) async {
      await pumpGrid(tester, [exploreMediaPost(1), exploreMediaPost(2)]);
      final hidden = exploreMediaPost(1).post.postId;
      await openPreview(tester);
      await tester.tap(find.text('Not interested'));
      await tester.pumpAndSettle();
      expect(preview(), findsNothing);
      expect(
        cubit.state.entries.map((e) => e.tile.postId),
        isNot(contains(hidden)),
      );
      expect(cubit.state.entries, hasLength(1));
      expect(find.byType(ExploreFeedTile), findsOneWidget);
      verifyZeroInteractions(repo);
    });
  });

  group('dismissing', () {
    testWidgets('Back closes it', (tester) async {
      await pumpGrid(tester, [exploreMediaPost(1)]);
      await openPreview(tester);
      expect(preview(), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(preview(), findsNothing);
      expect(find.byType(ExploreFeedTile), findsOneWidget);
    });

    testWidgets('a tap outside closes it, doing nothing', (tester) async {
      await pumpGrid(tester, [exploreMediaPost(1)]);
      await openPreview(tester);
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();
      expect(preview(), findsNothing);
      verifyZeroInteractions(repo);
      expect(cubit.state.entries, hasLength(1));
    });

    testWidgets('a tap under the status bar or the gesture bar closes it', (
      tester,
    ) async {
      // Insets in physical pixels; the rig draws at 1 px per dp.
      tester.view.padding = const FakeViewPadding(top: 40, bottom: 30);
      for (final at in const [Offset(180, 10), Offset(180, 790)]) {
        await pumpGrid(tester, [exploreMediaPost(1)]);
        await openPreview(tester);
        expect(preview(), findsOneWidget);
        await tester.tapAt(at);
        await tester.pumpAndSettle();
        expect(preview(), findsNothing, reason: '$at');
      }
      verifyZeroInteractions(repo);
    });
  });

  group('the media', () {
    testWidgets('a picture shows its thumbnail', (tester) async {
      await pumpGrid(tester, [exploreMediaPost(1)]);
      await openPreview(tester);
      expect(
        find.descendant(
          of: preview(),
          matching: find.byType(CachedNetworkImage),
        ),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.volume_off), findsNothing);
    });

    testWidgets('without the app\'s autoplay a video is its still alone', (
      tester,
    ) async {
      await pumpGrid(tester, [exploreMediaPost(1, contentType: 'video/mp4')]);
      await openPreview(tester);
      expect(
        find.descendant(
          of: preview(),
          matching: find.byType(CachedNetworkImage),
        ),
        findsOneWidget,
      );
      expect(players, isEmpty);
      expect(find.byIcon(Icons.volume_off), findsNothing);
      expect(_playGlyph, findsNothing);
    });

    testWidgets('a sensitive video shows the placeholder, not the thumbnail', (
      tester,
    ) async {
      await pumpGrid(tester, [
        exploreMediaPost(1, contentType: 'video/mp4', videoLabels: 1),
      ]);
      await openPreview(tester);
      expect(
        find.descendant(
          of: preview(),
          matching: find.byType(CachedNetworkImage),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: preview(),
          matching: find.byIcon(Icons.visibility_off_outlined),
        ),
        findsOneWidget,
      );
    });
  });

  group('the video', () {
    Future<void> pumpVideos(
      WidgetTester tester, {
      int count = 1,
      int labels = 0,
      DataUsageCubit? usage,
      bool disableAnimations = false,
    }) async {
      await pumpGrid(
        tester,
        [
          for (var n = 1; n <= count; n++)
            exploreMediaPost(n, contentType: 'video/mp4', videoLabels: labels),
        ],
        usage: usage ?? await settings(),
        disableAnimations: disableAnimations,
      );
    }

    /// Opens the preview of the first tile; the players made meanwhile.
    Future<List<_CountedController>> openVideo(WidgetTester tester) async {
      final before = players.length;
      await openPreview(tester);
      return players.sublist(before);
    }

    Iterable<_CountedController> playing() =>
        players.where((player) => !player.disposed && player.value.isPlaying);

    Finder inPreview(Finder finder) =>
        find.descendant(of: preview(), matching: finder);

    FeedAutoplay autoplayOf(WidgetTester tester) => FeedAutoplayScope.maybeOf(
      tester.element(find.byType(ExploreFeedTile).first),
    )!;

    testWidgets('a playing grid settles with no frame callbacks while hidden', (
      tester,
    ) async {
      final visible = ValueNotifier(true);
      addTearDown(visible.dispose);
      await pumpGrid(
        tester,
        [
          for (var n = 1; n <= 6; n++)
            exploreMediaPost(n, contentType: 'video/mp4'),
        ],
        usage: await settings(),
        visible: visible,
      );
      expect(playing(), isNotEmpty);
      visible.value = false;
      await tester.pumpAndSettle();
      expect(playing(), isEmpty);
      expect(tester.binding.transientCallbackCount, 0);
      visible.value = true;
      await tester.pumpAndSettle();
      expect(playing(), isNotEmpty);
    });

    testWidgets('hidden preview and feed both stop playing', (tester) async {
      final visible = ValueNotifier(true);
      addTearDown(visible.dispose);
      await pumpGrid(
        tester,
        [exploreMediaPost(1, contentType: 'video/mp4')],
        usage: await settings(),
        visible: visible,
      );
      final clip = (await openVideo(tester)).single;
      expect(clip.value.isPlaying, isTrue);
      visible.value = false;
      await tester.pump();
      await tester.pump();
      expect(playing(), isEmpty);
      visible.value = true;
      await tester.pump();
      await tester.pump();
      expect(playing().single, same(clip));
    });

    testWidgets('opening on a video loads and plays it, looped and silent', (
      tester,
    ) async {
      await pumpVideos(tester);
      // The feed's sound choice is not the preview's: it is neither read...
      autoplayOf(tester).muted.value = false;
      final mine = await openVideo(tester);
      expect(mine, hasLength(1));
      expect(mine.single.dataSource, 'https://m.test/1.webp');
      expect(mine.single.value.isPlaying, isTrue);
      expect(mine.single.value.isLooping, isTrue);
      expect(mine.single.value.volume, 0);
      expect(inPreview(find.byType(VideoPlayer)), findsOneWidget);
      expect(_playGlyph, findsNothing);
    });

    testWidgets('a clip whose cached link has run out plays from a new one', (
      tester,
    ) async {
      pb.PostView at(String date) {
        final post = exploreMediaPost(1, contentType: 'video/mp4');
        post.post.media[0].url =
            'https://storage.googleapis.com/media/m/1.mp4'
            '?X-Goog-Date=$date&X-Goog-Expires=1800';
        return post;
      }

      final posts = _MockPosts();
      final fresh = at('20990101T000000Z');
      when(() => posts.getPost(any())).thenAnswer((_) async => fresh);
      await pumpGrid(
        tester,
        [at('20200101T000000Z')],
        usage: await settings(),
        postsRepository: posts,
      );

      final mine = await openVideo(tester);

      expect(mine.single.dataSource, fresh.post.media[0].url);
      expect(mine.single.value.isPlaying, isTrue);
    });

    testWidgets('a link that runs out while the preview plays is replaced', (
      tester,
    ) async {
      pb.PostView at(String url) =>
          exploreMediaPost(1, contentType: 'video/mp4')
            ..post.media[0].url = url;
      final posts = _MockPosts();
      when(() => posts.getPost(any()))
          .thenAnswer((_) async => at('https://m.test/new.mp4'));
      await pumpGrid(
        tester,
        [at('https://m.test/old.mp4')],
        usage: await settings(),
        postsRepository: posts,
      );
      final first = (await openVideo(tester)).single;
      final made = players.length;

      first.value = VideoPlayerValue.erroneous('HTTP 400');
      await tester.pumpAndSettle();

      expect(players.sublist(made).single.dataSource, 'https://m.test/new.mp4');
      expect(playing().single.dataSource, 'https://m.test/new.mp4');
      expect(first.disposed, isTrue);
    });

    testWidgets('the still is the poster until the first frame', (
      tester,
    ) async {
      await pumpVideos(tester);
      loading = Completer<void>();
      final mine = await openVideo(tester);
      expect(mine, hasLength(1));
      expect(mine.single.value.isInitialized, isFalse);
      expect(inPreview(find.byType(CachedNetworkImage)), findsOneWidget);
      expect(find.byType(VideoPlayer), findsNothing);
      // No play glyph while the clip loads either.
      expect(_playGlyph, findsNothing);
      loading!.complete();
      await tester.pumpAndSettle();
      expect(mine.single.value.isPlaying, isTrue);
      expect(inPreview(find.byType(VideoPlayer)), findsOneWidget);
      expect(inPreview(find.byType(CachedNetworkImage)), findsOneWidget);
      expect(_playGlyph, findsNothing);
    });

    testWidgets('the mute glyph toggles the preview\'s own volume only', (
      tester,
    ) async {
      await pumpVideos(tester);
      final autoplay = autoplayOf(tester);
      final mine = (await openVideo(tester)).single;
      expect(mine.value.volume, 0);
      expect(inPreview(find.byIcon(Icons.volume_off)), findsOneWidget);
      final size = tester.getSize(
        find.ancestor(
          of: find.byIcon(Icons.volume_off),
          matching: find.byType(InkResponse),
        ),
      );
      expect(size.shortestSide, greaterThanOrEqualTo(48));
      await tester.tap(find.byIcon(Icons.volume_off));
      await tester.pumpAndSettle();
      expect(mine.value.volume, 1);
      expect(inPreview(find.byIcon(Icons.volume_up)), findsOneWidget);
      expect(inPreview(find.byIcon(Icons.volume_off)), findsNothing);
      // Home's shared flag is neither written...
      expect(autoplay.muted.value, isTrue);
      await tester.tap(find.byIcon(Icons.volume_up));
      await tester.pumpAndSettle();
      expect(mine.value.volume, 0);
      expect(inPreview(find.byIcon(Icons.volume_off)), findsOneWidget);
      expect(mine.value.isPlaying, isTrue);
      expect(autoplay.muted.value, isTrue);
      expect(preview(), findsOneWidget);
    });

    testWidgets('a sound choice made before the clip loads applies to it', (
      tester,
    ) async {
      await pumpVideos(tester);
      loading = Completer<void>();
      final mine = (await openVideo(tester)).single;
      await tester.tap(find.byIcon(Icons.volume_off));
      await tester.pumpAndSettle();
      loading!.complete();
      await tester.pumpAndSettle();
      expect(mine.value.isPlaying, isTrue);
      expect(mine.value.volume, 1);
    });

    for (final way in ['Back', 'a tap outside', 'a menu item']) {
      testWidgets('$way stops and disposes the clip', (tester) async {
        await pumpVideos(tester);
        final mine = (await openVideo(tester)).single;
        expect(mine.value.isPlaying, isTrue);
        switch (way) {
          case 'Back':
            await tester.binding.handlePopRoute();
          case 'a tap outside':
            await tester.tapAt(const Offset(4, 4));
          default:
            await tester.tap(find.text('Not interested'));
        }
        // It stops as the preview starts to go, not once it is gone.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 40));
        expect(preview(), findsOneWidget);
        expect(mine.value.isPlaying, isFalse);
        await tester.pumpAndSettle();
        expect(preview(), findsNothing);
        expect(mine.disposals, 1);
        expect(mine.value.isPlaying, isFalse);
      });
    }

    testWidgets('closing before the clip has loaded disposes it once', (
      tester,
    ) async {
      await pumpVideos(tester);
      loading = Completer<void>();
      final mine = (await openVideo(tester)).single;
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(preview(), findsNothing);
      expect(mine.disposals, 1);
      loading!.complete();
      await tester.pumpAndSettle();
      expect(mine.disposals, 1);
      expect(mine.value.isPlaying, isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a clip that cannot load leaves the still, once', (
      tester,
    ) async {
      await pumpVideos(tester);
      failLoads = true;
      final before = players.length;
      await openPreview(tester);
      await tester.pumpAndSettle();
      final mine = players.sublist(before);
      expect(mine, hasLength(1));
      expect(mine.single.disposals, 1);
      expect(preview(), findsOneWidget);
      expect(inPreview(find.byType(CachedNetworkImage)), findsOneWidget);
      expect(find.byType(VideoPlayer), findsNothing);
      expect(inPreview(find.byIcon(Icons.volume_off)), findsNothing);
      expect(_playGlyph, findsNothing);
      expect(tester.takeException(), isNull);
      // No retry loop.
      await tester.pump(const Duration(seconds: 5));
      expect(players, hasLength(before + 1));
    });

    for (final reduced in [false, true]) {
      testWidgets(
        reduced
            ? 'with reduced motion no clip loads until the play button is '
                  'tapped'
            : 'with autoplay never no clip loads until the play button is '
                  'tapped',
        (tester) async {
          await pumpVideos(
            tester,
            usage: reduced
                ? null
                : await settings(saved: {'autoplay_media': 'never'}),
            disableAnimations: reduced,
          );
          expect(players, isEmpty);
          await openPreview(tester);
          expect(players, isEmpty);
          expect(inPreview(find.byType(CachedNetworkImage)), findsOneWidget);
          expect(inPreview(find.byIcon(Icons.volume_off)), findsNothing);
          final play = inPreview(find.byIcon(Icons.play_arrow));
          expect(play, findsOneWidget);
          await tester.tap(play);
          await tester.pumpAndSettle();
          expect(players, hasLength(1));
          expect(players.single.value.isPlaying, isTrue);
          expect(players.single.value.isLooping, isTrue);
          expect(players.single.value.volume, 0);
          expect(_playGlyph, findsNothing);
          expect(inPreview(find.byIcon(Icons.volume_off)), findsOneWidget);
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(players.single.disposals, 1);
        },
      );
    }

    testWidgets('a sensitive video never loads its clip or its picture', (
      tester,
    ) async {
      await pumpVideos(tester, labels: 1);
      await openPreview(tester);
      expect(players, isEmpty);
      expect(inPreview(find.byType(CachedNetworkImage)), findsNothing);
      expect(
        inPreview(find.byIcon(Icons.visibility_off_outlined)),
        findsOneWidget,
      );
      expect(inPreview(find.byIcon(Icons.volume_off)), findsNothing);
      expect(_playGlyph, findsNothing);
    });

    testWidgets('no grid clip plays while the preview is open', (tester) async {
      await pumpVideos(tester, count: 6);
      expect(playing(), isNotEmpty);
      final before = players.length;
      await openPreview(tester);
      // Only the preview's own clip, made after the long press.
      final now = playing().toList();
      expect(now, hasLength(1));
      expect(players.indexOf(now.single), greaterThanOrEqualTo(before));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(now.single.disposed, isTrue);
      // The grid is back to its own clips.
      expect(playing(), isNotEmpty);
      expect(playing().every((p) => players.indexOf(p) >= before), isTrue);
    });
  });

  group('motion and size', () {
    testWidgets('it animates in by default', (tester) async {
      await pumpGrid(tester, [exploreMediaPost(1)]);
      await openPreview(tester);
      final route = ModalRoute.of(tester.element(find.text('Like')))!;
      expect(route.transitionDuration, greaterThan(Duration.zero));
    });

    testWidgets('with reduced motion the transition has no duration', (
      tester,
    ) async {
      await pumpGrid(tester, [exploreMediaPost(1)], disableAnimations: true);
      await tester.longPress(find.byType(ExploreFeedTile).first);
      await tester.pump();
      await tester.pump();
      expect(preview(), findsOneWidget);
      final route = ModalRoute.of(tester.element(find.text('Like')))!;
      expect(route.transitionDuration, Duration.zero);
      expect(route.reverseTransitionDuration, Duration.zero);
    });

    for (final scale in [1.0, 1.3]) {
      testWidgets('fits a 360 x 640 phone at text scale $scale', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        await pumpGrid(
          tester,
          [exploreMediaPost(1, displayName: 'Ada Lovelace-Byron of Somewhere')],
          size: const Size(360, 640),
          textScale: scale,
        );
        await openPreview(tester);
        expect(tester.takeException(), isNull);
        expect(preview(), findsOneWidget);
        // Everything is reachable: the menu may scroll, never overflow.
        final card = tester.getRect(preview());
        expect(card.left, greaterThanOrEqualTo(0));
        expect(card.right, lessThanOrEqualTo(360));
        await tester.ensureVisible(find.text('Not interested'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        handle.dispose();
      });
    }
  });
}
