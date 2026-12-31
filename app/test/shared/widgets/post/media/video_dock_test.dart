import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/shared/widgets/post/media/feed_autoplay.dart';
import 'package:dzeroth/shared/widgets/post/media/picture_in_picture.dart';
import 'package:dzeroth/shared/widgets/post/media/video_dock.dart';
import 'package:dzeroth/shared/widgets/post/media/video_dock_overlay.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../../../support/fakes/fake_video_controller.dart';

const _url = 'https://media.example/clip.mp4';
const _channel = MethodChannel('dzeroth/pip-test');

/// A clip whose window is closed just as it starts to play.
class _ClosingOnPlay extends FakeVideoController {
  _ClosingOnPlay(super.url, this.onPlay);

  final void Function() onPlay;

  @override
  Future<void> play() async {
    onPlay();
    await super.play();
  }
}

/// The mini-player (X's dock): it owns a viewer's clip until it is closed
/// or expanded, holds feed autoplay while it shows and, on Android, goes
/// into picture-in-picture when the app is left.
void main() {
  late List<Map<Object?, Object?>> sent;

  setUp(() {
    sent = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          sent.add(Map<Object?, Object?>.from(call.arguments as Map));
          return null;
        });
  });

  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null),
  );

  VideoDock newDock() =>
      VideoDock(pip: PictureInPicture(channel: _channel, supported: true));

  Future<FakeVideoController> playing([String url = _url]) async {
    final player = FakeVideoController(Uri.parse(url));
    await player.initialize();
    await player.play();
    return player;
  }

  DockedVideo docked(VideoPlayerController player, [String url = _url]) =>
      DockedVideo(player: player, postId: 'p1', index: 0, url: url);

  /// Android tells Dart the window changed.
  Future<void> fromAndroid(Map<String, bool> args) =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
            _channel.name,
            _channel.codec.encodeMethodCall(MethodCall('changed', args)),
            (_) {},
          );

  group('VideoDock', () {
    test('suspension stops playback and disables automatic PiP', () async {
      final dock = newDock();
      addTearDown(dock.dispose);
      final player = await playing();
      dock.dock(docked(player));
      dock.setSuspended(true);
      expect(player.value.isPlaying, isFalse);
      expect(dock.holds(player), isTrue);
      expect(sent.last['enabled'], isFalse);
      await player.play();
      expect(player.value.isPlaying, isFalse);
      dock.setSuspended(false);
      expect(player.value.isPlaying, isFalse);
      await player.play();
      expect(player.value.isPlaying, isTrue);
    });

    test('owns the clip until a viewer takes it back', () async {
      final dock = newDock();
      addTearDown(dock.dispose);
      final player = await playing();
      dock.dock(docked(player));
      expect(dock.holds(player), isTrue);
      expect(dock.shown, isTrue);
      expect(player.value.isLooping, isTrue);

      expect(dock.take('p1', 1), isNull);
      expect(dock.take('p2', 0), isNull);
      expect(dock.take('p1', 0), same(player));
      expect(dock.docked, isNull);
      expect(player.disposed, isFalse);
      expect(player.value.isLooping, isFalse);
    });

    test(
      'a link that runs out in the window plays on from a new one',
      () async {
        final dock = newDock();
        addTearDown(dock.dispose);
        final made = <FakeVideoController>[];
        final player = await playing();
        dock.dock(
          DockedVideo(
            player: player,
            postId: 'p1',
            index: 0,
            url: _url,
            freshLink: (_) async => 'https://media.example/new.mp4',
            createController: (url) {
              made.add(FakeVideoController(Uri.parse(url)));
              return made.last;
            },
          ),
        );
        await player.seekTo(const Duration(seconds: 5));

        player.value = VideoPlayerValue.erroneous('HTTP 400');
        await pumpEventQueue();

        expect(made.single.dataSource, 'https://media.example/new.mp4');
        expect(dock.docked!.player, same(made.single));
        expect(made.single.value.isPlaying, isTrue);
        expect(made.single.value.isLooping, isTrue);
        expect(made.single.value.position, const Duration(seconds: 5));
        expect(player.disposed, isTrue);
      },
    );

    test(
      'closing while the new clip starts does not bring the window back',
      () async {
        final dock = newDock();
        addTearDown(dock.dispose);
        late FakeVideoController next;
        final player = await playing();
        dock.dock(
          DockedVideo(
            player: player,
            postId: 'p1',
            index: 0,
            url: _url,
            freshLink: (_) async => 'https://media.example/new.mp4',
            createController: (url) =>
                next = _ClosingOnPlay(Uri.parse(url), dock.close),
          ),
        );

        player.value = VideoPlayerValue.erroneous('HTTP 400');
        await pumpEventQueue();

        expect(dock.docked, isNull);
        expect(next.disposed, isTrue);
      },
    );

    test('Close stops the clip', () async {
      final dock = newDock();
      addTearDown(dock.dispose);
      final player = await playing();
      dock
        ..dock(docked(player))
        ..close();
      expect(dock.docked, isNull);
      expect(player.disposed, isTrue);
    });

    test('a viewer hides it; one opened on another clip closes it', () async {
      final dock = newDock();
      addTearDown(dock.dispose);
      final player = await playing();
      dock
        ..dock(docked(player))
        ..viewerOpened('p1', 0);
      expect(dock.shown, isFalse);
      expect(player.disposed, isFalse);
      dock.viewerClosed();
      expect(dock.shown, isTrue);

      dock.viewerOpened('p2', 0);
      expect(dock.docked, isNull);
      expect(player.disposed, isTrue);
    });

    test('picture-in-picture on leaving the app only while it plays', () async {
      final dock = newDock();
      addTearDown(dock.dispose);
      final player = await playing();
      dock.dock(docked(player));
      await pumpEventQueue();
      expect(sent.last, {'enabled': true, 'width': 1920, 'height': 1080});

      await player.pause();
      await pumpEventQueue();
      expect(sent.last['enabled'], isFalse);

      await player.play();
      dock.viewerOpened('p1', 0);
      await pumpEventQueue();
      expect(sent.last['enabled'], isFalse);
    });

    test('closing the floating window closes the clip', () async {
      final dock = newDock();
      addTearDown(dock.dispose);
      final player = await playing();
      dock.dock(docked(player));
      await fromAndroid({'inPip': true, 'dismissed': false});
      expect(dock.pip.active.value, isTrue);
      await fromAndroid({'inPip': false, 'dismissed': true});
      expect(dock.pip.active.value, isFalse);
      expect(dock.docked, isNull);
      expect(player.disposed, isTrue);
    });
  });

  group('the window', () {
    late VideoDock dock;
    late List<DockedVideo> expanded;

    Future<void> pump(WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      dock = newDock();
      addTearDown(dock.dispose);
      expanded = [];
      await tester.pumpWidget(
        MaterialApp(
          theme: appDarkTheme,
          home: VideoDockScope(
            dock: dock,
            child: Stack(
              fit: StackFit.expand,
              children: [
                FeedAutoplayScope(
                  child: Builder(
                    builder: (context) => Scaffold(
                      body: TextButton(
                        onPressed: () {},
                        child: const Text('Under the window'),
                      ),
                    ),
                  ),
                ),
                VideoDockOverlay(onExpand: expanded.add),
              ],
            ),
          ),
        ),
      );
    }

    Finder window() => find.bySemanticsLabel('Mini player');

    testWidgets('shows over the app once a clip is docked', (tester) async {
      await pump(tester);
      expect(window(), findsNothing);
      dock.dock(docked(await playing()));
      await tester.pumpAndSettle();
      expect(window(), findsOneWidget);
      expect(find.byType(VideoPlayer), findsOneWidget);
      // The app under it still takes taps outside the window.
      expect(find.text('Under the window').hitTestable(), findsOneWidget);
    });

    testWidgets('holds feed autoplay while it shows', (tester) async {
      await pump(tester);
      final autoplay = FeedAutoplayScope.maybeOf(
        tester.element(find.text('Under the window')),
      )!;
      expect(autoplay.suspended, isFalse);
      dock.dock(docked(await playing()));
      await tester.pump();
      expect(autoplay.suspended, isTrue);
      dock.close();
      await tester.pump();
      expect(autoplay.suspended, isFalse);
    });

    testWidgets('a tap shows its controls: play/pause, 10 s steps, Close', (
      tester,
    ) async {
      await pump(tester);
      final player = await playing();
      await player.seekTo(const Duration(seconds: 5));
      dock.dock(docked(player));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Close mini player'), findsNothing);
      await tester.tap(window());
      await tester.pump();

      await tester.tap(find.byTooltip('Pause video'));
      await tester.pump();
      expect(player.value.isPlaying, isFalse);
      await tester.tap(find.byTooltip('Forward 10 seconds'));
      await tester.pump();
      expect(player.value.position, const Duration(seconds: 12));
      await tester.tap(find.byTooltip('Back 10 seconds'));
      await tester.pump();
      expect(player.value.position, const Duration(seconds: 2));
      await tester.tap(find.byTooltip('Mute video'));
      await tester.pump();
      expect(player.value.volume, 0);
      await tester.tap(find.byTooltip('Unmute video'));
      await tester.pump();
      expect(player.value.volume, 1);

      await tester.tap(find.byTooltip('Close mini player'));
      await tester.pumpAndSettle();
      expect(window(), findsNothing);
      expect(player.disposed, isTrue);
    });

    for (final screenReader in [false, true]) {
      testWidgets(
        'its controls ${screenReader ? 'stay for a screen reader' : 'go away'}',
        (tester) async {
          tester.platformDispatcher.accessibilityFeaturesTestValue =
              FakeAccessibilityFeatures(accessibleNavigation: screenReader);
          addTearDown(
            tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
          );
          await pump(tester);
          dock.dock(docked(await playing()));
          await tester.pumpAndSettle();
          await tester.tap(window());
          await tester.pump();
          expect(find.byTooltip('Pause video'), findsOneWidget);
          await tester.pump(const Duration(seconds: 10));
          expect(
            find.byTooltip('Pause video'),
            screenReader ? findsOneWidget : findsNothing,
          );
        },
      );
    }

    testWidgets('Expand opens the viewer on the docked clip', (tester) async {
      await pump(tester);
      final player = await playing();
      dock.dock(docked(player));
      await tester.pumpAndSettle();
      await tester.tap(window());
      await tester.pump();
      await tester.tap(find.byTooltip('Expand video'));
      expect(expanded.single.player, same(player));
      // Still docked: the viewer takes it.
      expect(dock.holds(player), isTrue);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('a drag lets go in the nearest corner; flung off the side it '
        'closes', (tester) async {
      await pump(tester);
      final player = await playing();
      dock.dock(docked(player));
      await tester.pumpAndSettle();
      final start = tester.getTopLeft(window());
      await tester.drag(window(), const Offset(200, 500));
      await tester.pumpAndSettle();
      final moved = tester.getRect(window());
      expect(moved.right, closeTo(390 - 12, 0.5));
      expect(moved.top, greaterThan(start.dy + 200));

      await tester.fling(window(), const Offset(400, 0), 2000);
      await tester.pumpAndSettle();
      expect(window(), findsNothing);
      expect(player.disposed, isTrue);
    });

    testWidgets('the corner resizes it', (tester) async {
      await pump(tester);
      dock.dock(docked(await playing()));
      await tester.pumpAndSettle();
      final before = tester.getSize(window()).width;
      await tester.tap(window());
      await tester.pump();
      final corner = find.bySemanticsLabel('Resize mini player');
      final gesture = await tester.startGesture(tester.getCenter(corner));
      // Past the drag slop first, then 60 dp wider.
      await gesture.moveBy(const Offset(40, 0));
      await tester.pump();
      await gesture.moveBy(const Offset(60, 0));
      await tester.pump();
      await gesture.up();
      await tester.pump();
      expect(tester.getSize(window()).width, closeTo(before + 60, 0.5));

      // It does not shrink below 150 dp tall.
      final shrink = await tester.startGesture(tester.getCenter(corner));
      await shrink.moveBy(const Offset(-40, 0));
      await tester.pump();
      await shrink.moveBy(const Offset(-300, 0));
      await tester.pump();
      await shrink.up();
      await tester.pump();
      expect(tester.getSize(window()).height, closeTo(150, 0.5));
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('a wide clip\'s window fits its three rows of controls', (
      tester,
    ) async {
      await pump(tester);
      dock.dock(docked(await playing()));
      await tester.pumpAndSettle();
      await tester.tap(window());
      await tester.pump();
      final top = tester.getRect(find.byTooltip('Expand video'));
      final middle = tester.getRect(find.byTooltip('Pause video'));
      final bottom = tester.getRect(find.byTooltip('Mute video'));
      expect(top.bottom, lessThanOrEqualTo(middle.top));
      expect(middle.bottom, lessThanOrEqualTo(bottom.top));
      expect(bottom.bottom, lessThanOrEqualTo(tester.getRect(window()).bottom));
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('a tall clip opens a third of the screen high', (tester) async {
      await pump(tester);
      final player = await playing();
      player.value = player.value.copyWith(size: const Size(1080, 1920));
      dock.dock(docked(player));
      await tester.pumpAndSettle();
      final size = tester.getSize(window());
      expect(size.height, closeTo(844 * 0.32, 0.5));
      expect(size.width, closeTo(844 * 0.32 * 9 / 16, 0.5));
    });

    testWidgets('in picture-in-picture only the clip is drawn', (tester) async {
      await pump(tester);
      dock.dock(docked(await playing()));
      await tester.pumpAndSettle();
      await tester.drag(window(), const Offset(200, 500));
      await tester.pumpAndSettle();
      final before = tester.getRect(window());
      await fromAndroid({'inPip': true, 'dismissed': false});
      await tester.pump();
      expect(window(), findsNothing);
      expect(find.byType(VideoPlayer), findsOneWidget);
      expect(
        tester.getSize(find.byType(AspectRatio).last).width,
        closeTo(390, 0.5),
      );
      await fromAndroid({'inPip': false, 'dismissed': false});
      await tester.pump();
      // Back where it was.
      expect(tester.getRect(window()), before);
    });
  });
}
