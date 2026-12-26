import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../../../core/theme/app_theme.dart';
import 'video_picture.dart';

/// A clip over its still: [poster] fills the frame until [player] shows a
/// picture (it has loaded and started), then the clip, fitted by [fit]
/// (cropped to fill the frame, as the still, by default), fades in over it.
/// Without a player only the still shows.
///
/// It listens to the player itself and rebuilds only when the picture comes
/// or goes, not on every tick of the clip; the picture is drawn behind its
/// own [RepaintBoundary].
class AutoplayVideoLayer extends StatefulWidget {
  const AutoplayVideoLayer({
    super.key,
    required this.player,
    required this.poster,
    this.fit = BoxFit.cover,
  });

  final VideoPlayerController? player;
  final Widget poster;

  /// How the clip fits the frame.
  final BoxFit fit;

  @override
  State<AutoplayVideoLayer> createState() => _AutoplayVideoLayerState();
}

class _AutoplayVideoLayerState extends State<AutoplayVideoLayer> {
  /// The clip has loaded with a size: it can be laid out.
  bool _ready = false;

  /// It has started: its picture covers the still.
  bool _shown = false;

  @override
  void initState() {
    super.initState();
    widget.player?.addListener(_changed);
    _read();
  }

  @override
  void didUpdateWidget(AutoplayVideoLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.player == widget.player) return;
    oldWidget.player?.removeListener(_changed);
    widget.player?.addListener(_changed);
    _read();
  }

  @override
  void dispose() {
    widget.player?.removeListener(_changed);
    super.dispose();
  }

  /// Reads the player into [_ready] and [_shown]; true when either changed.
  bool _read() {
    final value = widget.player?.value;
    final ready =
        value != null &&
        value.isInitialized &&
        !value.hasError &&
        !value.size.isEmpty;
    final shown = ready && (value.isPlaying || value.position > Duration.zero);
    if (ready == _ready && shown == _shown) return false;
    _ready = ready;
    _shown = shown;
    return true;
  }

  void _changed() {
    if (mounted && _read()) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final player = widget.player;
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.poster,
        if (player != null && _ready)
          RepaintBoundary(
            child: AnimatedOpacity(
              opacity: _shown ? 1 : 0,
              duration: AppMotion.chromeFade,
              child: ClipRect(
                child: FittedBox(
                  fit: widget.fit,
                  child: SizedBox.fromSize(
                    size: player.value.size,
                    child: VideoPicture(player),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
