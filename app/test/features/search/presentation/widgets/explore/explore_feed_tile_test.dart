import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/features/search/presentation/bloc/explore_feed_state.dart';
import 'package:dzeroth/features/search/presentation/widgets/explore/explore_feed_tile.dart';
import 'package:dzeroth/features/settings/presentation/bloc/data_usage_cubit.dart';
import 'package:dzeroth/shared/widgets/post/media/feed_autoplay.dart';
import 'package:dzeroth/shared/widgets/post/media/gif_badge.dart';
import 'package:dzeroth/shared/widgets/post/card/post_views_stat.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:video_player/video_player.dart';

import '../../../../../support/fixtures/explore_feed_fixtures.dart';
import '../../../../../support/fakes/failing_image_cache.dart';
import '../../../../../support/fakes/fake_network_type_service.dart';
import '../../../../../support/fakes/fake_video_controller.dart';
import '../../../../../support/rigs/theme_harness.dart';

class _MockPosts extends Mock implements PostsRepository {}

class _MockOnboarding extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

class _Store implements DataUsageStore {
  _Store(this.values);

  final Map<String, String> values;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;
}

/// Any play glyph a tile might draw.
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

void main() {
  late _MockOnboarding onboarding;

  late List<FakeVideoController> players;
  bool failLoads = false;
  Completer<void>? loading;

  setUp(() {
    onboarding = _MockOnboarding();
    players = [];
    failLoads = false;
    loading = null;
  });

  VideoPlayerController create(Uri url) {
    final player = FakeVideoController(
      url,
      fails: failLoads,
      loaded: loading?.future,
    );
    players.add(player);
    return player;
  }

  /// The saved Data usage choices, read.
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

  const tileKey = ValueKey('tile-under-test');

  /// A tile of 120 x 160 dp in a session with [features] enabled; the tile is
  /// wrapped in [PostViewsVisibility] when [showViews] is set.
  Future<void> pumpTile(
    WidgetTester tester,
    ExploreFeedEntry entry, {
    bool? showViews,
    Set<String> features = const {'post_views'},
    double textScale = 1.0,
    Size size = const Size(120, 160),
    VoidCallback? onOpen,
    VoidCallback? onLongPress,
    DataUsageCubit? autoplay,
    PostsRepository? posts,
  }) async {
    whenListen(
      onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(enabledFeatures: features),
    );
    Widget tile = SizedBox(
      key: tileKey,
      width: size.width,
      height: size.height,
      child: ExploreFeedTile(
        entry: entry,
        onOpen: onOpen ?? () {},
        onLongPress: onLongPress ?? () {},
      ),
    );
    if (showViews != null) {
      tile = PostViewsVisibility(show: showViews, child: tile);
    }
    if (autoplay != null) {
      tile = FeedAutoplayScope(
        createController: create,
        child: BlocProvider<DataUsageCubit>.value(value: autoplay, child: tile),
      );
    }
    Widget app = BlocProvider<OnboardingBloc>.value(
      value: onboarding,
      child: Center(child: tile),
    );
    if (posts != null) {
      app = RepositoryProvider<PostsRepository>.value(value: posts, child: app);
    }
    await pumpThemed(tester, app, textScale: textScale);
  }

  final countText = find.text('1.4M');

  group('views hidden (the default)', () {
    testWidgets('a video with a view count shows no play glyph, no count', (
      tester,
    ) async {
      final entry = exploreEntryOf(
        exploreMediaPost(1, contentType: 'video/mp4', viewCount: 1400000),
      );
      await pumpTile(tester, entry);
      expect(countText, findsNothing);
      expect(find.byType(PostViewsStat), findsNothing);
      expect(_playGlyph, findsNothing);
    });

    testWidgets('a GIF shows the GIF badge and no play glyph', (tester) async {
      final entry = exploreEntryOf(
        exploreMediaPost(1, contentType: 'image/gif', viewCount: 1400000),
      );
      await pumpTile(tester, entry);
      expect(find.byType(GifBadge), findsOneWidget);
      expect(find.byIcon(Icons.play_arrow), findsNothing);
      expect(countText, findsNothing);
    });

    testWidgets('a photo shows neither glyph nor badge', (tester) async {
      final entry = exploreEntryOf(exploreMediaPost(1, viewCount: 1400000));
      await pumpTile(tester, entry);
      expect(find.byIcon(Icons.play_arrow), findsNothing);
      expect(find.byType(GifBadge), findsNothing);
      expect(countText, findsNothing);
    });
  });

  testWidgets(
    'a photo whose cached link has run out is loaded from a new one',
    (tester) async {
      useFailingImageCache();
      String signed(String date) =>
          'https://storage.googleapis.com/media/m/1.jpg'
          '?X-Goog-Date=$date&X-Goog-Expires=1800';
      final entry = exploreEntryOf(
        exploreMediaPost(1)
          ..post.media[0].thumbUrl = signed('20200101T000000Z'),
      );
      final fresh = exploreMediaPost(1)
        ..post.media[0].thumbUrl = signed('20990101T000000Z');
      final posts = _MockPosts();
      when(() => posts.getPost(any())).thenAnswer((_) async => fresh);

      await pumpTile(tester, entry, posts: posts);
      for (var i = 0; i < 4; i++) {
        await tester.pump();
      }

      expect(
        tester
            .widget<CachedNetworkImage>(find.byType(CachedNetworkImage))
            .imageUrl,
        fresh.post.media[0].thumbUrl,
      );
      verify(() => posts.getPost(any())).called(1);
    },
  );

  group('views shown', () {
    Rect tileRect(WidgetTester tester) => tester.getRect(find.byKey(tileKey));

    // The test font's glyphs are as wide as they are tall, so the count is
    // far wider here than on a device: it must start at the bottom-left corner,
    // lie in the bottom half and stay inside the tile.
    void expectCountInBottomLeft(WidgetTester tester) {
      final tile = tileRect(tester);
      final icon = tester.getRect(find.byIcon(Icons.visibility_outlined));
      final count = tester.getRect(countText);
      final stat = icon.expandToInclude(count);
      expect(stat.left - tile.left, lessThanOrEqualTo(AppSpacing.xs + 0.01));
      expect(tile.bottom - stat.bottom, lessThanOrEqualTo(AppSpacing.xs + 8));
      expect(stat.top, greaterThanOrEqualTo(tile.center.dy));
      expect(stat.right, lessThanOrEqualTo(tile.right));
      expect(stat.center.dx, lessThan(tile.center.dx));
      expect(icon.right, lessThanOrEqualTo(count.left));
    }

    testWidgets('the count sits bottom-left on a bottom scrim', (tester) async {
      final entry = exploreEntryOf(
        exploreMediaPost(1, contentType: 'video/mp4', viewCount: 1400000),
      );
      await pumpTile(tester, entry, showViews: true);
      expect(countText, findsOneWidget);
      expectCountInBottomLeft(tester);
      // The count replaces the play glyph.
      expect(find.byIcon(Icons.play_arrow), findsNothing);
      // The scrim: a vertical gradient over the tile's bottom part.
      final scrim = find.byKey(const ValueKey('explore-tile-scrim'));
      expect(scrim, findsOneWidget);
      final decoration =
          tester.widget<DecoratedBox>(scrim).decoration as BoxDecoration;
      expect(decoration.gradient, isA<LinearGradient>());
      final scrimRect = tester.getRect(scrim);
      final tile = tileRect(tester);
      expect(scrimRect.bottom, tile.bottom);
      expect(scrimRect.height, closeTo(tile.height * 0.4, 0.5));
      expect(scrimRect.width, tile.width);
      // The count lies on the scrim.
      expect(scrimRect.contains(tester.getRect(countText).center), isTrue);
    });

    testWidgets('at text scale 1.3 the count stays inside the tile', (
      tester,
    ) async {
      final entry = exploreEntryOf(exploreMediaPost(1, viewCount: 1400000));
      await pumpTile(tester, entry, showViews: true, textScale: 1.3);
      expect(countText, findsOneWidget);
      expectCountInBottomLeft(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a GIF keeps its badge beside the count, bottom-right', (
      tester,
    ) async {
      final entry = exploreEntryOf(
        exploreMediaPost(1, contentType: 'image/gif', viewCount: 1400000),
      );
      // Wider than the grid's tiles: the test font's glyphs are very wide.
      await pumpTile(
        tester,
        entry,
        showViews: true,
        size: const Size(240, 320),
      );
      expect(countText, findsOneWidget);
      expect(find.byType(GifBadge), findsOneWidget);
      final tile = tester.getRect(find.byKey(tileKey));
      final badge = tester.getRect(find.byType(GifBadge));
      final stat = tester
          .getRect(find.byIcon(Icons.visibility_outlined))
          .expandToInclude(tester.getRect(countText));
      expect(badge.right, closeTo(tile.right - AppSpacing.xs, 0.01));
      expect(badge.bottom, closeTo(tile.bottom - AppSpacing.xs, 0.01));
      expect(badge.overlaps(stat), isFalse);
      expect(stat.right, lessThan(badge.left));
    });

    testWidgets('no count without the post_views feature', (tester) async {
      final entry = exploreEntryOf(exploreMediaPost(1, viewCount: 1400000));
      await pumpTile(tester, entry, showViews: true, features: const {});
      expect(countText, findsNothing);
    });

    testWidgets('no count when the server sent none', (tester) async {
      final entry = exploreEntryOf(exploreMediaPost(1));
      await pumpTile(tester, entry, showViews: true);
      expect(find.byType(PostViewsStat), findsNothing);
      expect(find.byKey(const ValueKey('explore-tile-scrim')), findsNothing);
    });
  });

  group('image', () {
    testWidgets('a photo loads only its thumbnail', (tester) async {
      final entry = exploreEntryOf(exploreMediaPost(7));
      await pumpTile(tester, entry);
      final image = tester.widget<CachedNetworkImage>(
        find.byType(CachedNetworkImage),
      );
      expect(image.imageUrl, 'https://m.test/7-t.webp');
      expect(image.fit, BoxFit.cover);
    });

    testWidgets('a sensitive video shows the placeholder, no network image', (
      tester,
    ) async {
      final entry = exploreEntryOf(
        exploreMediaPost(
          1,
          contentType: 'video/mp4',
          videoLabels: 4,
          viewCount: 1400000,
        ),
      );
      await pumpTile(tester, entry);
      expect(find.byIcon(Icons.visibility_off_outlined), findsOneWidget);
      expect(find.byType(CachedNetworkImage), findsNothing);
    });

    testWidgets('the tile has square corners', (tester) async {
      final entry = exploreEntryOf(exploreMediaPost(1));
      await pumpTile(tester, entry);
      expect(find.byType(ClipRRect), findsNothing);
    });
  });

  group('autoplay', () {
    final video = exploreEntryOf(exploreMediaPost(5, contentType: 'video/mp4'));

    testWidgets('a video plays muted and looped, its first frame over the '
        'thumbnail, with no play glyph', (tester) async {
      await pumpTile(tester, video, autoplay: await settings());
      await tester.pumpAndSettle();
      final player = players.single;
      expect(player.dataSource, 'https://m.test/5.webp');
      expect(player.value.isPlaying, isTrue);
      expect(player.value.volume, 0);
      expect(player.value.isLooping, isTrue);
      expect(find.byType(VideoPlayer), findsOneWidget);
      // The picture fades in over the thumbnail, which stays under it.
      final fade = tester.widget<AnimatedOpacity>(
        find.ancestor(
          of: find.byType(VideoPlayer),
          matching: find.byType(AnimatedOpacity),
        ),
      );
      expect(fade.opacity, 1);
      expect(
        find.ancestor(
          of: find.byType(VideoPlayer),
          matching: find.byType(RepaintBoundary),
        ),
        findsWidgets,
      );
      expect(find.byType(CachedNetworkImage), findsOneWidget);
      expect(_playGlyph, findsNothing);
    });

    testWidgets('no play glyph while the clip loads', (tester) async {
      loading = Completer<void>();
      await pumpTile(tester, video, autoplay: await settings());
      await tester.pump();
      expect(players, hasLength(1));
      expect(players.single.value.isInitialized, isFalse);
      expect(_playGlyph, findsNothing);
      loading!.complete();
      await tester.pumpAndSettle();
      expect(players.single.value.isPlaying, isTrue);
      expect(_playGlyph, findsNothing);
    });

    testWidgets('a clip that cannot load keeps its thumbnail, no glyph, and '
        'is not tried again', (tester) async {
      failLoads = true;
      await pumpTile(tester, video, autoplay: await settings());
      await tester.pumpAndSettle();
      expect(players, hasLength(1));
      expect(players.single.disposed, isTrue);
      expect(find.byType(VideoPlayer), findsNothing);
      expect(find.byType(CachedNetworkImage), findsOneWidget);
      expect(_playGlyph, findsNothing);
    });

    testWidgets('with autoplay off nothing loads: the still, no glyph', (
      tester,
    ) async {
      await pumpTile(
        tester,
        video,
        autoplay: await settings(saved: {'autoplay_media': 'never'}),
      );
      await tester.pumpAndSettle();
      expect(players, isEmpty);
      expect(find.byType(CachedNetworkImage), findsOneWidget);
      expect(_playGlyph, findsNothing);
    });

    testWidgets('a sensitive video never loads its clip nor its picture', (
      tester,
    ) async {
      final entry = exploreEntryOf(
        exploreMediaPost(1, contentType: 'video/mp4', videoLabels: 4),
      );
      await pumpTile(tester, entry, autoplay: await settings());
      await tester.pumpAndSettle();
      expect(players, isEmpty);
      expect(find.byType(CachedNetworkImage), findsNothing);
      expect(find.byIcon(Icons.visibility_off_outlined), findsOneWidget);
      expect(_playGlyph, findsNothing);
    });

    testWidgets('a GIF keeps its badge and loads no clip', (tester) async {
      final entry = exploreEntryOf(
        exploreMediaPost(1, contentType: 'image/gif'),
      );
      await pumpTile(tester, entry, autoplay: await settings());
      await tester.pumpAndSettle();
      expect(players, isEmpty);
      expect(find.byType(GifBadge), findsOneWidget);
    });

    testWidgets('the count overlay stays over a playing clip', (tester) async {
      final entry = exploreEntryOf(
        exploreMediaPost(1, contentType: 'video/mp4', viewCount: 1400000),
      );
      await pumpTile(
        tester,
        entry,
        showViews: true,
        autoplay: await settings(),
      );
      await tester.pumpAndSettle();
      expect(players.single.value.isPlaying, isTrue);
      expect(countText, findsOneWidget);
      expect(_playGlyph, findsNothing);
    });

    /// Post [n]'s video at the immutable object [object] (19 digits),
    /// signed with [signature], as the API serves it.
    ExploreFeedEntry signed(int n, String object, String signature) {
      final post = exploreMediaPost(n, contentType: 'video/mp4');
      post.post.media[0].url =
          'https://storage.googleapis.com/media/m/$object.mp4'
          '?X-Goog-Signature=$signature';
      return exploreEntryOf(post);
    }

    const clipA = '1000000000000000001';
    const clipB = '1000000000000000002';

    testWidgets('a cached link that has run out plays from a new one', (
      tester,
    ) async {
      ExploreFeedEntry at(String date) {
        final post = exploreMediaPost(1, contentType: 'video/mp4');
        post.post.media[0].url =
            'https://storage.googleapis.com/media/m/$clipA.mp4'
            '?X-Goog-Date=$date&X-Goog-Expires=1800';
        return exploreEntryOf(post);
      }

      final posts = _MockPosts();
      final fresh = at('20990101T000000Z');
      when(() => posts.getPost(any())).thenAnswer((_) async => fresh.post);

      await pumpTile(
        tester,
        at('20200101T000000Z'),
        autoplay: await settings(),
        posts: posts,
      );
      await tester.pumpAndSettle();

      expect(players.single.dataSource, fresh.tile.media.url);
      expect(players.single.value.isPlaying, isTrue);
    });

    group('a refresh that hands the tile a new URL', () {
      testWidgets('re-signed, the same clip keeps playing in its player', (
        tester,
      ) async {
        final usage = await settings();
        await pumpTile(tester, signed(1, clipA, 'one'), autoplay: usage);
        await tester.pumpAndSettle();
        final player = players.single;
        expect(player.value.isPlaying, isTrue);

        await pumpTile(tester, signed(1, clipA, 'two'), autoplay: usage);
        await tester.pumpAndSettle();
        expect(players, [player]);
        expect(player.disposed, isFalse);
        expect(player.value.isPlaying, isTrue);
        expect(find.byType(VideoPlayer), findsOneWidget);
      });

      testWidgets('another clip loads and plays at once, never a still that '
          'holds a slot', (tester) async {
        final usage = await settings();
        await pumpTile(tester, signed(1, clipA, 'one'), autoplay: usage);
        await tester.pumpAndSettle();
        final old = players.single;

        await pumpTile(tester, signed(1, clipB, 'one'), autoplay: usage);
        await tester.pumpAndSettle();
        expect(old.disposed, isTrue);
        expect(players, hasLength(2));
        final now = players.last;
        expect(now.dataSource, contains(clipB));
        expect(now.value.isPlaying, isTrue);
        expect(now.value.volume, 0);
        expect(find.byType(VideoPlayer), findsOneWidget);
      });

      testWidgets('re-signed, a clip loaded ahead keeps its player', (
        tester,
      ) async {
        final usage = await settings();
        // The first tile plays; the second, 700 dp below it, loads ahead.
        Future<void> pumpTwo(String signature) => pumpThemed(
          tester,
          BlocProvider<OnboardingBloc>.value(
            value: onboarding,
            child: FeedAutoplayScope(
              createController: create,
              child: BlocProvider<DataUsageCubit>.value(
                value: usage,
                child: ListView(
                  children: [
                    for (final (i, entry) in [
                      signed(1, clipA, signature),
                      signed(2, clipB, signature),
                    ].indexed) ...[
                      if (i > 0) const SizedBox(height: 700),
                      SizedBox(
                        height: 160,
                        child: ExploreFeedTile(
                          key: ValueKey(entry.tile.postId),
                          entry: entry,
                          onOpen: () {},
                          onLongPress: () {},
                        ),
                      ),
                    ],
                    const SizedBox(height: 2000),
                  ],
                ),
              ),
            ),
          ),
        );
        whenListen(
          onboarding,
          const Stream<OnboardingState>.empty(),
          initialState: const OnboardingState(),
        );
        await pumpTwo('one');
        await tester.pumpAndSettle();
        final ahead = players.singleWhere(
          (player) => player.dataSource.contains(clipB),
        );
        expect(ahead.value.isInitialized, isTrue);
        expect(ahead.value.isPlaying, isFalse);

        await pumpTwo('two');
        await tester.pumpAndSettle();
        expect(ahead.disposed, isFalse);
        expect(ahead.value.isInitialized, isTrue);
        expect(players, hasLength(2));
      });
    });

    testWidgets('a tile that goes lets its player go', (tester) async {
      await pumpTile(tester, video, autoplay: await settings());
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
      expect(players.single.disposed, isTrue);
    });
  });

  group('semantics and taps', () {
    testWidgets('a video is named for its author', (tester) async {
      final handle = tester.ensureSemantics();
      final entry = exploreEntryOf(
        exploreMediaPost(1, contentType: 'video/mp4'),
      );
      await pumpTile(tester, entry);
      expect(find.bySemanticsLabel('Open video by Ada'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('an image is named for its author', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpTile(tester, exploreEntryOf(exploreMediaPost(1)));
      expect(find.bySemanticsLabel('Open image by Ada'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('without a display name the handle names the author', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final entry = exploreEntryOf(
        exploreMediaPost(1, displayName: '  ', handle: 'ada_l'),
      );
      await pumpTile(tester, entry);
      expect(find.bySemanticsLabel('Open image by ada_l'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('without a name the label has no by clause', (tester) async {
      final handle = tester.ensureSemantics();
      final entry = exploreEntryOf(
        exploreMediaPost(1, displayName: '', handle: ''),
      );
      await pumpTile(tester, entry);
      expect(find.bySemanticsLabel('Open image'), findsOneWidget);
      handle.dispose();
    });

    testWidgets(
      'a tap keeps its click, a long press adds no haptic of its own',
      (tester) async {
        final calls = <String>[];
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method.startsWith('SystemSound') ||
                call.method.startsWith('HapticFeedback')) {
              calls.add(call.method);
            }
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );
        await pumpTile(tester, exploreEntryOf(exploreMediaPost(1)));
        await tester.tap(find.byKey(tileKey));
        expect(calls, ['SystemSound.play']);
        calls.clear();
        await tester.longPress(find.byKey(tileKey));
        expect(calls, isEmpty);
      },
    );

    testWidgets('it is a button; a tap opens, a long press long-presses', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      var opened = 0;
      var pressed = 0;
      await pumpTile(
        tester,
        exploreEntryOf(exploreMediaPost(1)),
        onOpen: () => opened++,
        onLongPress: () => pressed++,
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Open image by Ada')),
        isSemantics(
          label: 'Open image by Ada',
          isButton: true,
          hasTapAction: true,
          hasLongPressAction: true,
        ),
      );
      await tester.tap(find.byKey(tileKey));
      expect(opened, 1);
      expect(pressed, 0);
      await tester.longPress(find.byKey(tileKey));
      expect(pressed, 1);
      expect(opened, 1);
      handle.dispose();
    });
  });
}
