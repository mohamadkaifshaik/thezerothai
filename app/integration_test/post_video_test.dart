import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dzeroth/features/media/data/video/platform_video_transcoder.dart';
import 'package:dzeroth/features/media/data/video/video_source.dart';
import 'package:dzeroth/features/media/domain/image_processor.dart';
import 'package:dzeroth/features/media/domain/processing_cancellation.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/shared/widgets/post/media/post_media.dart';
import 'package:dzeroth/shared/widgets/post/media/post_video.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:integration_test/integration_test.dart';

// One second of synthetic blue VP9 video, 64 x 48, with no audio.
const _webm =
    'GkXfo59ChoEBQveBAULygQRC84EIQoKEd2VibUKHgQJChYECGFOAZwEAAAAAAAJiEU2bdLpN'
    'u4tTq4QVSalmU6yBoU27i1OrhBZUrmtTrIHGTbuMU6uEElTDZ1OsggEnTbuMU6uEHFO7a1Os'
    'ggJM7AEAAAAAAABZAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA'
    'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAVSalmoCrX'
    'sYMPQkBNgIRMYXZmV0GETGF2ZkSJiECPQAAAAAAAFlSua9yuAQAAAAAAAFPXgQFzxYgAAAAA'
    'AAAAAZyBACK1nIN1bmSGhVZfVlA5g4EBI+ODhAdzWUDgmLCBQLqBMJqBAlWwjFW5gQFVt4EB'
    'VbiBAlXugQDsAQAAAAAAAAIAABJUw2fUc3PRY8CLY8WIAAAAAAAAAAFnyJxFo4dFTkNPREVS'
    'RIePTGF2YyBsaWJ2cHgtdnA5Z8ihRaOIRFVSQVRJT05Eh5MwMDowMDowMS4wMDAwMDAwMDAA'
    'H0O2dUDG54EAo66BAACAgkmDQgAD8AL2ADgkHBhKAAAwYAAAE7//+/04ABH////6sdZ////+'
    'QYgAo5OBAH0AhgBAkpwAUAAAAyAAAFRwo5OBAPoAhgBAkpwATuAAAyAAAFRwo5OBAXcAhgBA'
    'kpwAUAAAAyAAAFRwo5OBAfQAhgBAkpwATUAAAyAAAFRwo5OBAnEAhgBAkpwAUAAAAyAAAFRw'
    'o5OBAu4AhgBAkpwATuAAAyAAAFRwo5OBA2sAhgBAkpwAUAAAAyAAAFRwHFO7a5G7j7OBALeK'
    '94EB8YIBgPCBAw==';

/// Kilobits per second the Android test's local server sends at; 0 sends at
/// once. The nightly run sets it (`--dart-define=VIDEO_THROTTLE_KBPS=256`, a
/// weak 3G link) so playback starts from a slow, chunked response the way it
/// does on a poor mobile network (media audit 4C.4).
const _throttleKbps = int.fromEnvironment('VIDEO_THROTTLE_KBPS');

