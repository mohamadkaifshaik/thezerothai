import 'dart:io';

import 'package:dzeroth/shared/widgets/post/media/post_video.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/fakes/drawn_video.dart';

/// In a browser a playing clip is the page's own video element, which keeps
/// the taps on it: only what the app draws over it (the time left) heard them.
/// The clip lets them through, so a tap anywhere on it counts.
void main() {
  testWidgets('a tap anywhere on a playing clip reaches what is under it', (
    tester,
  ) async {
    useTapKeepingVideo();
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 320,
            height: 180,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => taps++,
              child: PostVideo(
                url: 'https://cdn.example/v.mp4',
                poster: const ColoredBox(color: Colors.grey),
                startOnOpen: true,
                createController: (url) => DrawnVideoController(Uri.parse(url)),
                onViewerPlayer: (_, _) {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    final clip = tester.getRect(find.byType(PostVideo));
    await tester.tapAt(clip.center);
    await tester.tapAt(clip.topRight + const Offset(-12, 12));
    await tester.tapAt(clip.bottomLeft + const Offset(12, -12));

    expect(taps, 3);
    await tester.pumpWidget(const SizedBox());
  });

  test('every clip of the app is drawn by VideoPicture', () {
    final bare = <String>[];
    for (final file in Directory(
      'lib',
    ).listSync(recursive: true).whereType<File>()) {
      final path = file.path.replaceAll(r'\', '/');
      if (!path.endsWith('.dart') || path.endsWith('/video_picture.dart')) {
        continue;
      }
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (RegExp(r'(?<!\w)VideoPlayer\(').hasMatch(lines[i])) {
          bare.add('$path:${i + 1}');
        }
      }
    }
    expect(
      bare,
      isEmpty,
      reason:
          'A bare VideoPlayer keeps the taps on it in a browser. '
          'Draw the clip with VideoPicture.',
    );
  });
}
