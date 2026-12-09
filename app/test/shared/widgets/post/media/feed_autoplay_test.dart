import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:dzeroth/features/settings/domain/data_usage.dart';
import 'package:dzeroth/features/settings/presentation/bloc/data_usage_cubit.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/shared/widgets/post/media/feed_autoplay.dart';
import 'package:dzeroth/shared/widgets/post/media/post_media.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../../../support/fakes/fake_network_type_service.dart';
import '../../../../support/fakes/fake_video_controller.dart';

/// Feed autoplay as on X: the clip most on screen plays muted and looped, one
/// at a time; GIFs on screen animate; settings, reduced motion, hidden tabs
/// and covered routes start nothing.

class _Store implements DataUsageStore {
  _Store(this.values);

  final Map<String, String> values;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;
}

/// Every player autoplay asked for, newest last.
class _Players {
  final all = <FakeVideoController>[];
  bool fail = false;

  /// Clips (by name) whose loading waits for their completer.
  final loading = <String, Completer<void>>{};

  VideoPlayerController create(Uri url) {
    final name = url.pathSegments.last.split('.').first;
    final player = FakeVideoController(
      url,
      fails: fail,
      loaded: loading[name]?.future,
    );
    all.add(player);
    return player;
  }

  /// Every player made for [name].
  Iterable<FakeVideoController> made(String name) =>
      all.where((player) => player.dataSource.contains('/$name.'));

  FakeVideoController? of(String name) {
    for (final player in all.reversed) {
      if (player.dataSource.contains('/$name.')) return player;
    }
    return null;
  }

  bool playing(String name) => of(name)?.value.isPlaying ?? false;
}

common.MediaRef _video(String name, {int labels = 0}) => common.MediaRef(
  url: 'https://cdn.example/$name.mp4',
  width: 1280,
  height: 720,
  contentType: 'video/mp4',
  videoLabels: labels,
);

const _still = 'https://cdn.example/g_t.jpg';
const _full = 'https://cdn.example/g.gif';

final _gif = common.MediaRef(
  url: _full,
  thumbUrl: _still,
  width: 320,
  height: 240,
  contentType: 'image/gif',
);

/// A clip tile of the Explore grid's group, keyed by [name]: it loads its
/// clip through the app's coordinator, as the grid's tiles do.
class _GridTile extends StatefulWidget {
  _GridTile(this.name, {this.seed = 0}) : super(key: ValueKey('grid-$name'));

  final String name;
  final int seed;

  @override
  State<_GridTile> createState() => _GridTileState();
}

class _GridTileState extends State<_GridTile>
    with AutoplayTileState<_GridTile> {
  VideoPlayerController? _player;
  bool _active = false;

  @override
  int get autoplayGroup => kGridAutoplayGroup;

  @override
  Object? get autoplayKey => widget.name;

  @override
  int get autoplaySeed => widget.seed;

  @override
  AutoplayKind get autoplayKind => AutoplayKind.video;

  @override
  bool get canAutoplay => autoplaySettingAllows;

  @override
  bool get canPreload => _player == null;

  @override
  bool get hasAutoplayController => _player != null;

  @override
  void preload() {
    if (_player == null) _load();
  }

  @override
  void setAutoplay(bool on) {
    _active = on;
    final player = _player;
    if (!on) {
      player?.pause();
    } else if (player == null) {
      _load();
    } else if (player.value.isInitialized) {
      player.play();
    }
  }

  @override
  void release() {
    final player = _player;
    _player = null;
    player?.dispose();
  }

  Future<void> _load() async {
    final player = _player = autoplay!.controllerFor(
      'https://cdn.example/${widget.name}.mp4',
    );
    await player.initialize();
    if (player != _player) return;
    await player.setLooping(true);
    await player.setVolume(0);
    if (_active) await player.play();
  }

  @override
  void dispose() {
    _player?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    watchAutoplay(context);
    return const SizedBox.expand();
  }
}

Set<String> _urls(WidgetTester tester) => {
  for (final image in tester.widgetList<CachedNetworkImage>(
    find.byType(CachedNetworkImage),
  ))
    image.imageUrl,
};

