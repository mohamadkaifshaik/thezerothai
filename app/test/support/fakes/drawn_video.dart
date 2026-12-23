import 'package:material_ui/material_ui.dart';
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'fake_video_controller.dart';

/// A [FakeVideoController] with a picture (a road under a sky), for tests of
/// how a video screen looks. Call [useDrawnVideo] first.
class DrawnVideoController extends FakeVideoController {
  DrawnVideoController(super.url, {super.length});

  @override
  int get playerId => 1;
}

void useDrawnVideo() => VideoPlayerPlatform.instance = _DrawnVideo();

class _DrawnVideo extends VideoPlayerPlatform {
  @override
  Future<void> init() async {}

  @override
  Widget buildViewWithOptions(VideoViewOptions options) => const Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(flex: 5, child: ColoredBox(color: Color(0xFFBFE3E8))),
      Expanded(flex: 3, child: ColoredBox(color: Color(0xFF4C9B77))),
      Expanded(flex: 2, child: ColoredBox(color: Color(0xFF3B4560))),
    ],
  );
}
