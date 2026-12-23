import '../../../../../core/theme/app_theme.dart';

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../domain/video_edit.dart';
import '../photo_editor/editor_chrome.dart';

/// The strip's height, as X's.
const double kFilmstripHeight = 64;

/// The shortest selection Trim allows (the whole clip when shorter).
const kMinimumTrim = Duration(milliseconds: 100);

/// `5.0s/10s`: the position to a tenth, the length to the second.
String videoCounter(Duration position, Duration length) =>
    '${(position.inMilliseconds / 1000).toStringAsFixed(1)}s/'
    '${(length.inMilliseconds / 1000).round()}s';

/// A length as Trim's badge shows it: `7s`, or `7.4s` under a minute when
/// not whole, `1:05` from a minute.
String videoLength(Duration length) {
  if (length >= const Duration(minutes: 1)) {
    final seconds = (length.inMilliseconds / 1000).round();
    return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
  }
  final tenths = (length.inMilliseconds / 100).round();
  return tenths % 10 == 0 ? '${tenths ~/ 10}s' : '${tenths / 10}s';
}

/// The clip's frames side by side ([frames] spread evenly over it), or a
/// plain dark track while there are none.
class Filmstrip extends StatelessWidget {
  const Filmstrip({super.key, required this.frames});

  final List<Uint8List> frames;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: ColoredBox(
        color: EditorColors.button,
        child: frames.isEmpty
            ? const SizedBox.expand()
            : Row(
                children: [
                  for (final frame in frames)
                    Expanded(
                      child: Image.memory(
                        frame,
                        fit: BoxFit.cover,
                        height: kFilmstripHeight,
                        gaplessPlayback: true,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

/// The time badge in a strip's corner.
class _Badge extends StatelessWidget {
  const _Badge(this.text);

  final String text;

  // The strip's own semantics value says the same.
  @override
  Widget build(BuildContext context) => ExcludeSemantics(child: _box());

  Widget _box() => DecoratedBox(
    decoration: BoxDecoration(
      color: EditorColors.background.withValues(alpha: 0.6),
      borderRadius: BorderRadius.circular(AppRadius.tag),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      child: Text(
        text,
        textScaler: TextScaler.noScaling,
        style: const TextStyle(
          color: EditorColors.onButton,
          fontSize: AppFontSize.small,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );
}

/// The main screen's strip: the frames, a white playhead at [position] and
/// the `5.0s/10s` counter. A drag or tap seeks ([onSeek]).
class PlaybackStrip extends StatelessWidget {
  const PlaybackStrip({
    super.key,
    required this.frames,
    required this.position,
    required this.duration,
    required this.onSeek,
  });

  final List<Uint8List> frames;
  final Duration position;
  final Duration duration;
  final ValueChanged<Duration>? onSeek;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final total = math.max(1, duration.inMilliseconds);
        final t = (position.inMilliseconds / total).clamp(0.0, 1.0);
        void seek(double dx) => onSeek?.call(
          Duration(
            milliseconds: ((dx / width).clamp(0.0, 1.0) * total).round(),
          ),
        );
        return Semantics(
          slider: true,
          label: 'Video position',
          value: videoCounter(position, duration),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: onSeek == null ? null : (d) => seek(d.localPosition.dx),
            onHorizontalDragUpdate: onSeek == null
                ? null
                : (d) => seek(d.localPosition.dx),
            child: SizedBox(
              height: kFilmstripHeight,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.thumb),
                      child: Filmstrip(frames: frames),
                    ),
                  ),
                  Positioned(
                    left: 6,
                    top: 6,
                    child: _Badge(videoCounter(position, duration)),
                  ),
                  Positioned(
                    left: (t * width - 2).clamp(0.0, math.max(0, width - 4)),
                    top: -4,
                    bottom: -4,
                    width: 4,
                    child: const DecoratedBox(
                      decoration: BoxDecoration(
                        color: EditorColors.onButton,
                        borderRadius: BorderRadius.all(Radius.circular(2)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Trim's strip: a white frame with ‹ › handles round the kept part of the
/// clip, the rest dimmed, and its length above. Dragging a handle calls
/// [onChanged] (start or end); [onChangeEnd] when it is let go.
class TrimStrip extends StatefulWidget {
  const TrimStrip({
    super.key,
    required this.frames,
    required this.range,
    required this.duration,
    required this.onChanged,
    this.onChangeStart,
    this.onChangeEnd,
  });

  final List<Uint8List> frames;
  final VideoEdit range;
  final Duration duration;
  final ValueChanged<VideoEdit> onChanged;
  final VoidCallback? onChangeStart;

  /// Called with true when the start moved, false for the end.
  final ValueChanged<bool>? onChangeEnd;

  /// Each handle's width; the frames sit between the handles' outer edges.
  static const double handle = 20;

  @override
  State<TrimStrip> createState() => _TrimStripState();
}

class _TrimStripState extends State<TrimStrip> {
  /// The handle being dragged: true for the start.
  bool? _dragging;

  Duration get _minimum =>
      widget.duration < kMinimumTrim ? widget.duration : kMinimumTrim;

  void _set({Duration? start, Duration? end}) {
    final r = widget.range;
    var s = start ?? r.start;
    var e = end ?? r.end;
    if (start != null) {
      s = Duration(
        milliseconds: s.inMilliseconds.clamp(
          0,
          math.max(0, (e - _minimum).inMilliseconds),
        ),
      );
    }
    if (end != null) {
      e = Duration(
        milliseconds: e.inMilliseconds.clamp(
          (s + _minimum).inMilliseconds,
          widget.duration.inMilliseconds,
        ),
      );
    }
    if (s == r.start && e == r.end) return;
    widget.onChanged((start: s, end: e, muted: r.muted));
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const h = TrimStrip.handle;
        final strip = math.max(1.0, constraints.maxWidth - 2 * h);
        final total = math.max(1, widget.duration.inMilliseconds);
        double xOf(Duration d) => h + d.inMilliseconds / total * strip;
        Duration timeAt(double x) => Duration(
          milliseconds: (((x - h) / strip).clamp(0.0, 1.0) * total).round(),
        );
        final left = xOf(widget.range.start);
        final right = xOf(widget.range.end);
        final length = widget.range.end - widget.range.start;
        const step = Duration(milliseconds: 500);

        Widget handleAt({required bool start}) {
          final at = start ? widget.range.start : widget.range.end;
          return Positioned(
            left: start ? left - h : right,
            top: 0,
            bottom: 0,
            width: h,
            child: Semantics(
              slider: true,
              label: start ? 'Trim start' : 'Trim end',
              value: videoCounter(at, widget.duration),
              increasedValue: videoCounter(at + step, widget.duration),
              decreasedValue: videoCounter(
                at > step ? at - step : Duration.zero,
                widget.duration,
              ),
              onIncrease: () => start
                  ? _set(start: widget.range.start + step)
                  : _set(end: widget.range.end + step),
              onDecrease: () => start
                  ? _set(start: widget.range.start - step)
                  : _set(end: widget.range.end - step),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragStart: (_) {
                  setState(() => _dragging = start);
                  widget.onChangeStart?.call();
                },
                onHorizontalDragUpdate: (d) {
                  final box = context.findRenderObject() as RenderBox?;
                  if (box == null) return;
                  final x = box.globalToLocal(d.globalPosition).dx;
                  final t = timeAt(start ? x + h / 2 : x - h / 2);
                  start ? _set(start: t) : _set(end: t);
                },
                onHorizontalDragEnd: (_) {
                  setState(() => _dragging = null);
                  widget.onChangeEnd?.call(start);
                },
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: EditorColors.onButton,
                    borderRadius: BorderRadius.horizontal(
                      left: start
                          ? const Radius.circular(AppRadius.thumb)
                          : Radius.zero,
                      right: start
                          ? Radius.zero
                          : const Radius.circular(AppRadius.thumb),
                    ),
                  ),
                  child: Icon(
                    start ? Icons.chevron_left : Icons.chevron_right,
                    size: 20,
                    color: EditorColors.background,
                  ),
                ),
              ),
            ),
          );
        }

        return SizedBox(
          height: kFilmstripHeight + 28,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // The kept length, over the middle of the selection.
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: 24,
                child: Align(
                  alignment: Alignment(
                    ((left + right) / 2) / constraints.maxWidth * 2 - 1,
                    0,
                  ),
                  child: Semantics(
                    liveRegion: _dragging != null,
                    child: Text(
                      videoLength(length),
                      textScaler: TextScaler.noScaling,
                      style: const TextStyle(
                        color: EditorColors.onButton,
                        fontSize: AppFontSize.body,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: h,
                right: h,
                top: 28,
                height: kFilmstripHeight,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.tag),
                  child: Filmstrip(frames: widget.frames),
                ),
              ),
              // The dimmed parts outside the selection.
              Positioned(
                left: h,
                width: math.max(0, left - h),
                top: 28,
                height: kFilmstripHeight,
                child: ColoredBox(
                  color: EditorColors.background.withValues(alpha: 0.65),
                ),
              ),
              Positioned(
                left: right,
                width: math.max(0, h + strip - right),
                top: 28,
                height: kFilmstripHeight,
                child: ColoredBox(
                  color: EditorColors.background.withValues(alpha: 0.65),
                ),
              ),
              // The selection's top and bottom edges.
              Positioned(
                left: left,
                width: math.max(0, right - left),
                top: 28,
                height: kFilmstripHeight,
                child: const IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.symmetric(
                        horizontal: BorderSide(
                          color: EditorColors.onButton,
                          width: 3,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: 28,
                height: kFilmstripHeight,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [handleAt(start: true), handleAt(start: false)],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Cover's strip: the frames with a white box round the chosen frame
/// ([frame]) showing its time; a drag or tap chooses another, kept inside
/// [range] (the trimmed clip).
class CoverStrip extends StatelessWidget {
  const CoverStrip({
    super.key,
    required this.frames,
    required this.frame,
    required this.range,
    required this.duration,
    required this.onChanged,
  });

  final List<Uint8List> frames;
  final Duration frame;
  final VideoEdit range;
  final Duration duration;
  final ValueChanged<Duration>? onChanged;

  static const double _box = 56;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final total = math.max(1, duration.inMilliseconds);
        final t = frame.inMilliseconds / total;
        final double boxLeft = (t * width - _box / 2).clamp(
          0.0,
          math.max(0.0, width - _box),
        );
        void choose(double dx) {
          final at = Duration(
            milliseconds: ((dx / width).clamp(0.0, 1.0) * total).round(),
          );
          onChanged?.call(
            at < range.start
                ? range.start
                : at > range.end
                ? range.end
                : at,
          );
        }

        const step = Duration(milliseconds: 500);
        Duration clamp(Duration d) => d < range.start
            ? range.start
            : d > range.end
            ? range.end
            : d;
        return Semantics(
          slider: true,
          label: 'Cover frame',
          value: videoCounter(frame, duration),
          increasedValue: videoCounter(clamp(frame + step), duration),
          decreasedValue: videoCounter(clamp(frame - step), duration),
          onIncrease: onChanged == null
              ? null
              : () => onChanged!(clamp(frame + step)),
          onDecrease: onChanged == null
              ? null
              : () => onChanged!(clamp(frame - step)),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: onChanged == null
                ? null
                : (d) => choose(d.localPosition.dx),
            onHorizontalDragUpdate: onChanged == null
                ? null
                : (d) => choose(d.localPosition.dx),
            child: SizedBox(
              height: kFilmstripHeight,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.thumb),
                      child: Filmstrip(frames: frames),
                    ),
                  ),
                  Positioned(
                    left: boxLeft,
                    top: -4,
                    bottom: -4,
                    width: _box,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: EditorColors.onButton,
                          width: 3,
                        ),
                        borderRadius: BorderRadius.circular(AppRadius.thumb),
                      ),
                    ),
                  ),
                  // On the box, as X's.
                  Positioned(
                    left: (boxLeft + 4)
                        .clamp(4.0, math.max(4.0, width - 84))
                        .toDouble(),
                    top: 6,
                    child: _Badge(videoCounter(frame, duration)),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