/// Writes [bytes] to [response], at [_throttleKbps] when it is set: one chunk
/// every 100 ms, flushed, so the player sees a slow stream, not one late body.
Future<void> _send(HttpResponse response, List<int> bytes) async {
  if (_throttleKbps <= 0) {
    response.add(bytes);
    return;
  }
  final chunk = (_throttleKbps * 1000 ~/ 8 ~/ 10).clamp(1, bytes.length);
  for (var i = 0; i < bytes.length; i += chunk) {
    response.add(bytes.sublist(i, (i + chunk).clamp(0, bytes.length)));
    await response.flush();
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('prepares a WebM as an MP4 upload with a JPEG poster', (_) async {
    // The picker path has no usable WebM extension. Detect the container
    // from the bytes, just as the composer must for browser blob URLs.
    await withVideoPreview(base64Decode(_webm), (path) async {
      final clip = await preparePostVideo(
        XFile(path),
        const IsolateImageProcessor(),
        ProcessingCancellation(),
      );
      expect(clip.contentType, 'video/mp4');
      expect(ascii.decode(clip.fullBytes.sublist(4, 8)), 'ftyp');
      expect((clip.width, clip.height), (64, 48));
      expect(clip.thumbContentType, 'image/jpeg');
      expect(clip.thumbBytes.take(2), [0xff, 0xd8]);
      expect(clip.fullMd5, base64Encode(md5.convert(clip.fullBytes).bytes));
      expect(clip.thumbMd5, base64Encode(md5.convert(clip.thumbBytes).bytes));
    });
  });

  testWidgets('a tap on the feed poster plays the published MP4 inline', (
    tester,
  ) async {
    const port = int.fromEnvironment('MLS_VECTORS_PORT', defaultValue: 8089);
    var openedPost = false;
    final clip = common.MediaRef(
      url: 'http://127.0.0.1:$port/feed-clip.mp4',
      width: 64,
      height: 48,
      contentType: 'video/mp4',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: InkWell(
            onTap: () => openedPost = true,
            child: PostMedia(media: [clip]),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final poster = find.byTooltip('Play video');
    expect(find.byType(VideoPlayer), findsNothing);
    await tester.tapAt(tester.getTopLeft(poster) + const Offset(20, 20));
    final until = DateTime.now().add(const Duration(seconds: 15));
    VideoPlayerController? controller;
    while (DateTime.now().isBefore(until)) {
      await tester.pump(const Duration(milliseconds: 100));
      final player = find.byType(VideoPlayer);
      if (player.evaluate().isEmpty) continue;
      controller = tester.widget<VideoPlayer>(player).controller;
      if (controller.value.position > Duration.zero) break;
    }
    expect(openedPost, isFalse);
    expect(controller?.dataSource, clip.url);
    expect(controller!.value.position, greaterThan(Duration.zero));
  }, skip: !kIsWeb);

  testWidgets(
    'Community video plays, unmutes and pauses offscreen on Android',
    (tester) async {
      late final List<int> bytes;
      await withVideoPreview(base64Decode(_webm), (path) async {
        final output = '$path.playback.mp4';
        await MethodChannelVideoTranscoder().transcode(
          inputPath: path,
          outputPath: output,
          edit: const ClipEdit(),
          cancellation: ProcessingCancellation(),
        );
        bytes = await File(output).readAsBytes();
      });
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((request) async {
        request.response.headers.contentType = ContentType('video', 'mp4');
        request.response.contentLength = bytes.length;
        await _send(request.response, bytes);
        await request.response.close();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SafeArea(
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    SizedBox(
                      height: 240,
                      width: double.infinity,
                      child: PostVideo(
                        url: 'http://127.0.0.1:${server.port}/clip.mp4',
                        poster: const ColoredBox(color: Colors.black),
                        communityReferenceStyle: true,
                      ),
                    ),
                    const SizedBox(height: 1600),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

      Future<void> until(String phase, bool Function() ready) async {
        // A throttled run gets longer: the clip arrives over several seconds.
        final deadline = DateTime.now().add(
          Duration(seconds: _throttleKbps > 0 ? 45 : 15),
        );
        while (!ready() && DateTime.now().isBefore(deadline)) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(ready(), isTrue, reason: phase);
      }

      await tester.tap(find.byTooltip('Play video'));
      final player = find.byType(VideoPlayer);
      await until('decoder initializes', () => player.evaluate().isNotEmpty);
      final controller = tester.widget<VideoPlayer>(player).controller;
      // The clip lasts one second: keep it going through the steps below.
      await controller.setLooping(true);
      await until(
        'playback advances',
        () => controller.value.position > Duration.zero,
      );
      expect(controller.value.volume, 0);
      await tester.tap(find.byTooltip('Unmute'));
      await until(
        'unmute updates the player and control',
        () =>
            controller.value.volume == 1 &&
            find.byTooltip('Mute').evaluate().isNotEmpty,
      );
      expect(controller.value.isPlaying, isTrue);

      await tester.drag(find.byType(Scrollable), const Offset(0, -500));
      await until(
        'scrolling out pauses playback',
        () => !controller.value.isPlaying,
      );
      await tester.drag(find.byType(Scrollable), const Offset(0, 500));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Play video'), findsOneWidget);
      expect(controller.value.isPlaying, isFalse);
    },
    skip: kIsWeb || !Platform.isAndroid,
  );
}
