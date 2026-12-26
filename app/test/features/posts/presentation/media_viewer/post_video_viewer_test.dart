import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/features/posts/presentation/media_viewer/post_video_viewer.dart';
import 'package:dzeroth/features/posts/presentation/media_viewer/photo_bottom_panel.dart';
import 'package:dzeroth/features/posts/presentation/media_viewer/viewer_display_mode.dart';
import 'package:dzeroth/features/settings/presentation/bloc/data_usage_cubit.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/post/media/feed_autoplay.dart';
import 'package:dzeroth/shared/widgets/post/media/picture_in_picture.dart';
import 'package:dzeroth/shared/widgets/post/media/video_dock.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:video_player/video_player.dart';

import '../../../../support/helpers/dz_finders.dart';
import '../../../../support/fakes/fake_network_type_service.dart';
import '../../../../support/fakes/fake_video_controller.dart';
import '../../../../support/fixtures/posts_fixtures.dart';

class _Posts extends Mock implements PostsRepository {}

/// Counts its loads.
class _CountingController extends FakeVideoController {
  _CountingController(super.url, {super.loaded, required this.onInitialize});

  final VoidCallback onInitialize;

  @override
  Future<void> initialize() {
    onInitialize();
    return super.initialize();
  }
}

class _Store implements DataUsageStore {
  _Store(this.values);

  final Map<String, String> values;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;
}

class _Onboarding extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

class _DelayedPlayer extends FakeVideoController {
  _DelayedPlayer(super.url);
  final seek = Completer<void>();
  int plays = 0;
  bool seeking = false;
  @override
  Future<void> seekTo(Duration position) {
    seeking = true;
    return seek.future;
  }

  @override
  Future<void> play() {
    plays++;
    return super.play();
  }
}

