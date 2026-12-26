import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/features/media/domain/edit_layer.dart';
import 'package:dzeroth/features/media/domain/video_edit.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/editor_chrome.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/editor_frame.dart';
import 'package:dzeroth/features/media/presentation/widgets/video_editor.dart';
import 'package:dzeroth/features/media/presentation/widgets/video_editor/video_stage.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/helpers/dz_finders.dart';
import '../../../../support/fakes/fake_video_controller.dart';
import '../../../../support/rigs/tablet_modal_harness.dart';
import 'photo_editor/editor_harness.dart' show pillEnabled;

/// The video editor on the tablet and desktop layouts: the whole window, the
/// tools at the start, the settings at the end and the timeline below.

const _captions = <VideoCaption>[
  (
    start: Duration(seconds: 2),
    end: Duration(seconds: 4),
    text: 'Right, helmets on.',
  ),
  (
    start: Duration(seconds: 5),
    end: Duration(seconds: 8),
    text: 'Two chai stops.',
  ),
];

const _project = VideoProject(
  range: (start: Duration(seconds: 1), end: Duration(seconds: 9), muted: false),
  overlay: TextLayer('Sunday loop', y: 0.3),
  captions: _captions,
);

class _Harness {
  VideoProject? result;
  bool closed = false;
  late FakeVideoController player;
}

