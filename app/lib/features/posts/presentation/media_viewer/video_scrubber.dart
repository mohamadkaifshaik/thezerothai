import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/post/media/post_video.dart' show videoClock;

/// The position [seconds] on from now, inside the clip.
Duration steppedPosition(VideoPlayerValue value, int seconds) {
  final at = value.position + Duration(seconds: seconds);
  if (at.isNegative) return Duration.zero;
  return at > value.duration ? value.duration : at;
}

/// X's scrubber: a 3 dp full-width bar along the band's bottom edge (played,
/// buffered, the rest), a 12 dp rounded pill while dragged. A drag pauses
/// the clip and shows where it would go ([onScrub]); letting go seeks there
/// and plays on if it was playing. A tap seeks at once.
class VideoScrubber extends StatefulWidget {
  const VideoScrubber({
    super.key,
    required this.player,
    required this.onScrub,
    required this.beginSeek,
    required this.canResume,
    this.centered = false,
    this.knob = false,
  });

  final VideoPlayerController player;
  final ValueChanged<Duration?> onScrub;
  final int Function() beginSeek;
  final bool Function(VideoPlayerController, int) canResume;

  /// The bar runs through the middle of the band (full screen's row), not
  /// along its bottom edge.
  final bool centered;

  /// Tablets and desktop: a rounded bar with a knob to take hold of. Implies
  /// [centered].
  final bool knob;

  @override
  State<VideoScrubber> createState() => _VideoScrubberState();
}

class _VideoScrubberState extends State<VideoScrubber> {
  /// Where the drag would seek to; null when not dragging.
  Duration? _drag;
  int? _resumeIntent;

  Duration _at(double dx, double width) {
    final total = widget.player.value.duration;
    if (width <= 0) return Duration.zero;
    return total * (dx / width).clamp(0.0, 1.0);
  }

  void _start(double dx, double width) {
    final value = widget.player.value;
    if (!value.isInitialized) return;
    final intent = widget.beginSeek();
    _resumeIntent = value.isPlaying ? intent : null;
    unawaited(widget.player.pause());
    _update(dx, width);
  }

  void _update(double dx, double width) {
    if (!widget.player.value.isInitialized) return;
    final at = _at(dx, width);
    setState(() => _drag = at);
    widget.onScrub(at);
  }

  Future<void> _end() async {
    final at = _drag;
    if (at == null) return;
    setState(() => _drag = null);
    widget.onScrub(null);
    await _seek(at, resume: _resumeIntent);
  }

  void _cancel() {
    if (_drag == null) return;
    setState(() => _drag = null);
    widget.onScrub(null);
    if (_resumeIntent != null &&
        widget.canResume(widget.player, _resumeIntent!) &&
        TickerMode.valuesOf(context).enabled) {
      unawaited(widget.player.play());
    }
  }

  Future<void> _seek(Duration at, {int? resume}) async {
    final player = widget.player;
    if (resume == null) widget.beginSeek();
    await player.seekTo(at);
    if (resume != null &&
        mounted &&
        identical(widget.player, player) &&
        widget.canResume(player, resume) &&
        TickerMode.valuesOf(context).enabled) {
      await player.play();
    }
  }

  static String _spoken(VideoPlayerValue value, Duration at) =>
      '${videoClock(at)} of ${videoClock(value.duration)}';

  Future<void> _step(int seconds) async {
    final value = widget.player.value;
    if (!value.isInitialized) return;
    await _seek(steppedPosition(value, seconds));
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      return ValueListenableBuilder<VideoPlayerValue>(
        valueListenable: widget.player,
        builder: (context, value, _) => Semantics(
          slider: true,
          label: 'Seek',
          value: _spoken(value, value.position),
          increasedValue: _spoken(value, steppedPosition(value, 5)),
          decreasedValue: _spoken(value, steppedPosition(value, -5)),
          onIncrease: () => _step(5),
          onDecrease: () => _step(-5),
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onHorizontalDragStart: (d) => _start(d.localPosition.dx, width),
              onHorizontalDragUpdate: (d) => _update(d.localPosition.dx, width),
              onHorizontalDragEnd: (_) => _end(),
              onHorizontalDragCancel: _cancel,
              onTapUp: (d) {
                if (value.isInitialized) {
                  unawaited(_seek(_at(d.localPosition.dx, width)));
                }
              },
              child: CustomPaint(
                size: Size.infinite,
                painter: VideoScrubPainter(
                  value: value,
                  drag: _drag,
                  centered: widget.centered,
                  knob: widget.knob,
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class VideoScrubPainter extends CustomPainter {
  const VideoScrubPainter({
    this.value,
    this.drag,
    this.centered = false,
    this.knob = false,
  });

  final VideoPlayerValue? value;
  final Duration? drag;
  final bool centered;
  final bool knob;

  @override
  void paint(Canvas canvas, Size size) {
    final dragging = drag != null;
    final height = knob
        ? AppVideoViewer.scrubHeightWide
        : dragging
        ? AppVideoViewer.scrubHeightActive
        : AppVideoViewer.scrubHeight;
    final inset = dragging && !knob ? AppSpacing.smd : 0.0;
    final middle = dragging || centered || knob;
    final bar = Rect.fromLTRB(
      inset,
      middle ? (size.height - height) / 2 : size.height - height,
      size.width - inset,
      middle ? (size.height + height) / 2 : size.height,
    );
    final radius = Radius.circular(dragging || knob ? height / 2 : 0);
    void fill(double from, double to, Color color) {
      if (to <= from) return;
      final rect = Rect.fromLTRB(
        bar.left + bar.width * from.clamp(0.0, 1.0),
        bar.top,
        bar.left + bar.width * to.clamp(0.0, 1.0),
        bar.bottom,
      );
      canvas
        ..save()
        ..clipRRect(RRect.fromRectAndRadius(bar, radius))
        ..drawRect(rect, Paint()..color = color)
        ..restore();
    }

    fill(0, 1, AppVideoViewer.scrubTrack);
    final value = this.value;
    if (value == null || !value.isInitialized) return;
    final total = value.duration.inMicroseconds;
    if (total <= 0) return;
    double part(Duration d) => d.inMicroseconds / total;
    for (final range in value.buffered) {
      fill(part(range.start), part(range.end), AppVideoViewer.scrubBuffered);
    }
    final played = part(drag ?? value.position);
    fill(0, played, AppVideoViewer.scrubPlayed);
    if (!knob) return;
    canvas.drawCircle(
      Offset(bar.left + bar.width * played.clamp(0.0, 1.0), bar.center.dy),
      dragging ? AppVideoViewer.knobActive : AppVideoViewer.knob,
      Paint()..color = AppColors.onPhotoBackground,
    );
  }

  @override
  bool shouldRepaint(VideoScrubPainter old) =>
      old.value != value ||
      old.drag != drag ||
      old.centered != centered ||
      old.knob != knob;
}
