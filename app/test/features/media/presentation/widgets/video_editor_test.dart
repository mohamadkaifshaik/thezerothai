import 'dart:typed_data';

import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/media/data/video/video_source.dart';
import 'package:dzeroth/features/media/domain/edit_layer.dart';
import 'package:dzeroth/features/media/domain/photo_edit.dart';
import 'package:dzeroth/features/media/domain/video_edit.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/editor_chrome.dart';
import 'package:dzeroth/features/media/presentation/widgets/video_editor.dart';
import 'package:dzeroth/features/media/presentation/widgets/video_editor/video_stage.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/fakes/fake_video_controller.dart';

class _Harness {
  VideoProject? result;
  bool closed = false;
}

Future<_Harness> _open(
  WidgetTester tester, {
  Duration length = const Duration(seconds: 10),
  VideoProject? initial,
  bool opening = true,
  ValueNotifier<bool>? visible,
  Future<void> Function(VideoProject)? onSaveCopy,
  Future<Uint8List?> Function(String, Duration)? frameAt,
  CoverEditor? editCover,
  Size size = const Size(400, 860),
  double textScale = 1,
}) async {
  final harness = _Harness();
  tester.view.physicalSize = size;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(brightness: Brightness.light),
      builder: visible == null
          ? null
          : (_, child) => ValueListenableBuilder<bool>(
              valueListenable: visible,
              child: child,
              builder: (_, enabled, child) =>
                  TickerMode(enabled: enabled, child: child!),
            ),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async {
                harness.result = await showVideoEditor(
                  context,
                  'clip.mp4',
                  initial,
                  opening: opening,
                  onSaveCopy: onSaveCopy,
                  player: (_) => FakeVideoController(
                    Uri.parse('https://example.invalid/clip.mp4'),
                    length: length,
                  ),
                  filmstrip: (_, _, _) async => const <Uint8List>[],
                  frameAt: frameAt ?? (_, _) async => Uint8List(4),
                  editCover: editCover ?? (_, _, _) async => null,
                );
                harness.closed = true;
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return harness;
}

Future<void> _tap(WidgetTester tester, String label) async {
  await tester.tap(find.bySemanticsLabel(label).last);
  await tester.pumpAndSettle();
}

VoidCallback? _actionOf(WidgetTester tester, String label) {
  final node = tester.getSemantics(find.bySemanticsLabel(label).last);
  return node.getSemanticsData().hasAction(SemanticsAction.tap) ? () {} : null;
}

void main() {
  testWidgets('hidden editor stops its clip without abandoning the edit', (
    tester,
  ) async {
    final visible = ValueNotifier(true);
    addTearDown(visible.dispose);
    final harness = await _open(tester, visible: visible);
    await tester.tap(find.byTooltip('Play'));
    await tester.pump();
    expect(find.byTooltip('Pause'), findsOneWidget);
    visible.value = false;
    await tester.pump();
    await tester.pump();
    expect(find.byTooltip('Play'), findsOneWidget);
    visible.value = true;
    await tester.pump();
    expect(find.byTooltip('Play'), findsOneWidget);
    expect(harness.closed, isFalse);
  });

  testWidgets('the Edit video screen: ✕, Next, time, strip and tools', (
    tester,
  ) async {
    await _open(tester);
    expect(find.text('Edit video'), findsOneWidget);
    expect(find.text('Next'), findsOneWidget);
    expect(find.bySemanticsLabel('Cancel'), findsOneWidget);
    expect(find.text('0:00.0 / 0:10'), findsOneWidget);
    for (final label in ['Trim', 'Captions', 'Text', 'Cover', 'Settings']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    // No gallery here, so no Save.
    expect(find.text('Save'), findsNothing);
    expect(find.byKey(kVideoStageFrameKey), findsOneWidget);
  });

  testWidgets('just picked: ✕ with no change keeps the clip unedited', (
    tester,
  ) async {
    final h = await _open(tester);
    await _tap(tester, 'Cancel');
    expect(find.text('Discard edits?'), findsNothing);
    expect(h.closed, isTrue);
    expect(identical(h.result, uneditedVideo), isTrue);
  });

  testWidgets('just picked: Next returns the whole clip as the range', (
    tester,
  ) async {
    final h = await _open(tester);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(h.result!.range, (
      start: Duration.zero,
      end: const Duration(seconds: 10),
      muted: false,
    ));
    expect(h.result!.overlay, isNull);
  });

  testWidgets('✕ after a change asks, and Discard keeps the clip unedited', (
    tester,
  ) async {
    final h = await _open(tester);
    await tester.tap(find.byTooltip('Mute'));
    await tester.pumpAndSettle();
    await _tap(tester, 'Cancel');
    expect(find.text('Discard edits?'), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(h.closed, isFalse);
    await _tap(tester, 'Cancel');
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(identical(h.result, uneditedVideo), isTrue);
  });

  testWidgets('re-edit: unchanged Next and ✕ return nothing', (tester) async {
    const initial = VideoProject(
      range: (
        start: Duration(seconds: 1),
        end: Duration(seconds: 4),
        muted: true,
      ),
    );
    var h = await _open(tester, initial: initial, opening: false);
    expect(find.text('0:01.0 / 0:10'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(h.closed, isTrue);
    expect(h.result, isNull);

    h = await _open(tester, initial: initial, opening: false);
    await _tap(tester, 'Cancel');
    expect(h.result, isNull);
  });

  testWidgets('Trim: Cancel drops the change, Done keeps it', (tester) async {
    final h = await _open(tester);
    await _tap(tester, 'Trim');
    expect(find.text('Done'), findsOneWidget);
    expect(find.text('10s'), findsOneWidget);
    expect(find.text('0:10.0'), findsOneWidget);

    tester.semantics.increase(find.semantics.byLabel('Trim start'));
    await tester.pumpAndSettle();
    expect(find.text('9.5s'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Edit video'), findsOneWidget);

    await _tap(tester, 'Trim');
    for (var i = 0; i < 4; i++) {
      tester.semantics.decrease(find.semantics.byLabel('Trim end'));
      await tester.pumpAndSettle();
    }
    expect(find.text('8s'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(h.result!.range.end, const Duration(seconds: 8));
  });

  testWidgets('a clip over 5 minutes must be trimmed to post', (tester) async {
    final h = await _open(tester, length: const Duration(minutes: 6));
    expect(
      find.text('Trim the video to 5 minutes or less to post it.'),
      findsOneWidget,
    );
    expect(_actionOf(tester, 'Next'), isNull);
    // ✕ cancels the pick: it cannot be posted unedited.
    await _tap(tester, 'Cancel');
    expect(h.closed, isTrue);
    expect(h.result, isNull);
  });

  testWidgets('Text: typed text lands on the video and in the project', (
    tester,
  ) async {
    final h = await _open(tester);
    await _tap(tester, 'Text');
    expect(find.text('Text'), findsWidgets);
    await tester.enterText(find.byType(TextField), 'Hello');
    await tester.pump();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Edit video'), findsOneWidget);
    expect(find.bySemanticsLabel('Video text: Hello'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    final overlay = h.result!.overlay!;
    expect(overlay.text, 'Hello');
    expect((overlay.x, overlay.y), (0.5, 0.5));
  });

  testWidgets('Text: dragging the text onto the trash removes it', (
    tester,
  ) async {
    final h = await _open(
      tester,
      initial: const VideoProject(
        range: (start: Duration.zero, end: Duration(seconds: 10), muted: false),
        overlay: TextLayer('Bye'),
      ),
      opening: false,
    );
    final text = find.bySemanticsLabel('Video text: Bye');
    final gesture = await tester.startGesture(tester.getCenter(text));
    await gesture.moveBy(const Offset(0, 20));
    await tester.pump();
    expect(find.byType(TrashTarget), findsOneWidget);
    final trash = tester.getCenter(find.byType(TrashTarget));
    await gesture.moveTo(trash);
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Video text: Bye'), findsNothing);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(h.result!.overlay, isNull);
  });

  testWidgets('Settings: the content flags and downloads switch', (
    tester,
  ) async {
    final h = await _open(tester);
    await _tap(tester, 'Settings');
    expect(find.text('Content settings'), findsOneWidget);
    await tester.tap(find.text('Nudity'));
    await tester.tap(find.text('Allow downloads'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(h.result!.labels, VideoLabel.nudity.bit | kAllowVideoDownload);
  });

  testWidgets('Cover: picking a frame on the strip', (tester) async {
    final h = await _open(tester);
    await _tap(tester, 'Cover');
    expect(find.text('Cover'), findsWidgets);
    expect(find.text('Upload new'), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      tester.semantics.increase(find.semantics.byLabel('Cover frame'));
      await tester.pumpAndSettle();
    }
    expect(find.text('0:01.5'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(h.result!.coverFrame, const Duration(milliseconds: 1500));
  });

  testWidgets('Cover: Edit cover opens the chosen frame in the photo editor', (
    tester,
  ) async {
    final frame = Uint8List.fromList([1, 2, 3]);
    final edited = Uint8List.fromList([9]);
    const look = PhotoEdit(quarterTurns: 1);
    Duration? grabbedAt;
    final seen = <(Uint8List, PhotoEdit)>[];
    final h = await _open(
      tester,
      frameAt: (_, at) async {
        grabbedAt = at;
        return frame;
      },
      editCover: (_, source, edit) async {
        seen.add((source, edit));
        return (image: edited, edit: look);
      },
    );
    await _tap(tester, 'Cover');
    tester.semantics.increase(find.semantics.byLabel('Cover frame'));
    await tester.pumpAndSettle();
    await _tap(tester, 'Edit cover');
    expect(grabbedAt, const Duration(milliseconds: 500));
    expect(seen.single, (frame, PhotoEdit.none));
    expect(find.bySemanticsLabel('Use a video frame'), findsOneWidget);

    // A second edit starts from the same frame and the edit so far.
    await _tap(tester, 'Edit cover');
    expect(seen.last, (frame, look));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    final project = h.result!;
    expect(identical(project.coverImage, edited), isTrue);
    expect(identical(project.coverSource, frame), isTrue);
    expect(project.coverEdit, look);
    expect(project.coverFrame, const Duration(milliseconds: 500));
  });

  testWidgets('Cover: undoing every edit of a frame goes back to the frame', (
    tester,
  ) async {
    var pass = 0;
    final h = await _open(
      tester,
      editCover: (_, source, _) async => pass++ == 0
          ? (image: Uint8List(1), edit: const PhotoEdit(quarterTurns: 1))
          : (image: source, edit: PhotoEdit.none),
    );
    await _tap(tester, 'Cover');
    await _tap(tester, 'Edit cover');
    await _tap(tester, 'Edit cover');
    expect(find.bySemanticsLabel('Use a video frame'), findsNothing);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(h.result!.coverImage, isNull);
    expect(h.result!.coverSource, isNull);
  });

  testWidgets('Cover: a frame that cannot be read says so', (tester) async {
    var opened = false;
    await _open(
      tester,
      frameAt: (_, _) async => null,
      editCover: (_, _, _) async {
        opened = true;
        return null;
      },
    );
    await _tap(tester, 'Cover');
    await _tap(tester, 'Edit cover');
    expect(opened, isFalse);
    expect(find.text("Couldn't open this frame. Try another."), findsOneWidget);
  });

  const captioned = VideoProject(
    range: (
      start: Duration(seconds: 1),
      end: Duration(seconds: 8),
      muted: false,
    ),
    captions: [
      (start: Duration(seconds: 2), end: Duration(seconds: 4), text: 'First'),
      (start: Duration(seconds: 5), end: Duration(seconds: 6), text: 'Second'),
    ],
  );

  testWidgets('Cancel in Captions across a keyboard resize drops the '
      'correction and keeps the trim', (tester) async {
    final h = await _open(tester, initial: captioned);
    await _tap(tester, 'Captions');
    await tester.tap(find.text('First'));
    await tester.pumpAndSettle();
    addTearDown(tester.view.resetViewInsets);
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      tester.getRect(find.byType(TextField)).bottom,
      lessThanOrEqualTo(860 - 280),
    );
    await tester.enterText(find.byType(TextField), 'Discard this');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(h.result!.range, captioned.range);
    expect(h.result!.captions, captioned.captions);
  });

  testWidgets('Captions are corrected in the list, one after another', (
    tester,
  ) async {
    final h = await _open(tester, initial: captioned);
    await _tap(tester, 'Captions');
    expect(find.text('2 captions'), findsOneWidget);
    await tester.tap(find.text('First'));
    await tester.pumpAndSettle();
    // The video shows the caption's moment.
    expect(find.text('0:02.0 / 0:10'), findsOneWidget);
    await tester.enterText(find.byType(TextField), ' First, corrected ');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Second'));
    await tester.pumpAndSettle();
    expect(find.text('First, corrected'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Second, corrected');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(h.result!.captions.map((c) => c.text), [
      'First, corrected',
      'Second, corrected',
    ]);
    expect(h.result!.captions.first.start, const Duration(seconds: 2));
  });

  testWidgets('a caption goes when emptied, or with its bin', (tester) async {
    final h = await _open(tester, initial: captioned);
    await _tap(tester, 'Captions');
    await tester.tap(find.text('First'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '  ');
    // Opening the next one drops the emptied one before it.
    await tester.tap(find.text('Second'));
    await tester.pumpAndSettle();
    expect(find.text('1 caption'), findsOneWidget);
    expect(find.text('0:05.0 / 0:10'), findsOneWidget);
    await tester.tap(find.byTooltip('Remove this caption'));
    await tester.pumpAndSettle();
    expect(find.text('Import file'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(h.result!.captions, isEmpty);
  });

  testWidgets('Remove takes every caption', (tester) async {
    final h = await _open(tester, initial: captioned);
    await _tap(tester, 'Captions');
    await _tap(tester, 'Remove all captions');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(h.result!.captions, isEmpty);
  });

  testWidgets('every tool fits a 320 x 568 phone at 2x text', (tester) async {
    await _open(
      tester,
      initial: captioned,
      size: const Size(320, 568),
      textScale: 2,
    );
    expect(tester.takeException(), isNull);
    for (final tool in ['Trim', 'Captions', 'Text', 'Cover']) {
      final button = find.widgetWithText(EditorToolButton, tool);
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: tool);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('Captions without a transcriber offers the file import', (
    tester,
  ) async {
    await _open(tester);
    await _tap(tester, 'Captions');
    expect(find.text('Import a caption file (SRT or WebVTT).'), findsOneWidget);
    expect(find.text('Generate'), findsNothing);
    expect(find.bySemanticsLabel('Import file'), findsOneWidget);
  });
}