void main() {
  late _Players players;
  late ScrollController scroll;

  setUp(() {
    players = _Players();
    scroll = ScrollController();
  });

  tearDown(() => scroll.dispose());

  /// The saved Data usage choices, read.
  Future<DataUsageCubit> settings(
    WidgetTester tester, {
    Map<String, String> saved = const {},
    bool metered = false,
    bool load = true,
  }) async {
    final network = FakeNetworkTypeService(metered: metered);
    final cubit = DataUsageCubit(_Store({...saved}), network);
    addTearDown(() async {
      await cubit.close();
      network.dispose();
    });
    if (load) await cubit.load();
    return cubit;
  }

  /// A 400 x 800 feed of [refs], each followed by 400 dp of other content: a
  /// 16:9 clip is 225 dp tall, so the second item starts at 625.
  /// Like Home, it builds a screen ahead. [gap]: the other content after
  /// each item.
  Widget feed(
    List<common.MediaRef> refs, {
    bool hiddenTab = false,
    double gap = 400,
  }) {
    Widget list = ListView(
      controller: scroll,
      scrollCacheExtent: const ScrollCacheExtent.viewport(1),
      children: [
        for (final (i, ref) in refs.indexed)
          Padding(
            padding: EdgeInsets.only(bottom: gap),
            child: PostMedia(postId: 'p$i', media: [ref]),
          ),
        const SizedBox(height: 2000),
      ],
    );
    if (hiddenTab) list = TickerMode(enabled: false, child: list);
    return Scaffold(body: list);
  }

  Future<void> pumpFeed(
    WidgetTester tester,
    List<common.MediaRef> refs, {
    DataUsageCubit? cubit,
    bool noSettings = false,
    bool reduceMotion = false,
    bool hiddenTab = false,
    double gap = 400,
  }) async {
    tester.view
      ..physicalSize = const Size(400, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final usage = noSettings ? null : cubit ?? await settings(tester);
    final page = feed(refs, hiddenTab: hiddenTab, gap: gap);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, app) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(disableAnimations: reduceMotion),
          child: FeedAutoplayScope(
            createController: players.create,
            child: app!,
          ),
        ),
        home: usage == null
            ? page
            : BlocProvider<DataUsageCubit>.value(value: usage, child: page),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('videos', () {
    testWidgets('the clip most on screen plays muted and looped, one at a '
        'time, and the next one on screen loads without playing', (
      tester,
    ) async {
      await pumpFeed(tester, [_video('a'), _video('b')]);
      // b is 78% on screen too, but only one clip plays; b loads so it can
      // start the moment it is the one most on screen, and keeps its poster
      // and play button until then.
      expect(players.all, hasLength(2));
      final b = players.of('b')!;
      expect(b.value.isInitialized, isTrue);
      expect(b.value.isPlaying, isFalse);
      final a = players.of('a')!;
      expect(a.value.isPlaying, isTrue);
      expect(a.value.volume, 0);
      expect(a.value.isLooping, isTrue);
      expect(find.byType(VideoPlayer), findsOneWidget);
      expect(find.byTooltip('Unmute video'), findsOneWidget);
      // The time left shows on the clip.
      expect(find.text('0:12'), findsOneWidget);
    });

    testWidgets('scrolling hands playback to the next clip and drops the one '
        'that left', (tester) async {
      await pumpFeed(tester, [_video('a'), _video('b')]);
      final a = players.of('a')!;
      scroll.jumpTo(400);
      await tester.pumpAndSettle();
      expect(a.value.isPlaying, isFalse);
      expect(a.disposed, isTrue);
      expect(players.playing('b'), isTrue);
      // The clip that loaded ahead plays; it is not loaded again.
      expect(players.made('b'), hasLength(1));
    });

    testWidgets('a clip under half on screen pauses', (tester) async {
      await pumpFeed(tester, [_video('a')]);
      scroll.jumpTo(150); // 75 of 225 dp left
      await tester.pumpAndSettle();
      expect(players.playing('a'), isFalse);
      expect(players.of('a')!.disposed, isFalse);
      scroll.jumpTo(0);
      await tester.pumpAndSettle();
      expect(players.playing('a'), isTrue);
      expect(players.all, hasLength(1));
    });

    testWidgets('a clip starts under a slow drag, as on X', (tester) async {
      await pumpFeed(tester, [_video('a'), _video('b')]);
      final drag = await tester.startGesture(const Offset(200, 400));
      // 200 dp a second: a slides under half, b is fully on screen.
      for (var i = 0; i < 10; i++) {
        await drag.moveBy(const Offset(0, -20));
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(players.playing('a'), isFalse);
      expect(players.playing('b'), isTrue);
      expect(players.made('b'), hasLength(1));
      await drag.up();
      await tester.pumpAndSettle();
      expect(players.playing('b'), isTrue);
    });

    testWidgets('a fast swipe starts nothing new; the clip starts once the '
        'finger holds still', (tester) async {
      await pumpFeed(tester, [_video('a'), _video('b')]);
      final drag = await tester.startGesture(const Offset(200, 400));
      // 5000 dp a second.
      for (var i = 0; i < 5; i++) {
        await drag.moveBy(const Offset(0, -80));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(players.playing('a'), isFalse);
      expect(players.playing('b'), isFalse);
      // b loaded on the way, so it is ready.
      expect(players.of('b')!.value.isInitialized, isTrue);

      await tester.pump(const Duration(milliseconds: 200));
      expect(players.playing('b'), isTrue);
      expect(players.made('b'), hasLength(1));
      await drag.up();
      await tester.pumpAndSettle();
    });

    testWidgets('nothing new starts while a fling is fast', (tester) async {
      await pumpFeed(tester, [_video('a'), _video('b')]);
      await tester.fling(find.byType(ListView), const Offset(0, -300), 4000);
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(players.playing('a'), isFalse);
        expect(players.playing('b'), isFalse);
      }
      await tester.pumpAndSettle();
    });

    testWidgets('a clip that comes on screen while the list is moving loads '
        'before it plays', (tester) async {
      await pumpFeed(tester, [_video('a'), _video('b'), _video('c')]);
      expect(players.of('c'), isNull);
      final drag = await tester.startGesture(const Offset(200, 600));
      for (var i = 0; i < 12; i++) {
        await drag.moveBy(const Offset(0, -80));
        await tester.pump(const Duration(milliseconds: 16));
      }
      // a and b have left the screen; c (at 1250) is on it.
      final c = players.of('c')!;
      expect(c.value.isInitialized, isTrue);
      expect(c.value.isPlaying, isFalse);
      expect(players.of('b')!.disposed, isTrue);
      await drag.up();
      await tester.pumpAndSettle();
    });

    group('the next clip below the screen', () {
      // With a 700 dp gap, b starts at 925: 125 dp under the 800 dp screen.
      testWidgets('loads before any of it shows, and plays at once when '
          'scrolled in', (tester) async {
        await pumpFeed(tester, [_video('a'), _video('b')], gap: 700);
        expect(players.playing('a'), isTrue);
        final b = players.of('b')!;
        expect(b.value.isInitialized, isTrue);
        expect(b.value.isPlaying, isFalse);

        scroll.jumpTo(800);
        await tester.pump();
        await tester.pump();
        expect(players.playing('b'), isTrue);
        expect(players.made('b'), hasLength(1));
      });

      testWidgets('is not loaded more than a screen below', (tester) async {
        // b starts at 1825: over a screen under the 800 dp screen.
        await pumpFeed(tester, [_video('a'), _video('b')], gap: 1600);
        expect(players.of('b'), isNull);
        // Within a screen of the visible area now (still off screen).
        scroll.jumpTo(300);
        await tester.pumpAndSettle();
        expect(players.of('b')!.value.isPlaying, isFalse);
        expect(players.of('b')!.disposed, isFalse);
        // Back up: out of reach again, dropped.
        scroll.jumpTo(0);
        await tester.pumpAndSettle();
        expect(players.of('b')!.disposed, isTrue);
      });

      testWidgets('is dropped once its route is covered', (tester) async {
        await pumpFeed(tester, [_video('a'), _video('b')], gap: 700);
        final b = players.of('b')!;
        expect(b.disposed, isFalse);
        unawaited(
          tester
              .state<NavigatorState>(find.byType(Navigator))
              .push(
                MaterialPageRoute<void>(builder: (_) => const Text('cover')),
              ),
        );
        await tester.pumpAndSettle();
        expect(b.disposed, isTrue);
      });

      testWidgets('waits behind Data saver', (tester) async {
        final usage = await settings(
          tester,
          saved: {DataUsageCubit.dataSaverKey: 'true'},
        );
        await pumpFeed(
          tester,
          [_video('a'), _video('b')],
          gap: 700,
          cubit: usage,
        );
        expect(players.all, isEmpty);
      });
    });

    testWidgets('a clip still loading when it is picked plays as soon as it '
        'has loaded', (tester) async {
      final loading = players.loading['b'] = Completer<void>();
      await pumpFeed(tester, [_video('a'), _video('b')]);
      expect(players.of('b')!.value.isInitialized, isFalse);
      scroll.jumpTo(400);
      await tester.pumpAndSettle();
      expect(players.playing('b'), isFalse);

      loading.complete();
      await tester.pumpAndSettle();
      expect(players.playing('b'), isTrue);
      expect(players.made('b'), hasLength(1));
    });

    testWidgets('the sound button unmutes this clip and the next ones', (
      tester,
    ) async {
      await pumpFeed(tester, [_video('a'), _video('b')]);
      await tester.tap(find.byTooltip('Unmute video'));
      await tester.pump();
      expect(players.of('a')!.value.volume, 1);
      expect(find.byTooltip('Mute video'), findsOneWidget);
      scroll.jumpTo(400);
      await tester.pumpAndSettle();
      expect(players.of('b')!.value.volume, 1);
    });

    testWidgets('a tap opens the viewer and the clip pauses under it', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(400, 800)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final usage = await settings(tester);
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => BlocProvider<DataUsageCubit>.value(
              value: usage,
              child: feed([_video('a')]),
            ),
          ),
          GoRoute(
            path: '/post/:id/photo/:index',
            builder: (_, state) => Text('viewer ${state.pathParameters['id']}'),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig: router,
          builder: (_, app) =>
              FeedAutoplayScope(createController: players.create, child: app!),
        ),
      );
      await tester.pumpAndSettle();
      expect(players.playing('a'), isTrue);

      await tester.tap(find.byTooltip('Play video'));
      await tester.pumpAndSettle();
      expect(find.text('viewer p0'), findsOneWidget);
      expect(players.playing('a'), isFalse);

      router.pop();
      await tester.pumpAndSettle();
      expect(players.playing('a'), isTrue);
    });

    testWidgets('a clip that cannot load keeps its poster and play button', (
      tester,
    ) async {
      players.fail = true;
      await pumpFeed(tester, [_video('a')]);
      expect(find.byTooltip('Play video'), findsOneWidget);
      expect(find.byTooltip('Retry video'), findsNothing);
      // Not retried over and over.
      scroll.jumpTo(10);
      await tester.pumpAndSettle();
      expect(players.all, hasLength(1));
    });

    testWidgets('a failed clip retries after scrolling off screen and back', (
      tester,
    ) async {
      players.fail = true;
      await pumpFeed(tester, [_video('a')]);
      expect(players.playing('a'), isFalse);
      expect(players.made('a'), hasLength(1));

      // Scroll completely off screen so release() clears transient failure.
      players.fail = false;
      scroll.jumpTo(500);
      await tester.pumpAndSettle();
      scroll.jumpTo(0);
      await tester.pumpAndSettle();
      expect(players.playing('a'), isTrue);
      expect(players.made('a'), hasLength(2));
    });

    testWidgets('a runtime player error drops the broken controller and '
        'recovers after scrolling away and back', (tester) async {
      await pumpFeed(tester, [_video('a')]);
      final first = players.of('a')!;
      expect(first.value.isPlaying, isTrue);

      first.value = const VideoPlayerValue.erroneous('MediaCodec error');
      await tester.pumpAndSettle();
      expect(first.disposed, isTrue);
      expect(players.playing('a'), isFalse);

      // Scrolling off screen and back recovers with a fresh controller.
      scroll.jumpTo(500);
      await tester.pumpAndSettle();
      scroll.jumpTo(0);
      await tester.pumpAndSettle();
      expect(players.playing('a'), isTrue);
      expect(players.made('a'), hasLength(2));
    });

    testWidgets('partially visible paused feed clips are evicted to keep '
        'active decoders within the pool cap', (tester) async {
      // Short gap (50 dp) so a (225 dp), b (at 275), c (at 550) are all on
      // the 800 dp screen together.
      await pumpFeed(tester, [_video('a'), _video('b'), _video('c')], gap: 50);
      expect(players.playing('a'), isTrue);
      // Scroll so a is <50% visible (still on screen!), b is 100% visible,
      // and c is on screen below b.
      scroll.jumpTo(150);
      await tester.pumpAndSettle();
      expect(players.playing('b'), isTrue);
      final live = players.all.where((p) => !p.disposed).toList();
      expect(live.length, lessThanOrEqualTo(kFeedAutoplayMaxControllers));
      expect(players.of('a')!.disposed, isTrue);
    });

    testWidgets('backgrounding the app releases feed controllers and resuming '
        'restarts playback', (tester) async {
      await pumpFeed(tester, [_video('a'), _video('b')]);
      final a = players.of('a')!;
      final b = players.of('b')!;
      expect(a.value.isPlaying, isTrue);
      expect(b.disposed, isFalse);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pumpAndSettle();
      expect(a.disposed, isTrue);
      expect(b.disposed, isTrue);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(players.playing('a'), isTrue);
    });

    testWidgets('scrolling still triggers autoplay after ScrollController is '
        'replaced', (tester) async {
      tester.view
        ..physicalSize = const Size(400, 800)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final usage = await settings(tester);
      final controller1 = ScrollController();
      final controller2 = ScrollController();
      addTearDown(controller1.dispose);
      addTearDown(controller2.dispose);
      final current = ValueNotifier<ScrollController>(controller1);
      addTearDown(current.dispose);

      await tester.pumpWidget(
        MaterialApp(
          builder: (_, app) =>
              FeedAutoplayScope(createController: players.create, child: app!),
          home: BlocProvider<DataUsageCubit>.value(
            value: usage,
            child: Scaffold(
              body: ValueListenableBuilder<ScrollController>(
                valueListenable: current,
                builder: (_, ctrl, _) => ListView(
                  controller: ctrl,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 400),
                      child: PostMedia(postId: 'p0', media: [_video('a')]),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 400),
                      child: PostMedia(postId: 'p1', media: [_video('b')]),
                    ),
                    const SizedBox(height: 2000),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(players.playing('a'), isTrue);

      // Swap the ScrollController (replacing ScrollPosition, as HomeTabsView
      // does when switching tabs).
      current.value = controller2;
      await tester.pumpAndSettle();

      controller2.jumpTo(400);
      await tester.pumpAndSettle();
      expect(players.playing('a'), isFalse);
      expect(players.playing('b'), isTrue);
    });

    testWidgets('a sensitive clip waits until it is shown', (tester) async {
      await pumpFeed(tester, [_video('a', labels: 2)]);
      expect(players.all, isEmpty);
      await tester.tap(find.text('Show video'));
      await tester.pumpAndSettle();
      expect(players.playing('a'), isTrue);
    });

    testWidgets('a pinned Community clip autoplays in its own player', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(400, 800)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final usage = await settings(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: FeedAutoplayScope(
            createController: players.create,
            child: BlocProvider<DataUsageCubit>.value(
              value: usage,
              child: Scaffold(
                body: ListView(
                  children: [
                    PostMedia(
                      postId: 'p0',
                      communityReferenceStyle: true,
                      media: [_video('a')],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(players.playing('a'), isTrue);
      expect(players.of('a')!.value.volume, 0);
    });
  });

  group('nothing starts', () {
    final cases =
        <String, Future<DataUsageCubit?> Function(WidgetTester tester)>{
          'with Data saver on': (tester) =>
              settings(tester, saved: {'data_saver': 'true'}),
          'with Autoplay set to Never': (tester) =>
              settings(tester, saved: {'autoplay_media': 'never'}),
          'with Wi-Fi only on mobile data': (tester) => settings(
            tester,
            saved: {'autoplay_media': 'wifi_only'},
            metered: true,
          ),
          'before the saved choice is read': (tester) =>
              settings(tester, load: false),
        };
    for (final MapEntry(key: name, value: make) in cases.entries) {
      testWidgets(name, (tester) async {
        addTearDown(() => tester.takeException());
        await pumpFeed(tester, [_video('a'), _gif], cubit: await make(tester));
        expect(players.all, isEmpty);
        expect(_urls(tester), isNot(contains(_full)));
      });
    }

    testWidgets('without the Data usage settings', (tester) async {
      addTearDown(() => tester.takeException());
      await pumpFeed(tester, [_video('a'), _gif], noSettings: true);
      expect(players.all, isEmpty);
      expect(_urls(tester), isNot(contains(_full)));
    });

    testWidgets('with reduced motion', (tester) async {
      addTearDown(() => tester.takeException());
      await pumpFeed(tester, [_video('a'), _gif], reduceMotion: true);
      expect(players.all, isEmpty);
      expect(_urls(tester), isNot(contains(_full)));
    });

    testWidgets('in a hidden tab', (tester) async {
      addTearDown(() => tester.takeException());
      await pumpFeed(tester, [_video('a'), _gif], hiddenTab: true);
      expect(players.all, isEmpty);
      expect(_urls(tester), isNot(contains(_full)));
    });

    testWidgets('a Wi-Fi only choice still plays on Wi-Fi', (tester) async {
      await pumpFeed(tester, [
        _video('a'),
      ], cubit: await settings(tester, saved: {'autoplay_media': 'wifi_only'}));
      expect(players.playing('a'), isTrue);
    });
  });

  group('GIFs', () {
    testWidgets('a GIF on screen animates and stops once off screen', (
      tester,
    ) async {
      addTearDown(() => tester.takeException());
      await pumpFeed(tester, [_gif]);
      expect(_urls(tester), contains(_full));
      expect(find.byIcon(Icons.play_arrow_rounded), findsNothing);
      scroll.jumpTo(500);
      await tester.pumpAndSettle();
      expect(_urls(tester), isNot(contains(_full)));
    });

    testWidgets('a GIF the viewer stopped stays still until it has left the '
        'screen', (tester) async {
      addTearDown(() => tester.takeException());
      await pumpFeed(tester, [_gif]);
      await tester.tap(find.byType(PostMedia));
      await tester.pumpAndSettle();
      expect(_urls(tester), {_still});
      scroll.jumpTo(20);
      await tester.pumpAndSettle();
      expect(_urls(tester), {_still}, reason: 'still on screen');

      scroll.jumpTo(500);
      await tester.pumpAndSettle();
      scroll.jumpTo(0);
      await tester.pumpAndSettle();
      expect(_urls(tester), contains(_full));
    });

    testWidgets('a GIF and a clip play together', (tester) async {
      addTearDown(() => tester.takeException());
      await pumpFeed(tester, [_gif, _video('a')]);
      // The GIF is 300 dp tall, so the clip starts at 700.
      scroll.jumpTo(100);
      await tester.pumpAndSettle();
      expect(_urls(tester), contains(_full));
      expect(players.playing('a'), isTrue);
    });
  });

  group('the grid group', () {
    /// A 400 x 800 list of rows of three 133 dp wide tiles, [rowHeight] tall
    /// (or [rowHeights], row by row),
    /// touching: each name is a grid clip, '' a photo. [after]: more list
    /// below the rows. [hidden]: the rows sit in a hidden tab. [before]:
    /// widgets above the rows.
    Future<void> pumpGrid(
      WidgetTester tester,
      List<List<String>> rows, {
      double rowHeight = 200,
      List<double>? rowHeights,
      double after = 2000,
      List<Widget> before = const [],
      bool hidden = false,
      int seed = 0,
    }) async {
      tester.view
        ..physicalSize = const Size(400, 800)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final usage = await settings(tester);
      Widget grid = Column(
        children: [
          for (final (r, row) in rows.indexed)
            SizedBox(
              height: rowHeights?[r] ?? rowHeight,
              child: Row(
                children: [
                  for (final name in row)
                    Expanded(
                      child: name.isEmpty
                          ? const SizedBox.expand()
                          : _GridTile(name, seed: seed),
                    ),
                ],
              ),
            ),
        ],
      );
      if (hidden) grid = TickerMode(enabled: false, child: grid);
      await tester.pumpWidget(
        MaterialApp(
          home: FeedAutoplayScope(
            createController: players.create,
            child: BlocProvider<DataUsageCubit>.value(
              value: usage,
              child: Scaffold(
                body: ListView(
                  controller: scroll,
                  scrollCacheExtent: const ScrollCacheExtent.viewport(1),
                  children: [
                    ...before,
                    grid,
                    SizedBox(height: after),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Rect rectOf(WidgetTester tester, String name) =>
        tester.getRect(find.byKey(ValueKey('grid-$name')));

    bool neighbours(WidgetTester tester, String a, String b) =>
        rectOf(tester, a).inflate(8).overlaps(rectOf(tester, b).inflate(8));

    Set<String> playingOf(Iterable<String> names) => {
      for (final name in names)
        if (players.playing(name)) name,
    };

    /// The clips loaded and not playing.
    Set<String> aheadOf(Iterable<String> names) => {
      for (final name in names)
        if (players.of(name) case final player?
            when !player.disposed &&
                player.value.isInitialized &&
                !player.value.isPlaying)
          name,
    };

    // Five rows of three clips: four rows on screen, the fifth just below.
    final five = [
      for (var r = 0; r < 5; r++) [for (var c = 0; c < 3; c++) 'v$r$c'],
    ];
    final names = five.expand((row) => row).toList();

    testWidgets('two clips play, never two neighbours, diagonals included, '
        'and one more loads ahead away from them', (tester) async {
      await pumpGrid(tester, five);
      final playing = playingOf(names);
      expect(playing, hasLength(2));
      final [a, b] = playing.toList();
      expect(neighbours(tester, a, b), isFalse);
      for (final name in playing) {
        expect(players.of(name)!.value.volume, 0);
        expect(players.of(name)!.value.isLooping, isTrue);
      }
      // Two playing and one loading: three players in all.
      expect(players.all, hasLength(3));
      final ahead = aheadOf(names);
      expect(ahead, hasLength(1));
      // It touches neither playing clip when some clip does not.
      bool apart(String name) =>
          !playing.contains(name) &&
          playing.every((other) => !neighbours(tester, name, other));
      if (names.any(apart)) expect(apart(ahead.single), isTrue);
    });

    testWidgets('the same posts pick the same clips', (tester) async {
      await pumpGrid(tester, five);
      final first = playingOf(names);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      players.all.clear();
      await pumpGrid(tester, five);
      expect(playingOf(names), first);
    });

    group('a seed per Explore visit', () {
      // A 2 x 2 block, all on screen and all touching: the one that plays is
      // the first in the draw.
      const block = ['s1', 's2', 's3', 's4'];
      String firstFor(int seed) => block.reduce(
        (a, b) =>
            autoplayDrawRank(a, seed: seed) <= autoplayDrawRank(b, seed: seed)
            ? a
            : b,
      );
      final rows = [
        [block[0], block[1], ''],
        [block[2], block[3], ''],
      ];

      testWidgets('the same seed picks the same clip', (tester) async {
        await pumpGrid(tester, rows, seed: 7);
        final first = playingOf(block);
        expect(first, {firstFor(7)});
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
        players.all.clear();
        await pumpGrid(tester, rows, seed: 7);
        expect(playingOf(block), first);
      });

      testWidgets('another seed can pick another clip', (tester) async {
        const one = 1;
        final other = [for (var seed = 2; seed < 200; seed++) seed]
            .firstWhere((seed) => firstFor(seed) != firstFor(one));
        await pumpGrid(tester, rows, seed: one);
        final picked = playingOf(block);
        expect(picked, {firstFor(one)});
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
        players.all.clear();
        await pumpGrid(tester, rows, seed: other);
        expect(playingOf(block), {firstFor(other)});
        expect(playingOf(block), isNot(picked));
      });

      test('a seed reorders the draw and holds it still', () {
        expect(autoplayDrawRank('x', seed: 0), autoplayDrawRank('x'));
        expect(autoplayDrawRank('x', seed: 5), autoplayDrawRank('x', seed: 5));
        expect({
          for (var s = 0; s < 20; s++) autoplayDrawRank('x', seed: s),
        }, hasLength(20));
      });
    });

    testWidgets('equal clips are drawn in the order of their names, not '
        'from the top left', (tester) async {
      // A 2 x 2 block, all on screen and all touching: one plays, the first
      // in the draw. The names go in so that it sits bottom-right.
      final drawn = ['k1', 'k2', 'k3', 'k4']
        ..sort((a, b) => autoplayDrawRank(b).compareTo(autoplayDrawRank(a)));
      await pumpGrid(tester, [
        [drawn[0], drawn[1], ''],
        [drawn[2], drawn[3], ''],
      ]);
      expect(playingOf(drawn), {drawn[3]});
    });

    testWidgets('the clip most on screen takes the first slot whatever the '
        'draw', (tester) async {
      // x is all on screen; y and z, below it, 60%. All three touch, so one
      // plays, and x is last in the draw.
      final drawn = ['m1', 'm2', 'm3']
        ..sort((a, b) => autoplayDrawRank(a).compareTo(autoplayDrawRank(b)));
      final [y, z, x] = drawn;
      await pumpGrid(
        tester,
        [
          [x, '', ''],
          [y, z, ''],
        ],
        before: [const SizedBox(height: 480)],
      );
      expect(playingOf(drawn), {x});
    });

    testWidgets('a clip that plays keeps its slot while half of it shows, '
        'even when a waiting one shows more', (tester) async {
      // a and b play; q, below the screen, loads ahead. Scrolled by 100, a
      // shows 75%, q all of it: q waits.
      await pumpGrid(
        tester,
        [
          ['a', '', ''],
          ['', '', 'b'],
          ['q', '', ''],
        ],
        rowHeights: [400, 400, 100],
      );
      expect(playingOf(['a', 'b', 'q']), {'a', 'b'});
      scroll.jumpTo(100);
      await tester.pumpAndSettle();
      expect(playingOf(['a', 'b', 'q']), {'a', 'b'});
      expect(players.of('q')!.value.isInitialized, isTrue);
    });

    group('the first clip leaves room for a second', () {
      // The phone's layout: clips at r1c1 and r1c2 (side by side), r2c1 (the
      // middle, touching all three others) and r3c2; photos elsewhere. Two
      // pairs do not touch: r1c1 + r3c2 and r1c2 + r3c2.
      final pool = ['e1', 'e2', 'e3', 'e4']
        ..sort((a, b) => autoplayDrawRank(a).compareTo(autoplayDrawRank(b)));
      for (var first = 0; first < pool.length; first++) {
        testWidgets('two clips that do not touch play with the middle one '
            '${first + 1}${first == 0 ? 'st' : 'th'} in the draw', (
          tester,
        ) async {
          final middle = pool[first];
          final [a, b, d] = [
            for (final name in pool)
              if (name != middle) name,
          ];
          await pumpGrid(tester, [
            ['', '', ''],
            ['', a, b],
            ['', middle, ''],
            ['', '', d],
          ]);
          final playing = playingOf(pool);
          expect(playing, hasLength(2));
          final [x, y] = playing.toList();
          expect(neighbours(tester, x, y), isFalse);
          expect(playing, isNot(contains(middle)));
        });
      }

      testWidgets('two clips apart play whatever the seed', (tester) async {
        for (var seed = 1; seed <= 6; seed++) {
          await pumpGrid(tester, [
            ['', '', ''],
            ['', 'e1', 'e2'],
            ['', 'e3', ''],
            ['', '', 'e4'],
          ], seed: seed);
          final playing = playingOf(pool);
          expect(playing, hasLength(2), reason: 'seed $seed');
          final [x, y] = playing.toList();
          expect(neighbours(tester, x, y), isFalse, reason: 'seed $seed');
          await tester.pumpWidget(const SizedBox());
          await tester.pumpAndSettle();
          players.all.clear();
        }
      });

      testWidgets('with three clips that all touch, one still plays', (
        tester,
      ) async {
        await pumpGrid(tester, [
          ['a', 'b', ''],
          ['c', '', ''],
        ]);
        expect(playingOf(['a', 'b', 'c']), hasLength(1));
      });

      testWidgets('a playing clip is not stopped to make a pair', (
        tester,
      ) async {
        // m plays alone; x and y, below it, touch m but not each other.
        await pumpGrid(
          tester,
          [
            ['', 'm', ''],
            ['x', '', 'y'],
          ],
          before: [const SizedBox(height: 650)],
        );
        expect(playingOf(['m', 'x', 'y']), {'m'});
        scroll.jumpTo(300);
        await tester.pumpAndSettle();
        expect(playingOf(['m', 'x', 'y']), {'m'});
        expect(players.made('m'), hasLength(1));
      });
    });

    testWidgets('with only neighbours to choose from, one clip plays', (
      tester,
    ) async {
      // A 2 x 2 block: every two of them touch, across a corner too.
      await pumpGrid(tester, [
        ['a', 'b', ''],
        ['c', 'd', ''],
      ]);
      expect(playingOf(['a', 'b', 'c', 'd']), hasLength(1));
    });

    testWidgets('clips that play keep playing across small scrolls', (
      tester,
    ) async {
      await pumpGrid(tester, five);
      final playing = playingOf(names);
      for (final offset in [20.0, 40.0, 60.0, 30.0, 0.0]) {
        scroll.jumpTo(offset);
        await tester.pumpAndSettle();
        expect(playingOf(names), playing, reason: 'at $offset');
      }
      for (final name in playing) {
        expect(players.made(name), hasLength(1));
      }
    });

    testWidgets('a clip that scrolls away hands its slot to one that does '
        'not touch the other', (tester) async {
      // a top-left; b and n touch (across a corner); c far below.
      await pumpGrid(tester, [
        ['a', '', ''],
        ['', '', ''],
        ['', '', 'b'],
        ['', 'n', ''],
        ['', '', ''],
        ['c', '', ''],
      ]);
      final first = playingOf(['a', 'b', 'n', 'c']);
      expect(first, hasLength(2));
      expect(first, contains('a'));
      final kept = first.firstWhere((name) => name != 'a');

      scroll.jumpTo(400);
      await tester.pumpAndSettle();
      expect(players.of('a')!.disposed, isTrue);
      expect(playingOf(['a', 'b', 'n', 'c']), {kept, 'c'});
      // c loaded ahead (the one clip apart from both), so it was not loaded
      // again.
      expect(players.made('c'), hasLength(1));
    });

    testWidgets('a fast swipe starts no grid clip; they start once the '
        'finger holds still', (tester) async {
      await pumpGrid(tester, [
        ['a', '', ''],
        ['', '', ''],
        ['', '', 'b'],
        ['', '', ''],
        ['', '', ''],
        ['c', '', ''],
        ['', '', ''],
        ['', '', 'd'],
      ]);
      expect(playingOf(['a', 'b']), {'a', 'b'});
      final drag = await tester.startGesture(const Offset(200, 700));
      for (var i = 0; i < 5; i++) {
        await drag.moveBy(const Offset(0, -200));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(playingOf(['a', 'b', 'c', 'd']), isEmpty);

      await tester.pump(const Duration(milliseconds: 200));
      expect(playingOf(['c', 'd']), {'c', 'd'});
      await drag.up();
      await tester.pumpAndSettle();
    });

    testWidgets('the next clip within a screen below loads, and is dropped '
        'out of reach', (tester) async {
      // c starts at 1800: over a screen under the 800 dp screen.
      await pumpGrid(tester, [
        ['a', '', ''],
        ['', '', ''],
        ['', '', 'b'],
        for (var i = 0; i < 6; i++) ['', '', ''],
        ['', 'c', ''],
      ]);
      expect(players.of('c'), isNull);
      scroll.jumpTo(300);
      await tester.pumpAndSettle();
      final c = players.of('c')!;
      expect(c.value.isInitialized, isTrue);
      expect(c.value.isPlaying, isFalse);
      scroll.jumpTo(0);
      await tester.pumpAndSettle();
      expect(c.disposed, isTrue);
    });

    testWidgets('grid clips do not take the feed clip slot', (tester) async {
      await pumpGrid(
        tester,
        [
          ['a', '', 'b'],
        ],
        before: [
          PostMedia(postId: 'p0', media: [_video('x')]),
        ],
      );
      expect(playingOf(['x', 'a', 'b']), {'x', 'a', 'b'});
    });

    testWidgets('the feed still plays one clip at a time beside a hidden '
        'grid', (tester) async {
      await pumpGrid(
        tester,
        [
          ['a', '', 'b'],
        ],
        hidden: true,
        before: [
          PostMedia(postId: 'p0', media: [_video('x')]),
          PostMedia(postId: 'p1', media: [_video('y')]),
        ],
      );
      expect(playingOf(['x', 'y']), {'x'});
      expect(players.of('a'), isNull);
      expect(players.of('b'), isNull);
    });

    testWidgets('the mini-player stops grid clips', (tester) async {
      await pumpGrid(tester, [
        ['a', '', 'b'],
      ]);
      expect(playingOf(['a', 'b']), {'a', 'b'});
      final autoplay = FeedAutoplayScope.maybeOf(
        tester.element(find.byType(_GridTile).first),
      )!;
      autoplay.suspended = true;
      await tester.pumpAndSettle();
      expect(playingOf(['a', 'b']), isEmpty);
      autoplay.suspended = false;
      await tester.pumpAndSettle();
      expect(playingOf(['a', 'b']), {'a', 'b'});
    });

    testWidgets('leaving the screen lets every grid player go', (tester) async {
      await pumpGrid(tester, five);
      expect(players.all, isNotEmpty);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      expect(players.all.where((player) => !player.disposed), isEmpty);
    });
  });

  test('the choices read as on X', () {
    expect(AutoplayMedia.values.map((v) => v.label), [
      'Mobile data & Wi-Fi',
      'Wi-Fi only',
      'Never',
    ]);
  });
}
