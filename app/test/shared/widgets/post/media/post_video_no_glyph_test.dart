import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/features/settings/presentation/bloc/data_usage_cubit.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/shared/widgets/post/media/feed_autoplay.dart';
import 'package:dzeroth/shared/widgets/post/media/post_media.dart';
import 'package:dzeroth/shared/widgets/post/media/post_video.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../../../support/helpers/dz_finders.dart';
import '../../../../support/fakes/fake_network_type_service.dart';
import '../../../../support/fakes/fake_video_controller.dart';

/// A video in a feed post (Home For you / Following, lists, Communities,
/// threads: everything that draws a post's media through [PostMedia]) shows
/// its still or its playing clip and no play glyph, like Telegram. The tile
/// still opens the viewer on a tap and still announces itself as a video.

class _Store implements DataUsageStore {
  _Store(this.values);

  final Map<String, String> values;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;
}

/// Every play-shaped glyph a tile could draw over a clip.
final _glyphs = <IconData>{
  Icons.play_arrow,
  Icons.play_arrow_rounded,
  Icons.play_arrow_outlined,
  Icons.play_circle,
  Icons.play_circle_fill,
  Icons.play_circle_outline,
  Icons.smart_display,
};

final _playGlyph = find.byWidgetPredicate(
  (widget) => widget is Icon && _glyphs.contains(widget.icon),
);

common.MediaRef _video(String name, {int labels = 0}) => common.MediaRef(
  url: 'https://cdn.example/$name.mp4',
  width: 1280,
  height: 720,
  contentType: 'video/mp4',
  videoLabels: labels,
);

