import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/features/media/domain/video_edit.dart';
import 'package:dzeroth/features/posts/presentation/media_viewer/photo_bottom_panel.dart';
import 'package:dzeroth/features/posts/presentation/media_viewer/post_video_viewer.dart';
import 'package:dzeroth/features/posts/presentation/media_viewer/video_scrubber.dart';
import 'package:dzeroth/features/posts/presentation/media_viewer/viewer_post_pane.dart';
import 'package:dzeroth/shared/widgets/post/media/picture_in_picture.dart';
import 'package:dzeroth/shared/widgets/post/media/post_media.dart';
import 'package:dzeroth/shared/widgets/post/media/post_video.dart';
import 'package:dzeroth/shared/widgets/post/media/video_dock.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/helpers/dz_finders.dart';
import '../../../../support/rigs/photo_viewer_rig.dart';

/// The video viewer on tablets and desktop: the picture, its controls under
/// it, the post and the next video beside it, and full screen.
void main() {
  late PhotoViewerRig rig;
  setUp(() => rig = PhotoViewerRig());
  tearDown(() => rig.dispose());

  const tablet = Size(1024, 768);
  const desktop = Size(1440, 900);

  Finder pane() => find.byType(ViewerPostPane);
  Finder inPane(Finder f) => find.descendant(of: pane(), matching: f);
  Finder more() => find.descendant(
    of: find.byType(PostVideoViewer),
    matching: find.ancestor(
      of: findDz(DzIcons.moreVertical),
      matching: find.byType(IconButton),
    ),
  );
  Rect picture(WidgetTester tester) => tester.getRect(find.byType(PostVideo));

  Future<void> open(
    WidgetTester tester, {
    Size size = tablet,
    int videos = 1,
    int labels = 0,
    double textScale = 1,
    VideoDock? dock,
  }) => rig.open(
    tester,
    size: size,
    textScale: textScale,
    dock: dock,
    view: rig.video(labels: labels),
    next: [
      for (var n = 2; n <= videos; n++)
        rig.video(n: n, author: 'Nikhil Bose', text: 'Fog on the line, $n.'),
    ],
  );

  for (final (size, width) in [(tablet, 344.0), (desktop, 384.0)]) {
    testWidgets('${size.width.toInt()}: the controls are under the picture, '
        'the post beside it', (tester) async {
      await open(tester, size: size);
      expect(tester.getSize(pane()).width, width);
      final clip = picture(tester);
      expect(clip.right, lessThan(tester.getRect(pane()).left));
      final seek = tester.getRect(find.byType(VideoScrubber));
      final play = tester.getRect(find.byTooltip('Pause video'));
      expect(seek.top, greaterThanOrEqualTo(clip.bottom));
      expect(play.top, greaterThanOrEqualTo(seek.bottom - 1));
      expect(seek.width, closeTo(clip.width, 1));
      expect(find.text('0:00 / 0:12'), findsOneWidget);
      expect(find.text('1x'), findsOneWidget);
      expect(find.byTooltip('Full screen'), findsOneWidget);
      expect(find.byType(PhotoBottomPanel), findsNothing);
      // The post, its replies and the reply bar; not the clip again.
      expect(inPane(find.textContaining('Loop done.')), findsOneWidget);
      expect(inPane(find.text('Post your reply')), findsOneWidget);
      expect(inPane(find.byType(PostMedia)), findsNothing);
    });
  }

  testWidgets('a click plays and pauses, a hold plays at 2x', (tester) async {
    await open(tester);
    expect(rig.player().value.isPlaying, isTrue);
    await tester.tapAt(picture(tester).center);
    await rig.settle(tester);
    expect(rig.player().value.isPlaying, isFalse);
    await tester.tapAt(picture(tester).center);
    await rig.settle(tester);
    expect(rig.player().value.isPlaying, isTrue);
    final hold = await tester.startGesture(picture(tester).center);
    await tester.pump(const Duration(milliseconds: 600));
    expect(rig.player().value.playbackSpeed, 2);
    await hold.up();
    await tester.pump();
    expect(rig.player().value.playbackSpeed, 1);
  });

  testWidgets('the speed button and the time label work as on a phone', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text('1x'));
    await tester.pump();
    expect(rig.player().value.playbackSpeed, 1.25);
    await tester.tap(find.text('0:00 / 0:12'));
    await tester.pump();
    expect(find.text('-0:12'), findsOneWidget);
  });

  testWidgets('a portrait clip leaves the controls room', (tester) async {
    await rig.open(
      tester,
      size: tablet,
      view: rig.video(size: const Size(1080, 1920)),
    );
    expect(tester.takeException(), isNull);
    expect(find.byTooltip('Full screen'), findsOneWidget);
  });

  group('the next video', () {
    testWidgets('stands beside the clip with the Auto-advance switch, and a '
        'click goes to it', (tester) async {
      await open(tester, videos: 2);
      expect(inPane(find.text('Up next')), findsOneWidget);
      expect(inPane(find.text('Fog on the line, 2.')), findsOneWidget);
      expect(inPane(find.text('Nikhil Bose')), findsOneWidget);
      expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
      await tester.tap(find.text('Fog on the line, 2.'));
      await rig.settle(tester);
      expect(rig.player(2).value.isPlaying, isTrue);
      // Its post is beside it now, and nothing comes after it.
      expect(inPane(find.textContaining('Fog on the line')), findsOneWidget);
      expect(find.text('Up next'), findsNothing);
    });

    testWidgets('starts at the end of a clip, unless Auto-advance is off', (
      tester,
    ) async {
      await open(tester, videos: 2);
      await tester.tap(find.byType(Switch));
      await tester.pump();
      final first = rig.player();
      first.value = first.value.copyWith(isCompleted: true, isPlaying: false);
      await rig.settle(tester);
      expect(first.value.isPlaying, isTrue, reason: 'it starts again');
      expect(first.disposed, isFalse);
      first.value = first.value.copyWith(isCompleted: false);
      await tester.tap(find.byType(Switch));
      await tester.pump();
      first.value = first.value.copyWith(isCompleted: true, isPlaying: false);
      await rig.settle(tester);
      expect(rig.player(2).value.isPlaying, isTrue);
    });

    testWidgets('the arrows beside the clip and the arrow keys turn to it', (
      tester,
    ) async {
      await open(tester, videos: 3);
      final next = tester.getRect(find.byTooltip('Next video'));
      expect(next.left, greaterThanOrEqualTo(picture(tester).right));
      await tester.tap(find.byTooltip('Next video'));
      await rig.settle(tester);
      expect(rig.player(2).value.isPlaying, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await rig.settle(tester);
      expect(rig.player(3).value.isPlaying, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await rig.settle(tester);
      expect(rig.player(2).value.isPlaying, isTrue);
    });
  });

  testWidgets('one video has no arrows', (tester) async {
    await open(tester);
    expect(find.byTooltip('Next video'), findsNothing);
    expect(find.text('Up next'), findsNothing);
  });

  testWidgets('Space plays and pauses, left and right seek; not while a reply '
      'is typed', (tester) async {
    await open(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(rig.player().value.isPlaying, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(rig.player().value.position, const Duration(seconds: 5));
    await tester.enterText(inPane(find.byType(EditableText)), 'Nice');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(rig.player().value.position, const Duration(seconds: 5));
    expect(rig.player().value.isPlaying, isFalse);
  });

  testWidgets('Hide post keeps one row under the clip', (tester) async {
    await open(tester);
    final before = picture(tester).width;
    await tester.tap(find.text('Hide post'));
    await rig.settle(tester);
    expect(pane(), findsNothing);
    expect(picture(tester).width, greaterThan(before));
    expect(find.text('Rahul Nair'), findsOneWidget);
    expect(rig.players, hasLength(1), reason: 'the same player goes on');
    expect(rig.player().disposed, isFalse);
    await tester.tap(find.text('Show post'));
    await rig.settle(tester);
    expect(pane(), findsOneWidget);
  });

  testWidgets('a tall tablet keeps the panel under the clip', (tester) async {
    await open(tester, size: const Size(744, 1133));
    expect(pane(), findsNothing);
    final panel = tester.getRect(find.byType(PhotoBottomPanel));
    expect(
      tester.getRect(find.byTooltip('Pause video')).bottom,
      lessThanOrEqualTo(panel.top),
    );
    expect(find.text('Show post'), findsOneWidget);
  });

  testWidgets('the menu has the phone sheet\'s choices', (tester) async {
    await open(tester, videos: 2);
    await tester.tap(more());
    await rig.settle(tester);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('View post'), findsOneWidget);
    expect(find.text('Report post'), findsOneWidget);
    expect(find.text('Save video'), findsNothing, reason: 'not allowed');
    expect(find.text('On'), findsOneWidget);
    await tester.tap(find.text('On'));
    await rig.settle(tester);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
  });

  testWidgets('a clip made with AI says so, a sensitive one asks first', (
    tester,
  ) async {
    await open(tester, labels: VideoLabel.ai.bit);
    expect(find.text('Made with AI'), findsOneWidget);
    await open(tester, labels: VideoLabel.nudity.bit);
    expect(find.text('Show video'), findsOneWidget);
    await tester.tap(find.text('Show video'));
    await rig.settle(tester);
    expect(rig.player().value.isPlaying, isTrue);
  });

  testWidgets('the mini player takes the clip over', (tester) async {
    final dock = VideoDock(
      pip: PictureInPicture(
        channel: const MethodChannel('dzeroth/pip-viewer-test'),
        supported: false,
      ),
    );
    addTearDown(dock.dispose);
    await open(tester, dock: dock);
    final clip = rig.player();
    await tester.tap(find.byTooltip('Mini player'));
    await rig.settle(tester);
    expect(dock.docked?.player, same(clip));
    expect(clip.disposed, isFalse);
    expect(find.text('Timeline'), findsOneWidget);
  });

  group('full screen', () {
    Future<void> enter(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Full screen'));
      await rig.settle(tester);
    }

    testWidgets('the clip fills the window with the controls over it, and the '
        'same player goes on', (tester) async {
      await open(tester);
      await enter(tester);
      expect(picture(tester), Offset.zero & tablet);
      expect(pane(), findsNothing);
      expect(find.byTooltip('Close media'), findsNothing);
      expect(find.text('Videos'), findsNothing);
      expect(rig.players, hasLength(1));
      expect(rig.player().disposed, isFalse);
      await tester.tap(find.byTooltip('Exit full screen'));
      await rig.settle(tester);
      expect(pane(), findsOneWidget);
      expect(find.byTooltip('Close media'), findsOneWidget);
      expect(rig.player().disposed, isFalse);
    });

    testWidgets('Escape leaves full screen first, then the viewer', (
      tester,
    ) async {
      await open(tester);
      await enter(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await rig.settle(tester);
      expect(find.byType(PostVideoViewer), findsOneWidget);
      expect(find.byTooltip('Full screen'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await rig.settle(tester);
      expect(find.text('Timeline'), findsOneWidget);
    });

    testWidgets('the controls fade while it plays and come back when the '
        'pointer moves', (tester) async {
      await open(tester);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(400, 300));
      addTearDown(mouse.removePointer);
      await enter(tester);
      double shown() => tester
          .widget<AnimatedOpacity>(
            find
                .ancestor(
                  of: find.byTooltip('Exit full screen'),
                  matching: find.byType(AnimatedOpacity),
                )
                .first,
          )
          .opacity;
      await mouse.moveTo(const Offset(420, 310));
      await tester.pump();
      expect(shown(), 1);
      await tester.pump(const Duration(seconds: 4));
      expect(shown(), 0);
      await mouse.moveTo(const Offset(500, 320));
      await tester.pump();
      expect(shown(), 1);
      // Paused, they stay.
      await rig.player().pause();
      await tester.pump(const Duration(seconds: 4));
      expect(shown(), 1);
    });

    testWidgets('the controls stay for a screen reader', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(accessibleNavigation: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await open(tester);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(400, 300));
      addTearDown(mouse.removePointer);
      await enter(tester);
      await mouse.moveTo(const Offset(420, 310));
      await tester.pump();
      await tester.pump(const Duration(seconds: 10));
      final fade = find.ancestor(
        of: find.byTooltip('Exit full screen'),
        matching: find.byType(AnimatedOpacity),
      );
      expect(tester.widget<AnimatedOpacity>(fade.first).opacity, 1);
    });

    testWidgets('a tablet is not turned: no orientation is asked for', (
      tester,
    ) async {
      final calls = <MethodCall>[];
      await open(tester);
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          calls.add(call);
          return null;
        },
      );
      await enter(tester);
      await tester.tap(find.byTooltip('Exit full screen'));
      await rig.settle(tester);
      expect(calls.where((c) => c.method.contains('Orientations')), isEmpty);
      expect(
        calls.map((c) => c.arguments),
        contains('SystemUiMode.immersiveSticky'),
      );
    });
  });

  for (final size in [const Size(600, 900), const Size(840, 700), desktop]) {
    testWidgets('${size.width.toInt()} at 200 % text: nothing overflows', (
      tester,
    ) async {
      await open(tester, size: size, videos: 2, textScale: 2);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Full screen'));
      await rig.settle(tester);
      expect(tester.takeException(), isNull);
    });
  }
}
