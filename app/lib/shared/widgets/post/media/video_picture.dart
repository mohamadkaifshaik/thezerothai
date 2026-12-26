import 'package:flutter/widgets.dart';
import 'package:video_player/video_player.dart';

/// The moving picture of [player]. Taps, long presses and drags go through it
/// to whatever holds it: in a browser the clip is the page's own video
/// element, which otherwise keeps them.
class VideoPicture extends StatelessWidget {
  const VideoPicture(this.player, {super.key});

  final VideoPlayerController player;

  @override
  Widget build(BuildContext context) =>
      IgnorePointer(child: VideoPlayer(player));
}
