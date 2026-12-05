import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:dzeroth/features/settings/domain/data_usage.dart';
import 'package:dzeroth/features/settings/presentation/bloc/data_usage_cubit.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/shared/widgets/post/feed_autoplay.dart';
import 'package:dzeroth/shared/widgets/post/post_media.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../../support/fake_network_type_service.dart';
import '../../../support/fake_video_controller.dart';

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

  test('the choices read as on X', () {
    expect(AutoplayMedia.values.map((v) => v.label), [
      'Mobile data & Wi-Fi',
      'Wi-Fi only',
      'Never',
    ]);
  });
}