Future<_Harness> _open(
  WidgetTester tester, {
  double width = 1440,
  double height = 900,
  double textScale = 1,
  Duration length = const Duration(seconds: 10),
  VideoProject? initial = _project,
}) async {
  final h = _Harness();
  await pumpTabletModalHost(
    tester,
    width: width,
    height: height,
    textScale: textScale,
    trigger: (context) => TextButton(
      onPressed: () async {
        h.result = await showVideoEditor(
          context,
          'clip.mp4',
          initial,
          player: (_) => h.player = FakeVideoController(
            Uri.parse('https://example.invalid/clip.mp4'),
            length: length,
          ),
          filmstrip: (_, _, _) async => const <Uint8List>[],
          frameAt: (_, _) async => null,
          editCover: (_, _, _) async => null,
        );
        h.closed = true;
      },
      child: const Text('open'),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return h;
}

Finder _rail(String label) => find.widgetWithText(EditorRailButton, label);

Future<void> _tool(WidgetTester tester, String label) async {
  await tester.tap(_rail(label));
  await tester.pumpAndSettle();
}

Future<void> _press(WidgetTester tester, String text) async {
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

void main() {
  for (final (w, h, scale) in [
    (1024.0, 768.0, 1.0),
    (1440.0, 900.0, 1.0),
    (1440.0, 900.0, 2.0),
    (900.0, 420.0, 1.0),
  ]) {
    testWidgets('${w.toInt()} x ${h.toInt()}, ${scale}x text: the whole '
        'window, the timeline under the video', (tester) async {
      await _open(tester, width: w, height: h, textScale: scale);
      expect(tester.takeException(), isNull);
      expect(find.byType(BottomSheet), findsNothing);
      expect(
        tester.getRect(find.byType(VideoEditorView)),
        Rect.fromLTWH(0, 0, w, h),
      );
      final video = tester.getRect(find.byKey(kVideoStageFrameKey));
      expect(video.height, greaterThan(60));
      expect(tester.getRect(_rail('Trim')).right, lessThan(video.left));
      expect(
        tester.getRect(find.text('This video')).left,
        greaterThan(video.right),
      );
      expect(
        tester.getRect(find.bySemanticsLabel('Trim start')).top,
        greaterThan(video.bottom),
      );
    });
  }

  testWidgets('744 x 1133: the phone\'s arrangement in the whole window', (
    tester,
  ) async {
    await _open(tester, width: 744, height: 1133);
    expect(tester.takeException(), isNull);
    expect(
      tester.getRect(find.byType(VideoEditorView)),
      const Rect.fromLTWH(0, 0, 744, 1133),
    );
    expect(find.byType(EditorToolButton), findsNWidgets(5));
    expect(find.bySemanticsLabel('Trim start'), findsNothing);
  });

  testWidgets('the main panel says what is kept and what the cover is', (
    tester,
  ) async {
    await _open(tester);
    expect(
      find.text('8s, from 0:01 to 0:09. A video can be up to 5 minutes.'),
      findsOneWidget,
    );
    expect(find.text('Frame at 0:01'), findsOneWidget);
    expect(find.text('Keeping 8s of 10s'), findsOneWidget);
  });

  testWidgets('the timeline trims without opening Trim', (tester) async {
    final h = await _open(tester);
    tester.semantics.decrease(find.semantics.byLabel('Trim end'));
    await tester.pumpAndSettle();
    expect(find.text('Keeping 7.5s of 10s'), findsOneWidget);
    await _press(tester, 'Next');
    expect(h.result!.range.end, const Duration(milliseconds: 8500));
  });

  testWidgets('a click on the strip moves the playhead', (tester) async {
    final h = await _open(tester);
    final strip = tester.getRect(find.bySemanticsLabel('Video position'));
    await tester.tapAt(strip.center);
    await tester.pumpAndSettle();
    expect(h.player.value.position.inMilliseconds, closeTo(5000, 60));
    expect(find.textContaining('0:05.0 / 0:10'), findsOneWidget);
  });

  testWidgets('a caption on the timeline opens it for correction', (
    tester,
  ) async {
    final h = await _open(tester);
    await tester.tap(
      find.bySemanticsLabel('Caption 0:05.0 to 0:08.0: Two chai stops.'),
    );
    await tester.pumpAndSettle();
    expect(find.text('2 captions'), findsOneWidget);
    expect(h.player.value.position, const Duration(seconds: 5));
    await tester.enterText(find.byType(TextField), 'Two chai stops, ok?');
    await tester.pumpAndSettle();
    await _press(tester, 'Done');
    await _press(tester, 'Next');
    expect(h.result!.captions.map((c) => c.text), [
      'Right, helmets on.',
      'Two chai stops, ok?',
    ]);
  });

  testWidgets('the text on the timeline opens Text', (tester) async {
    await _open(tester);
    await tester.tap(find.bySemanticsLabel('Text: Sunday loop'));
    await tester.pumpAndSettle();
    expect(find.text('Font'), findsOneWidget);
    // The timeline stays under the video.
    expect(find.bySemanticsLabel('Trim start'), findsOneWidget);
  });

  testWidgets('choosing another tool keeps the open one\'s changes', (
    tester,
  ) async {
    final h = await _open(tester);
    await _tool(tester, 'Settings');
    expect(find.text('Content flags'), findsOneWidget);
    await _press(tester, 'Nudity');
    await _tool(tester, 'Text');
    await tester.enterText(find.byType(TextField), 'Monday loop');
    await tester.pump();
    await _tool(tester, 'Trim');
    expect(find.text('Starts'), findsOneWidget);
    await _press(tester, 'Done');
    await _press(tester, 'Next');
    expect(h.result!.labels, VideoLabel.nudity.bit);
    expect(h.result!.overlay!.text, 'Monday loop');
  });

  testWidgets('every tool fits a tablet with its keyboard open', (
    tester,
  ) async {
    await _open(tester, width: 1024, height: 768);
    addTearDown(tester.view.resetViewInsets);
    tester.view.viewInsets = const FakeViewPadding(bottom: 380);
    await tester.pumpAndSettle();
    for (final tool in ['Trim', 'Captions', 'Text', 'Cover', 'Settings']) {
      final button = _rail(tool);
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await _tool(tester, tool);
      expect(tester.takeException(), isNull, reason: tool);
      expect(
        tester.getRect(find.byKey(kVideoStageFrameKey)).height,
        greaterThan(60),
        reason: tool,
      );
      expect(find.text('Done').hitTestable(), findsOneWidget, reason: tool);
    }
  });

  testWidgets('Cancel in Settings puts the switches back', (tester) async {
    final h = await _open(tester);
    await _tool(tester, 'Settings');
    await _press(tester, 'Allow downloads');
    await _press(tester, 'Cancel');
    expect(find.text('This video'), findsOneWidget);
    await _press(tester, 'Next');
    expect(h.closed, isTrue);
    expect(h.result, isNull, reason: 'nothing changed');
  });

  testWidgets('Cover: the frame is chosen on the timeline', (tester) async {
    final h = await _open(tester);
    await _tool(tester, 'Cover');
    expect(find.bySemanticsLabel('Trim start'), findsNothing);
    expect(find.text('How it looks before the video plays'), findsOneWidget);
    tester.semantics.increase(find.semantics.byLabel('Cover frame'));
    await tester.pumpAndSettle();
    expect(find.text('0:01.5'), findsWidgets);
    await _press(tester, 'Done');
    await _press(tester, 'Next');
    expect(h.result!.coverFrame, const Duration(milliseconds: 1500));
  });

  testWidgets('an open tool: Next waits, ✕ keeps its changes and asks', (
    tester,
  ) async {
    final h = await _open(tester);
    await _tool(tester, 'Settings');
    expect(pillEnabled(tester, 'Next'), isFalse);
    await _press(tester, 'Violence');
    await tester.tap(findDz(DzIcons.close));
    await tester.pumpAndSettle();
    expect(find.text('Discard edits?'), findsOneWidget);
    await _press(tester, 'Keep editing');
    await _press(tester, 'Next');
    expect(h.result!.labels, VideoLabel.violence.bit);
  });

  testWidgets('Esc cancels a tool, then closes', (tester) async {
    final h = await _open(tester);
    await _tool(tester, 'Trim');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('This video'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(h.closed, isTrue);
  });

  testWidgets('the mouse wheel over the text resizes it', (tester) async {
    final h = await _open(tester);
    final mouse = TestPointer(1, PointerDeviceKind.mouse);
    final text = tester.getCenter(
      find.bySemanticsLabel('Video text: Sunday loop'),
    );
    await tester.sendEventToBinding(mouse.hover(text));
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, -20)));
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, -20)));
    await tester.pumpAndSettle();
    await _press(tester, 'Next');
    expect(h.result!.overlay!.scale, moreOrLessEquals(1.1025));
  });

  testWidgets('over 5 minutes: said in the panel, Next off until trimmed', (
    tester,
  ) async {
    await _open(tester, length: const Duration(minutes: 6), initial: null);
    expect(
      find.text('Trim the video to 5 minutes or less to post it.'),
      findsOneWidget,
    );
    expect(pillEnabled(tester, 'Next'), isFalse);
  });
}