/// The video viewer on a phone (X's): the clip fills the stage, the panel
/// has no reply bar, the controls stay put and a tap hides them.
void main() {
  const phone = Size(390, 844);
  late _Posts posts;
  late Map<String, FakeVideoController> players;

  setUp(() {
    posts = _Posts();
    when(() => posts.subFeatureEnabled(any())).thenReturn(true);
    when(() => posts.removedPosts).thenAnswer((_) => const Stream.empty());
    // The post beside the clip on a wide window: still loading.
    when(
      () => posts.getThread(
        any(),
        pageToken: any(named: 'pageToken'),
        pageSize: any(named: 'pageSize'),
      ),
    ).thenAnswer((_) => Completer<pb.GetThreadResponse>().future);
    players = {};
  });

  pb.PostView clips(int count, {String authorId = 'u1'}) {
    final view = postView(
      1,
      text: 'A clip worth watching.',
      authorId: authorId,
    );
    for (var i = 0; i < count; i++) {
      view.post.media.add(
        common.MediaRef(
          url: 'https://media.example/clip$i.mp4',
          contentType: 'video/mp4',
        ),
      );
    }
    return view;
  }

  Future<ValueNotifier<bool>> open(
    WidgetTester tester,
    pb.PostView view, {
    Size size = phone,
    Set<String> features = const {'posts', 'replies'},
    bool autoplayScope = false,
    ValueNotifier<bool>? visible,
    VideoDock? dock,
    VoidCallback? onClose,
    ThemeData? theme,
    DataUsageCubit? usage,
    VideoPlayerController Function(String url)? createController,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final onboarding = _Onboarding();
    whenListen(
      onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(
        status: OnboardingStatus.ready,
        profile: identity.Profile(userId: 'me', handle: 'me'),
        enabledFeatures: features,
      ),
    );
    final chrome = ValueNotifier(true);
    addTearDown(chrome.dispose);
    Widget viewer = PostVideoViewer(
      view: view,
      index: 0,
      nearbyVideos: const {},
      discoveryEnabled: false,
      onClose: onClose ?? () {},
      chrome: chrome,
      createController:
          createController ??
          (url) => players[url] = FakeVideoController(Uri.parse(url)),
    );
    if (visible != null) {
      viewer = ValueListenableBuilder<bool>(
        valueListenable: visible,
        child: viewer,
        builder: (_, enabled, child) =>
            TickerMode(enabled: enabled, child: child!),
      );
    }
    if (autoplayScope) viewer = FeedAutoplayScope(child: viewer);
    if (usage != null) {
      viewer = BlocProvider<DataUsageCubit>.value(value: usage, child: viewer);
    }
    if (dock != null) viewer = VideoDockScope(dock: dock, child: viewer);
    await tester.pumpWidget(
      RepositoryProvider<PostsRepository>.value(
        value: posts,
        child: BlocProvider<OnboardingBloc>.value(
          value: onboarding,
          child: MaterialApp(
            theme: theme ?? appDarkTheme,
            home: Scaffold(body: viewer),
          ),
        ),
      ),
    );
    // The clip loads, hands its player over, and the controls draw it.
    await tester.pump();
    await tester.pump();
    await tester.pump();
    return chrome;
  }

  FakeVideoController player(int i) =>
      players['https://media.example/clip$i.mp4']!;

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

  Future<void> swipeUp(WidgetTester tester) async {
    await tester.fling(find.byType(PageView), const Offset(0, -500), 2000);
    await tester.pumpAndSettle();
  }

  for (final replace in [false, true]) {
    testWidgets('late scrub cannot resume after replacement=$replace', (
      tester,
    ) async {
      final first = _DelayedPlayer(
        Uri.parse('https://media.example/clip0.mp4'),
      );
      await open(
        tester,
        clips(2),
        createController: (url) => url.endsWith('clip0.mp4')
            ? first
            : FakeVideoController(Uri.parse(url)),
      );
      final slider = tester.widget<GestureDetector>(
        find
            .byWidgetPredicate(
              (w) =>
                  w is GestureDetector &&
                  w.onHorizontalDragStart != null &&
                  w.onTapUp != null,
            )
            .last,
      );
      slider.onHorizontalDragStart!(
        DragStartDetails(globalPosition: const Offset(80, 0)),
      );
      slider.onHorizontalDragEnd!(DragEndDetails());
      await tester.pump();
      expect(first.seeking, isTrue);
      if (replace) {
        await swipeUp(tester);
      } else {
        await tester.tap(find.byTooltip('Play video'));
        await tester.pump();
        await tester.tap(find.byTooltip('Pause video'));
        await tester.pump();
      }
      final plays = first.plays;
      first.seek.complete();
      await tester.pump();
      expect(first.plays, plays);
    });
  }

  for (final size in [phone, const Size(1200, 800)]) {
    testWidgets('active viewer stops during service pause at ${size.width}', (
      tester,
    ) async {
      final visible = ValueNotifier(true);
      addTearDown(visible.dispose);
      await open(tester, clips(1), visible: visible, size: size);
      final clip = player(0);
      expect(clip.value.isPlaying, isTrue);
      visible.value = false;
      await tester.pump();
      await tester.pump();
      expect(clip.value.isPlaying, isFalse);
      await clip.play(); // A late platform lifecycle event.
      expect(clip.value.isPlaying, isFalse);
      visible.value = true;
      await tester.pump();
      await tester.pump();
      expect(clip.value.isPlaying, isTrue);
      await clip.pause();
      visible.value = false;
      await tester.pump();
      visible.value = true;
      await tester.pump();
      expect(clip.value.isPlaying, isFalse);
    });
  }

  testWidgets('initialization finishing offstage cannot start the clip', (
    tester,
  ) async {
    final visible = ValueNotifier(true);
    addTearDown(visible.dispose);
    final load = Completer<void>();
    await open(
      tester,
      clips(1),
      visible: visible,
      createController: (url) => players[url] = FakeVideoController(
        Uri.parse(url),
        loaded: load.future,
      ),
    );
    visible.value = false;
    await tester.pump();
    load.complete();
    await tester.pump();
    await tester.pump();
    expect(player(0).value.isPlaying, isFalse);
    visible.value = true;
    await tester.pump();
    await tester.pump();
    expect(player(0).value.isPlaying, isTrue);
  });

  testWidgets('a clip whose link no longer works plays from a new one', (
    tester,
  ) async {
    const dead = 'https://media.example/dead.mp4';
    const fresh = 'https://media.example/fresh.mp4';
    pb.PostView post(String url) {
      final view = postView(1, authorId: 'u1');
      view.post.media.add(common.MediaRef(url: url, contentType: 'video/mp4'));
      return view;
    }

    when(() => posts.getPost(any())).thenAnswer((_) async => post(fresh));
    await open(
      tester,
      post(dead),
      createController: (url) => players[url] = FakeVideoController(
        Uri.parse(url),
        fails: url == dead,
      ),
    );
    await tester.pumpAndSettle();

    expect(players[dead]!.disposed, isTrue);
    expect(players[fresh]!.value.isPlaying, isTrue);
  });

  testWidgets('an expired link is replaced before the viewer makes a player', (
    tester,
  ) async {
    String signed(String date) =>
        'https://storage.googleapis.com/demo-media/m/clip.mp4'
        '?X-Goog-Date=$date&X-Goog-Expires=1800';
    pb.PostView post(List<String> urls) {
      final view = postView(1, authorId: 'u1');
      for (final url in urls) {
        view.post.media.add(
          common.MediaRef(url: url, contentType: 'video/mp4'),
        );
      }
      return view;
    }

    final expired = signed('20200101T000000Z');
    final fresh = signed('20990101T000000Z');
    when(() => posts.getPost(any())).thenAnswer((_) async => post([fresh]));
    await open(tester, post([expired]), usage: await settings());
    await tester.pumpAndSettle();

    expect(players.keys, [fresh]);
    expect(players[fresh]!.value.isPlaying, isTrue);
  });

  group('the next clip', () {
    testWidgets('loads muted and paused while this one plays, and plays at '
        'once after the swipe', (tester) async {
      await open(tester, clips(2), usage: await settings());
      expect(player(0).value.isPlaying, isTrue);
      final next = player(1);
      expect(next.value.isInitialized, isTrue);
      expect(next.value.volume, 0);
      expect(next.value.isPlaying, isFalse);

      await swipeUp(tester);
      // The warm player, not a second one.
      expect(player(1), same(next));
      expect(next.value.isPlaying, isTrue);
      expect(next.disposed, isFalse);
      expect(player(0).disposed, isTrue);
    });

    testWidgets('one still loading when swiped to is not loaded twice', (
      tester,
    ) async {
      final loading = Completer<void>();
      var initializes = 0;
      await open(
        tester,
        clips(2),
        usage: await settings(),
        createController: (url) => players[url] = _CountingController(
          Uri.parse(url),
          loaded: url.endsWith('clip1.mp4') ? loading.future : null,
          onInitialize: () => initializes++,
        ),
      );
      expect(initializes, 2);
      // Its spinner never settles: pump the swipe frame by frame.
      await tester.fling(find.byType(PageView), const Offset(0, -500), 2000);
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      loading.complete();
      await tester.pump();
      await tester.pump();
      expect(initializes, 2);
      expect(player(1).value.isPlaying, isTrue);
    });

    testWidgets('waits for the swipe under Data saver', (tester) async {
      await open(
        tester,
        clips(2),
        usage: await settings(saved: {DataUsageCubit.dataSaverKey: 'true'}),
      );
      expect(players.keys, ['https://media.example/clip0.mp4']);
      await swipeUp(tester);
      expect(player(1).value.isPlaying, isTrue);
    });

    testWidgets('waits for the swipe without the Data usage settings', (
      tester,
    ) async {
      await open(tester, clips(2));
      expect(players.keys, ['https://media.example/clip0.mp4']);
    });

    testWidgets('a sensitive one is not loaded ahead', (tester) async {
      final view = clips(2);
      view.post.media[1].videoLabels = 2;
      await open(tester, view, usage: await settings());
      expect(players.keys, ['https://media.example/clip0.mp4']);
    });

    testWidgets('closing the viewer drops it', (tester) async {
      await open(tester, clips(2), usage: await settings());
      final next = player(1);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(next.disposed, isTrue);
    });

    testWidgets('swiping back drops the one after and warms the one below '
        'again', (tester) async {
      await open(tester, clips(3), usage: await settings());
      await swipeUp(tester);
      final third = player(2);
      expect(third.value.isInitialized, isTrue);
      await tester.fling(find.byType(PageView), const Offset(0, 500), 2000);
      await tester.pumpAndSettle();
      expect(third.disposed, isTrue);
      expect(player(1).disposed, isFalse);
      expect(player(1).value.isPlaying, isFalse);
    });
  });

  group('layout', () {
    testWidgets('no "Videos" header or arrows; More options at the top', (
      tester,
    ) async {
      await open(tester, clips(2));
      expect(find.text('Videos'), findsNothing);
      expect(find.byTooltip('Previous video'), findsNothing);
      expect(find.byTooltip('Next video'), findsNothing);
      expect(find.byTooltip('More options'), findsOneWidget);
    });

    testWidgets('the phone panel, with no reply bar', (tester) async {
      await open(tester, clips(1));
      final panel = tester.widget<PhotoBottomPanel>(
        find.byType(PhotoBottomPanel),
      );
      expect(panel.phone, isTrue);
      expect(panel.replyBar, isFalse);
      expect(find.text('Post your reply'), findsNothing);
      expect(find.text('A clip worth watching.'), findsOneWidget);
    });

    testWidgets('a landscape phone keeps the phone layout, controls hidden '
        'until a tap', (tester) async {
      final chrome = await open(tester, clips(1), size: const Size(844, 390));
      await tester.pump();
      expect(find.text('Videos'), findsNothing);
      expect(chrome.value, isFalse);
    });

    testWidgets('a tablet keeps the header and has no reply bar', (
      tester,
    ) async {
      await open(tester, clips(2), size: const Size(800, 1000));
      expect(find.text('Videos'), findsOneWidget);
      expect(find.byTooltip('Next video'), findsOneWidget);
      expect(find.text('Post your reply'), findsNothing);
      expect(
        tester.widget<PhotoBottomPanel>(find.byType(PhotoBottomPanel)).phone,
        isFalse,
      );
    });
  });

  group('a sensitive clip', () {
    testWidgets('is not loaded until it is shown, then starts and the '
        'play button works', (tester) async {
      final view = clips(1);
      view.post.media[0].videoLabels = 2;
      await open(tester, view);
      expect(players, isEmpty);
      expect(find.text('Show video'), findsOneWidget);
      expect(find.byTooltip('Pause video'), findsNothing);

      await tester.tap(find.text('Show video'));
      await tester.pump();
      await tester.pump();
      await tester.pump();
      // Revealed in the viewer, it plays as a clip that was not sensitive
      // would have on open, with no play glyph to ask for.
      expect(players.keys, ['https://media.example/clip0.mp4']);
      expect(player(0).value.isPlaying, isTrue);
      final pause = tester.widget<IconButton>(
        findWithDz(IconButton, DzIcons.pause),
      );
      expect(pause.onPressed, isNotNull);
      await tester.tap(find.byTooltip('Pause video'));
      await tester.pump();
      expect(player(0).value.isPlaying, isFalse);
    });
  });

  group('control row', () {
    testWidgets('elapsed / total, and a tap switches to the time left', (
      tester,
    ) async {
      await open(tester, clips(1));
      expect(find.text('0:00 / 0:12'), findsOneWidget);
      await tester.tap(find.text('0:00 / 0:12'));
      await tester.pump();
      expect(find.text('-0:12'), findsOneWidget);
    });

    testWidgets('play and pause', (tester) async {
      await open(tester, clips(1));
      expect(player(0).value.isPlaying, isTrue);
      await tester.tap(find.byTooltip('Pause video'));
      await tester.pump();
      expect(player(0).value.isPlaying, isFalse);
      await tester.tap(find.byTooltip('Play video'));
      await tester.pump();
      expect(player(0).value.isPlaying, isTrue);
    });

    testWidgets('speed steps 1x, 1.25x, 1.5x, 2x and back to 1x', (
      tester,
    ) async {
      await open(tester, clips(1));
      var shown = '1x';
      for (final (label, speed) in [
        ('1.25x', 1.25),
        ('1.5x', 1.5),
        ('2x', 2.0),
        ('1x', 1.0),
      ]) {
        await tester.tap(find.text(shown));
        await tester.pump();
        expect(find.text(label), findsOneWidget);
        expect(player(0).value.playbackSpeed, speed);
        shown = label;
      }
    });

    testWidgets('opens muted when the feed is muted, and unmuting is '
        'remembered', (tester) async {
      await open(tester, clips(1), autoplayScope: true);
      expect(player(0).value.volume, 0);
      await tester.tap(find.byTooltip('Unmute video'));
      await tester.pump();
      expect(player(0).value.volume, 1);
      final scope = FeedAutoplayScope.maybeOf(
        tester.element(find.byType(PostVideoViewer)),
      );
      expect(scope!.muted.value, isFalse);
    });

    testWidgets('the scrubber is X\'s greys, not the default red', (
      tester,
    ) async {
      await open(tester, clips(1));
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.bySemanticsLabel('Seek'), findsOneWidget);
    });
  });

  group('gestures', () {
    testWidgets('a tap on the clip hides the controls and another shows them', (
      tester,
    ) async {
      final chrome = await open(tester, clips(1));
      await tester.tapAt(const Offset(195, 200));
      await tester.pump();
      expect(chrome.value, isFalse);
      await tester.tapAt(const Offset(195, 200));
      await tester.pump();
      expect(chrome.value, isTrue);
    });

    testWidgets('a long press plays at 2x while held', (tester) async {
      await open(tester, clips(1));
      final gesture = await tester.startGesture(const Offset(195, 200));
      await tester.pump(const Duration(milliseconds: 600));
      expect(player(0).value.playbackSpeed, 2);
      // The round badge at the top and the speed label both say 2x.
      expect(find.text('2x'), findsNWidgets(2));
      await gesture.up();
      await tester.pump();
      expect(player(0).value.playbackSpeed, 1);
      expect(find.text('2x'), findsNothing);
      expect(find.text('1x'), findsOneWidget);
    });
  });

  group('end of a clip', () {
    testWidgets('moves on to the next clip', (tester) async {
      await open(tester, clips(2));
      final first = player(0);
      first.value = first.value.copyWith(isCompleted: true);
      await tester.pumpAndSettle();
      expect(players.containsKey('https://media.example/clip1.mp4'), isTrue);
      expect(first.disposed, isTrue);
    });

    testWidgets('the last clip plays again', (tester) async {
      await open(tester, clips(1));
      final only = player(0);
      only.value = only.value.copyWith(
        isCompleted: true,
        isPlaying: false,
        position: const Duration(seconds: 12),
      );
      await tester.pump();
      await tester.pump();
      expect(only.value.position, Duration.zero);
      expect(only.value.isPlaying, isTrue);
    });

    testWidgets('with Auto-advance off it plays again too', (tester) async {
      await open(tester, clips(2));
      await tester.tap(find.byTooltip('More options'));
      await tester.pumpAndSettle();
      expect(find.text('On'), findsOneWidget);
      await tester.tap(find.text('Auto-advance'));
      await tester.pumpAndSettle();
      final first = player(0);
      first.value = first.value.copyWith(isCompleted: true);
      await tester.pumpAndSettle();
      expect(players.containsKey('https://media.example/clip1.mp4'), isFalse);
      expect(first.value.isPlaying, isTrue);
    });
  });

  group('full screen', () {
    late List<MethodCall> system;

    setUp(() {
      system = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            system.add(call);
            return null;
          });
    });

    tearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );

    List<Object?> orientations() => [
      for (final call in system)
        if (call.method == 'SystemChrome.setPreferredOrientations')
          call.arguments,
    ];

    testWidgets('photo taking over video clears orientation once', (
      tester,
    ) async {
      final video = ViewerDisplayMode();
      final photo = ViewerDisplayMode();
      await video.video(fullScreen: true);
      photo.photo(controlsVisible: true);
      video.release();
      await tester.pump();
      expect(orientations(), [
        ['DeviceOrientation.landscapeLeft', 'DeviceOrientation.landscapeRight'],
        [],
      ]);
      photo.release();
      await tester.pump();
      expect(orientations(), hasLength(2));
    });

    for (final action in ['exit', 'dispose', 'dock', 'reject']) {
      testWidgets('late immersive request after $action restores chrome', (
        tester,
      ) async {
        final gate = Completer<void>();
        final dock = VideoDock(
          pip: PictureInPicture(
            channel: const MethodChannel('dzeroth/pip-viewer-test'),
            supported: false,
          ),
        );
        addTearDown(dock.dispose);
        await open(tester, clips(1), dock: dock);
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
              system.add(call);
              if (call.arguments == 'SystemUiMode.immersiveSticky') {
                await gate.future;
                if (action == 'reject') {
                  throw PlatformException(code: 'unsupported');
                }
              }
              return null;
            });
        await tester.tap(find.byTooltip('Full screen'));
        await tester.pump();
        expect(
          system.any((c) => c.arguments == 'SystemUiMode.immersiveSticky'),
          isTrue,
        );
        if (action == 'dispose') {
          await tester.pumpWidget(const SizedBox());
        } else if (action == 'dock') {
          await tester.tap(find.byTooltip('Mini player'));
        } else {
          await tester.state<NavigatorState>(find.byType(Navigator)).maybePop();
        }
        await tester.pump();
        expect(orientations(), isEmpty);
        gate.complete();
        await tester.pump();
        expect(orientations(), [
          if (action == 'dispose' || action == 'dock')
            []
          else
            ['DeviceOrientation.portraitUp'],
        ]);
        expect(
          system.where(
            (c) => c.method == 'SystemChrome.setEnabledSystemUIOverlays',
          ),
          hasLength(1),
        );
        expect(
          system
              .lastWhere((c) => c.method.startsWith('SystemChrome.setEnabled'))
              .method,
          'SystemChrome.setEnabledSystemUIOverlays',
        );
      });
    }

    testWidgets('a landscape clip has the button: landscape, bars hidden', (
      tester,
    ) async {
      await open(tester, clips(1));
      await tester.tap(find.byTooltip('Full screen'));
      await tester.pump();
      expect(orientations().last, [
        'DeviceOrientation.landscapeLeft',
        'DeviceOrientation.landscapeRight',
      ]);
      expect(
        system.any(
          (c) =>
              c.method == 'SystemChrome.setEnabledSystemUIMode' &&
              c.arguments == 'SystemUiMode.immersiveSticky',
        ),
        isTrue,
      );
    });

    testWidgets('a portrait clip has no full-screen button', (tester) async {
      await open(tester, clips(1));
      player(0).value = player(0).value.copyWith(size: const Size(1080, 1920));
      await tester.pump();
      expect(find.byTooltip('Full screen'), findsNothing);
      expect(find.byTooltip('Mini player'), findsNothing, reason: 'no dock');
    });

    testWidgets('landscape: the pill at the top, play, scrubber and time '
        'below, the panel beside its actions', (tester) async {
      final chrome = await open(tester, clips(1), size: const Size(844, 390));
      await tester.pump();
      // Landscape opens with the controls hidden; a tap shows them.
      expect(chrome.value, isFalse);
      chrome.value = true;
      await tester.pumpAndSettle();
      expect(find.byTooltip('Exit full screen'), findsOneWidget);
      expect(find.byTooltip('More options'), findsOneWidget);
      expect(find.text('1x'), findsOneWidget);
      expect(find.byTooltip('Full screen'), findsNothing);
      final panel = tester.widget<PhotoBottomPanel>(
        find.byType(PhotoBottomPanel),
      );
      expect(panel.sideBySide, isTrue);
      // One row: play, the scrubber, the time.
      final play = tester.getCenter(find.byTooltip('Pause video'));
      final seek = tester.getCenter(
        find.byWidgetPredicate((w) => '${w.runtimeType}' == 'VideoScrubber'),
      );
      final time = tester.getCenter(find.text('0:00 / 0:12'));
      expect((play.dy - seek.dy).abs(), lessThan(1));
      expect((time.dy - seek.dy).abs(), lessThan(1));
      expect(play.dx, lessThan(seek.dx));
      expect(seek.dx, lessThan(time.dx));
    });

    testWidgets('Exit turns it back to portrait; Back exits first', (
      tester,
    ) async {
      await open(tester, clips(1));
      await tester.tap(find.byTooltip('Full screen'));
      await tester.pump();
      tester.view.physicalSize = const Size(844, 390);
      await tester.pump();
      await tester.pump();
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      await navigator.maybePop();
      await tester.pump();
      expect(orientations().last, ['DeviceOrientation.portraitUp']);
      expect(find.byType(PostVideoViewer), findsOneWidget);
    });

    testWidgets('closing the viewer gives back the orientation and the bars', (
      tester,
    ) async {
      await open(tester, clips(1));
      await tester.tap(find.byTooltip('Full screen'));
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
      expect(orientations().last, isEmpty);
      // Manual with every bar shown goes out as setEnabledSystemUIOverlays.
      expect(
        system.any(
          (c) =>
              c.method == 'SystemChrome.setEnabledSystemUIOverlays' ||
              (c.method == 'SystemChrome.setEnabledSystemUIMode' &&
                  c.arguments == 'SystemUiMode.manual'),
        ),
        isTrue,
      );
    });
  });

  group('mini player', () {
    VideoDock newDock() => VideoDock(
      pip: PictureInPicture(
        channel: const MethodChannel('dzeroth/pip-viewer-test'),
        supported: false,
      ),
    );

    testWidgets('hands the playing clip over and closes the viewer', (
      tester,
    ) async {
      final dock = newDock();
      addTearDown(dock.dispose);
      var closed = 0;
      await open(tester, clips(1), dock: dock, onClose: () => closed++);
      final first = player(0);
      await tester.tap(find.byTooltip('Mini player'));
      await tester.pump();
      expect(closed, 1);
      expect(dock.docked?.player, same(first));
      expect(dock.docked?.postId, clips(1).post.postId);
      expect(dock.shown, isTrue);
      // The viewer goes; the clip plays on in the dock.
      await tester.pumpWidget(const SizedBox());
      expect(first.disposed, isFalse);
      expect(first.value.isPlaying, isTrue);
    });

    testWidgets('Expand: the viewer takes the docked player back', (
      tester,
    ) async {
      final dock = newDock();
      addTearDown(dock.dispose);
      final docked = FakeVideoController(
        Uri.parse('https://media.example/clip0.mp4'),
      );
      await docked.initialize();
      await docked.play();
      dock.dock(
        DockedVideo(
          player: docked,
          postId: clips(1).post.postId,
          index: 0,
          url: 'https://media.example/clip0.mp4',
        ),
      );
      await open(tester, clips(1), dock: dock);
      await tester.pump();
      // No second player for the clip: the docked one is on screen.
      expect(players, isEmpty);
      expect(dock.docked, isNull);
      expect(find.byTooltip('Pause video'), findsOneWidget);
      expect(docked.disposed, isFalse);
    });

    testWidgets('a fresh link for the same clip still takes it back', (
      tester,
    ) async {
      final dock = newDock();
      addTearDown(dock.dispose);
      // Signed links change when the post is fetched again.
      final docked = FakeVideoController(
        Uri.parse('https://media.example/clip0.mp4?X-Goog-Date=old'),
      );
      await docked.initialize();
      dock.dock(
        DockedVideo(
          player: docked,
          postId: clips(1).post.postId,
          index: 0,
          url: 'https://media.example/clip0.mp4?X-Goog-Date=old',
        ),
      );
      await open(tester, clips(1), dock: dock);
      expect(players, isEmpty);
      expect(dock.docked, isNull);
      expect(docked.disposed, isFalse);
    });

    testWidgets('a viewer on another clip closes the dock', (tester) async {
      final dock = newDock();
      addTearDown(dock.dispose);
      final other = FakeVideoController(Uri.parse('https://e.x/other.mp4'));
      await other.initialize();
      dock.dock(
        DockedVideo(
          player: other,
          postId: 'p9',
          index: 0,
          url: 'https://e.x/other.mp4',
        ),
      );
      await open(tester, clips(1), dock: dock);
      expect(dock.docked, isNull);
      expect(other.disposed, isTrue);
    });
  });

  group('More options', () {
    testWidgets('Auto-advance and View post; no Report without the flag', (
      tester,
    ) async {
      await open(tester, clips(1));
      await tester.tap(find.byTooltip('More options'));
      await tester.pumpAndSettle();
      expect(find.text('Auto-advance'), findsOneWidget);
      expect(find.text('View post'), findsOneWidget);
      expect(find.text('Report post'), findsNothing);
      // The clip does not allow downloads.
      expect(find.text('Save video'), findsNothing);
    });

    testWidgets("the sheet is the viewers' black in a light app too", (
      tester,
    ) async {
      await open(tester, clips(1), theme: appLightTheme);
      await tester.tap(find.byTooltip('More options'));
      await tester.pumpAndSettle();
      final sheet = tester.widget<Material>(
        find
            .descendant(
              of: find.byType(BottomSheet),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(sheet.color, AppPhotoPanel.menu);
      // Its rows are drawn in the viewers' dark theme: white on black.
      final rows = Theme.of(tester.element(find.text('View post')));
      expect(rows.brightness, Brightness.dark);
    });

    for (final (author, reportable) in [('u1', true), ('me', false)]) {
      testWidgets('Report post on a post by $author: $reportable', (
        tester,
      ) async {
        await open(
          tester,
          clips(1, authorId: author),
          features: const {'posts', 'replies', 'reports'},
        );
        await tester.tap(find.byTooltip('More options'));
        await tester.pumpAndSettle();
        expect(
          find.text('Report post'),
          reportable ? findsOneWidget : findsNothing,
        );
      });
    }
  });
}