void main() {
  late List<FakeVideoController> players;
  bool failLoads = false;

  setUp(() {
    players = [];
    failLoads = false;
  });

  /// A test with the semantics tree built, as a screen reader needs it.
  void tileTest(String name, Future<void> Function(WidgetTester) body) {
    testWidgets(name, (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        await body(tester);
      } finally {
        semantics.dispose();
      }
    });
  }

  FakeVideoController? player(String name) {
    for (final p in players.reversed) {
      if (p.dataSource.contains('/$name.')) return p;
    }
    return null;
  }

  VideoPlayerController create(Uri url) {
    final p = FakeVideoController(url, fails: failLoads);
    players.add(p);
    return p;
  }

  Future<DataUsageCubit> settings(
    WidgetTester tester, [
    Map<String, String> saved = const {},
  ]) async {
    final network = FakeNetworkTypeService(metered: false);
    final cubit = DataUsageCubit(_Store({...saved}), network);
    addTearDown(() async {
      await cubit.close();
      network.dispose();
    });
    await cubit.load();
    return cubit;
  }

  /// A 400 x 800 feed of [refs] (each followed by 400 dp of other content),
  /// whose video tiles open `/post/:id/photo/:index` as the app's do.
  Future<void> pumpFeed(
    WidgetTester tester,
    List<common.MediaRef> refs, {
    Map<String, String> saved = const {},
    bool reduceMotion = false,
    bool community = false,
  }) async {
    tester.view
      ..physicalSize = const Size(400, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final usage = await settings(tester, saved);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => BlocProvider<DataUsageCubit>.value(
            value: usage,
            child: Scaffold(
              body: ListView(
                children: [
                  for (final (i, ref) in refs.indexed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 400),
                      child: PostMedia(
                        postId: 'p$i',
                        communityReferenceStyle: community,
                        media: [ref],
                      ),
                    ),
                  const SizedBox(height: 2000),
                ],
              ),
            ),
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
        builder: (context, app) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(disableAnimations: reduceMotion),
          child: FeedAutoplayScope(createController: create, child: app!),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// The tile announces a video, has no glyph, and a tap opens the viewer.
  Future<void> expectPlainVideoTile(WidgetTester tester) async {
    expect(_playGlyph, findsNothing);
    expect(find.bySemanticsLabel(RegExp('Play video')), findsWidgets);
    await tester.tap(find.byTooltip('Play video'));
    await tester.pumpAndSettle();
    expect(find.text('viewer p0'), findsOneWidget);
  }

  group('a feed video tile shows no play glyph', () {
    tileTest('while the clip plays', (tester) async {
      await pumpFeed(tester, [_video('a')]);
      expect(player('a')!.value.isPlaying, isTrue);
      await expectPlainVideoTile(tester);
    });

    tileTest('while a clip loaded ahead waits for its turn', (tester) async {
      await pumpFeed(tester, [_video('a'), _video('b')]);
      final b = player('b')!;
      expect(b.value.isInitialized, isTrue);
      expect(b.value.isPlaying, isFalse);
      expect(_playGlyph, findsNothing);
      expect(find.byTooltip('Play video'), findsNWidgets(2));
    });

    for (final (name, saved) in [
      ('Autoplay set to Never', {'autoplay_media': 'never'}),
      (
        'Data saver and Autoplay set to Never',
        {'data_saver': 'true', 'autoplay_media': 'never'},
      ),
    ]) {
      tileTest('when $name keeps the clip from starting', (tester) async {
        await pumpFeed(tester, [_video('a')], saved: saved);
        expect(players, isEmpty);
        await expectPlainVideoTile(tester);
      });
    }

    tileTest('with reduced motion', (tester) async {
      await pumpFeed(tester, [_video('a')], reduceMotion: true);
      expect(players, isEmpty);
      await expectPlainVideoTile(tester);
    });

    tileTest('when the clip cannot load', (tester) async {
      failLoads = true;
      await pumpFeed(tester, [_video('a')]);
      expect(players, hasLength(1));
      await expectPlainVideoTile(tester);
    });

    tileTest('after a sensitive clip is revealed and not autoplayed', (
      tester,
    ) async {
      await pumpFeed(
        tester,
        [_video('a', labels: 2)],
        saved: {'autoplay_media': 'never'},
      );
      expect(_playGlyph, findsNothing);
      await tester.tap(find.text('Show video'));
      await tester.pumpAndSettle();
      // A feed tile still follows autoplay's rules once shown: nothing
      // starts here, so the still stays, without a glyph.
      expect(players, isEmpty);
      await expectPlainVideoTile(tester);
    });
  });

  group('a community video tile shows no play glyph', () {
    tileTest('while it plays, paused by the viewer, and played again', (
      tester,
    ) async {
      await pumpFeed(tester, [_video('a')], community: true);
      expect(player('a')!.value.isPlaying, isTrue);
      expect(_playGlyph, findsNothing);

      await tester.tap(find.byTooltip('Pause video'));
      await tester.pumpAndSettle();
      expect(player('a')!.value.isPlaying, isFalse);
      expect(_playGlyph, findsNothing);

      // Tapping the picture plays it again, as the glyph's button did.
      await tester.tap(find.byTooltip('Play video'));
      await tester.pumpAndSettle();
      expect(player('a')!.value.isPlaying, isTrue);
      expect(_playGlyph, findsNothing);
    });

    tileTest('while autoplay is off, and still announces a video', (
      tester,
    ) async {
      await pumpFeed(
        tester,
        [_video('a')],
        saved: {'autoplay_media': 'never'},
        community: true,
      );
      expect(players, isEmpty);
      expect(_playGlyph, findsNothing);
      expect(find.byTooltip('Play video'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Play video')), findsWidgets);
    });
  });

  group('an unstarted video tile', () {
    tileTest('exposes a button labelled Play video', (tester) async {
      await pumpFeed(tester, [_video('a')], saved: {'autoplay_media': 'never'});
      final node = tester.getSemantics(find.byTooltip('Play video'));
      expect(node, isSemantics(isButton: true));
      expect(node.label, contains('Play video'));
    });

    tileTest('a community one starts when its picture is tapped', (
      tester,
    ) async {
      await pumpFeed(
        tester,
        [_video('a')],
        saved: {'autoplay_media': 'never'},
        community: true,
      );
      expect(players, isEmpty);
      await tester.tap(find.byTooltip('Play video'));
      await tester.pump();
      // Loading, or failed to load here: either way it left the unstarted
      // state, and there is still no play glyph.
      expect(find.byTooltip('Play video'), findsNothing);
      expect(
        find.byType(CircularProgressIndicator).evaluate().isNotEmpty ||
            find.byTooltip('Retry video').evaluate().isNotEmpty,
        isTrue,
      );
      expect(_playGlyph, findsNothing);
    });

    for (final community in [false, true]) {
      tileTest('keeps its retry mark when the clip fails to load '
          '(Community: $community)', (tester) async {
        const url = 'https://cdn.example/a.mp4';
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 300,
                height: 200,
                child: PostVideo(
                  url: url,
                  poster: const ColoredBox(color: Colors.grey),
                  communityReferenceStyle: community,
                  previewController: () =>
                      FakeVideoController(Uri.parse(url), fails: true),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump();
        expect(findDz(DzIcons.undo), findsOneWidget);
        expect(find.byTooltip('Retry video'), findsOneWidget);
        expect(_playGlyph, findsNothing);
      });
    }
  });
}
