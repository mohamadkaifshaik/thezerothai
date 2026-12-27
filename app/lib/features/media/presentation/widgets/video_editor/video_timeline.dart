import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../../../../core/icons/dz_icons.dart';
import '../../../../../core/icons/dz_icon.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../../domain/video_edit.dart';
import '../photo_editor/editor_chrome.dart';

/// The shortest selection Trim allows (the whole clip when shorter).
const kMinimumTrim = Duration(milliseconds: 100);

/// How far a strip's screen-reader action moves.
const _step = Duration(milliseconds: 500);

/// A place in the clip, to a tenth: `0:12.0`.
String videoClock(Duration at) {
  final tenths = (at.inMilliseconds / 100).round();
  return '${tenths ~/ 600}:${(tenths ~/ 10 % 60).toString().padLeft(2, '0')}'
      '.${tenths % 10}';
}

/// A place in the clip, to the second: `0:42`.
String videoMinutes(Duration at) {
  final seconds = (at.inMilliseconds / 1000).round();
  return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
}

/// A place in the clip: `0:12`, or `0:01.5` between two seconds.
String videoPoint(Duration at) =>
    at.inMilliseconds % 1000 == 0 ? videoMinutes(at) : videoClock(at);

/// A length in words: `7s`, or `7.4s` under a minute when not whole, `1:05`
/// from a minute.
String videoLength(Duration length) {
  final tenths = (length.inMilliseconds / 100).round();
  if (tenths >= 600) return videoMinutes(length);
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
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.thumb),
        child: ColoredBox(
          color: EditorColors.button,
          child: frames.isEmpty
              ? const SizedBox.expand()
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final frame in frames)
                      Expanded(
                        child: Image.memory(
                          frame,
                          fit: BoxFit.cover,
                          gaplessPlayback: true,
                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
                        ),
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// Where a place in a clip of [duration] is on a strip [width] wide.
class _Scale {
  _Scale(this.width, Duration duration)
    : _total = math.max(1, duration.inMilliseconds);

  final double width;
  final int _total;

  double at(Duration time) =>
      (time.inMilliseconds / _total).clamp(0.0, 1.0) * width;

  Duration time(double x) => Duration(
    milliseconds: (width <= 0 ? 0 : (x / width).clamp(0.0, 1.0) * _total)
        .round(),
  );
}

/// The white line at the shown moment, over a strip.
class _Playhead extends StatelessWidget {
  const _Playhead();

  static const double width = 4;

  @override
  Widget build(BuildContext context) => const IgnorePointer(
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: EditorColors.onButton,
        borderRadius: BorderRadius.all(Radius.circular(2)),
        boxShadow: [
          BoxShadow(color: EditorColors.background, spreadRadius: 1.5),
        ],
      ),
    ),
  );
}

/// A strip that shows [position] and moves it on a drag or a tap
/// ([onSeek]).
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
    final onSeek = this.onSeek;
    return LayoutBuilder(
      builder: (context, box) {
        final scale = _Scale(box.maxWidth, duration);
        String clock(Duration at) =>
            '${videoClock(at)} of ${videoMinutes(duration)}';
        final later = _within(position + _step, Duration.zero, duration);
        final earlier = _within(position - _step, Duration.zero, duration);
        return Semantics(
          slider: true,
          label: 'Video position',
          value: clock(position),
          increasedValue: clock(later),
          decreasedValue: clock(earlier),
          onIncrease: onSeek == null ? null : () => onSeek(later),
          onDecrease: onSeek == null ? null : () => onSeek(earlier),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: onSeek == null
                ? null
                : (d) => onSeek(scale.time(d.localPosition.dx)),
            onHorizontalDragUpdate: onSeek == null
                ? null
                : (d) => onSeek(scale.time(d.localPosition.dx)),
            child: SizedBox(
              height: AppPhotoEditor.timelineStrip,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(child: Filmstrip(frames: frames)),
                  Positioned(
                    left: scale.at(position) - _Playhead.width / 2,
                    top: -4,
                    bottom: -4,
                    width: _Playhead.width,
                    child: const _Playhead(),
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

Duration _within(Duration at, Duration first, Duration last) => at < first
    ? first
    : at > last
    ? last
    : at;

/// A [PlaybackStrip] in a teal frame with ‹ › handles round the kept part of
/// the clip, the rest dimmed. Dragging a handle calls [onChanged] (start or
/// end); [onChangeEnd] when it is let go.
class TrimStrip extends StatelessWidget {
  const TrimStrip({
    super.key,
    required this.frames,
    required this.position,
    required this.range,
    required this.duration,
    required this.onSeek,
    required this.onChanged,
    this.onChangeStart,
    this.onChangeEnd,
  });

  final List<Uint8List> frames;
  final Duration position;
  final VideoEdit range;
  final Duration duration;
  final ValueChanged<Duration>? onSeek;
  final ValueChanged<VideoEdit>? onChanged;
  final VoidCallback? onChangeStart;
  final VoidCallback? onChangeEnd;

  /// Each handle's width; the frames sit between the handles' outer edges.
  static const double handle = 20;

  void _set({Duration? start, Duration? end}) {
    final minimum = duration < kMinimumTrim ? duration : kMinimumTrim;
    final next = (
      start: start == null
          ? range.start
          : _within(start, Duration.zero, range.end - minimum),
      end: end == null
          ? range.end
          : _within(end, range.start + minimum, duration),
      muted: range.muted,
    );
    if (next != range) onChanged?.call(next);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        const h = handle;
        final scale = _Scale(math.max(1, box.maxWidth - 2 * h), duration);
        final left = scale.at(range.start);
        final right = scale.at(range.end);
        final dim = ColoredBox(
          color: EditorColors.background.withValues(alpha: 0.65),
        );
        return SizedBox(
          height: AppPhotoEditor.timelineStrip,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                left: h,
                right: h,
                child: PlaybackStrip(
                  frames: frames,
                  position: position,
                  duration: duration,
                  onSeek: onSeek,
                ),
              ),
              Positioned.fill(
                left: h,
                right: h,
                child: IgnorePointer(
                  child: Stack(
                    children: [
                      Positioned(
                        left: 0,
                        width: left,
                        top: 0,
                        bottom: 0,
                        child: dim,
                      ),
                      Positioned(
                        left: right,
                        right: 0,
                        top: 0,
                        bottom: 0,
                        child: dim,
                      ),
                      Positioned(
                        left: left,
                        width: math.max(0, right - left),
                        top: 0,
                        bottom: 0,
                        child: const DecoratedBox(
                          decoration: BoxDecoration(
                            border: Border.symmetric(
                              horizontal: BorderSide(
                                color: EditorColors.accent,
                                width: 3,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              _handle(context, scale, start: true),
              _handle(context, scale, start: false),
              // Again over the dimmed parts and the frame.
              Positioned(
                left: h + scale.at(position) - _Playhead.width / 2,
                top: -4,
                bottom: -4,
                width: _Playhead.width,
                child: const _Playhead(),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _handle(BuildContext context, _Scale scale, {required bool start}) {
    const h = handle;
    final at = start ? range.start : range.end;
    final enabled = onChanged != null;
    void move(Duration to) => start ? _set(start: to) : _set(end: to);
    String clock(Duration at) =>
        videoClock(_within(at, Duration.zero, duration));
    return Positioned(
      left: start ? scale.at(at) : h + scale.at(at),
      top: 0,
      bottom: 0,
      width: h,
      child: Semantics(
        slider: true,
        label: start ? 'Trim start' : 'Trim end',
        value: clock(at),
        increasedValue: clock(at + _step),
        decreasedValue: clock(at - _step),
        onIncrease: enabled ? () => move(at + _step) : null,
        onDecrease: enabled ? () => move(at - _step) : null,
        child: MouseRegion(
          cursor: enabled
              ? SystemMouseCursors.resizeLeftRight
              : MouseCursor.defer,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: enabled
                ? (_) => onChangeStart?.call()
                : null,
            onHorizontalDragUpdate: !enabled
                ? null
                : (d) {
                    final box = context.findRenderObject() as RenderBox?;
                    if (box == null) return;
                    final x = box.globalToLocal(d.globalPosition).dx - h;
                    move(scale.time(start ? x + h / 2 : x - h / 2));
                  },
            onHorizontalDragEnd: enabled ? (_) => onChangeEnd?.call() : null,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: EditorColors.accent,
                borderRadius: BorderRadius.horizontal(
                  left: Radius.circular(start ? AppRadius.thumb : 0),
                  right: Radius.circular(start ? 0 : AppRadius.thumb),
                ),
              ),
              child: DzIcon(
                start ? DzIcons.back : DzIcons.chevronRight,
                size: 20,
                color: EditorColors.background,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Cover's strip: the frames with a teal box round the chosen frame
/// ([frame]), its time above it ([labelRoom] over the strip); a drag or tap
/// chooses another, kept inside [range] (the trimmed clip).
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

  static const double labelRoom = 26;
  static const double _box = 56;

  @override
  Widget build(BuildContext context) {
    final onChanged = this.onChanged;
    Duration kept(Duration at) => _within(at, range.start, range.end);
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth;
        final scale = _Scale(width, duration);
        void choose(double dx) => onChanged?.call(kept(scale.time(dx)));
        return Semantics(
          slider: true,
          label: 'Cover frame',
          value: videoClock(frame),
          increasedValue: videoClock(kept(frame + _step)),
          decreasedValue: videoClock(kept(frame - _step)),
          onIncrease: onChanged == null
              ? null
              : () => onChanged(kept(frame + _step)),
          onDecrease: onChanged == null
              ? null
              : () => onChanged(kept(frame - _step)),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: onChanged == null
                ? null
                : (d) => choose(d.localPosition.dx),
            onHorizontalDragUpdate: onChanged == null
                ? null
                : (d) => choose(d.localPosition.dx),
            child: SizedBox(
              height: AppPhotoEditor.timelineStrip,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(child: Filmstrip(frames: frames)),
                  Positioned(
                    left: (scale.at(frame) - _box / 2).clamp(
                      0.0,
                      math.max(0.0, width - _box),
                    ),
                    top: -labelRoom,
                    bottom: -4,
                    width: _box,
                    child: Column(
                      children: [
                        SizedBox(
                          height: labelRoom - 4,
                          child: Center(child: _Time(videoPoint(frame))),
                        ),
                        Expanded(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: EditorColors.accent,
                                width: 3,
                              ),
                              borderRadius: BorderRadius.circular(
                                AppRadius.thumb,
                              ),
                            ),
                            child: const SizedBox.expand(),
                          ),
                        ),
                      ],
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

/// The time on a white tag; the strip's own semantics value says the same.
class _Time extends StatelessWidget {
  const _Time(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: EditorColors.onButton,
        borderRadius: BorderRadius.circular(AppRadius.tag),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Text(
          text,
          textScaler: TextScaler.noScaling,
          style: const TextStyle(
            color: EditorColors.background,
            fontSize: AppFontSize.small,
            height: 18 / AppFontSize.small,
            fontWeight: AppTypeTokens.weightUi,
          ),
        ),
      ),
    ),
  );
}

/// Play, Mute and the time; with [keeping] (how much is kept) at the end on
/// a wide window.
class VideoPlaybackRow extends StatelessWidget {
  const VideoPlaybackRow({
    super.key,
    required this.player,
    required this.duration,
    required this.muted,
    required this.onPlay,
    required this.onMute,
    this.keeping,
  });

  final VideoPlayerController player;
  final Duration duration;
  final bool muted;
  final VoidCallback? onPlay;
  final VoidCallback? onMute;
  final TextSpan? keeping;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: player,
    builder: (context, value, _) {
      final time = Text.rich(
        TextSpan(
          text: videoClock(value.position),
          children: [
            TextSpan(
              text: ' / ${videoMinutes(duration)}',
              style: const TextStyle(
                color: EditorColors.hint,
                fontWeight: AppTypeTokens.weightMedium,
              ),
            ),
          ],
        ),
        maxLines: 1,
        style: const TextStyle(
          color: EditorColors.onButton,
          fontSize: AppFontSize.row,
          fontWeight: AppTypeTokens.weightLabel,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      );
      final fitted = FittedBox(fit: BoxFit.scaleDown, child: time);
      return Row(
        children: [
          AppIconButton(
            icon: value.isPlaying ? DzIcons.pause : DzIcons.play,
            tooltip: value.isPlaying ? 'Pause' : 'Play',
            glyphSize: 28,
            dimension: AppSpacing.minTapTarget,
            color: EditorColors.onButton,
            onPressed: onPlay,
          ),
          AppIconButton(
            icon: muted ? DzIcons.mute : DzIcons.sound,
            tooltip: muted ? 'Unmute' : 'Mute',
            glyphSize: AppIconSize.lg,
            dimension: AppSpacing.minTapTarget,
            color: EditorColors.onButton,
            onPressed: onMute,
          ),
          if (keeping case final keeping?) ...[
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                spacing: AppSpacing.md,
                children: [
                  Flexible(child: fitted),
                  Flexible(
                    child: Text.rich(
                      keeping,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: EditorColors.hint,
                        fontSize: AppFontSize.label,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ] else ...[
            Expanded(
              child: Align(alignment: Alignment.centerRight, child: fitted),
            ),
          ],
        ],
      );
    },
  );
}

/// The timeline under the video on a wide window: playback, the strip with
/// its trim handles (or the cover's box), each caption and the text at their
/// times. [short] leaves the captions and the text out. The callbacks are
/// null while the editor is busy.
class VideoTimeline extends StatelessWidget {
  const VideoTimeline({
    super.key,
    required this.player,
    required this.playback,
    required this.strip,
    required this.project,
    required this.duration,
    required this.short,
    this.selectedCaption,
    this.textOpen = false,
    required this.onCaption,
    required this.onText,
  });

  final VideoPlayerController player;
  final Widget playback;

  /// The strip at the player's position.
  final Widget Function(Duration position) strip;
  final VideoProject project;
  final Duration duration;
  final bool short;
  final int? selectedCaption;
  final bool textOpen;
  final ValueChanged<int>? onCaption;
  final VoidCallback? onText;

  @override
  Widget build(BuildContext context) {
    final text = project.overlay?.text;
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: EditorColors.sheet,
        border: Border(top: BorderSide(color: EditorColors.line)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.xs,
          AppSpacing.md,
          AppSpacing.smd,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.sm,
          children: [
            Padding(
              padding: const EdgeInsets.only(
                left: AppPhotoEditor.timelineNames + AppSpacing.sm,
                right: TrimStrip.handle,
              ),
              child: playback,
            ),
            _row(
              'Video',
              ValueListenableBuilder(
                valueListenable: player,
                builder: (context, value, _) => strip(value.position),
              ),
            ),
            if (!short) ...[
              _bars('Captions', 'No captions yet', [
                for (final (i, cue) in project.captions.indexed)
                  _Bar(
                    start: cue.start,
                    end: cue.end,
                    text: cue.text,
                    label:
                        'Caption ${videoClock(cue.start)} to '
                        '${videoClock(cue.end)}: ${cue.text}',
                    selected: i == selectedCaption,
                    onTap: onCaption == null ? null : () => onCaption!(i),
                  ),
              ]),
              _bars('Text', 'No text yet', [
                if (text != null || textOpen)
                  _Bar(
                    start: project.range.start,
                    end: project.range.end,
                    text: text ?? 'New text',
                    label: 'Text: ${text ?? 'New text'}',
                    selected: textOpen,
                    onTap: onText,
                  ),
              ]),
            ],
          ],
        ),
      ),
    );
  }

  Widget _row(String name, Widget child) => Row(
    children: [
      SizedBox(
        width: AppPhotoEditor.timelineNames,
        child: Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: _small.copyWith(
            color: EditorColors.hint,
            fontWeight: AppTypeTokens.weightLabel,
          ),
        ),
      ),
      Expanded(child: child),
    ],
  );

  Widget _bars(String name, String none, List<_Bar> bars) => _row(
    name,
    Padding(
      padding: const EdgeInsets.symmetric(horizontal: TrimStrip.handle),
      child: SizedBox(
        height: AppPhotoEditor.timelineBar,
        child: bars.isEmpty
            ? Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  none,
                  maxLines: 1,
                  textScaler: TextScaler.noScaling,
                  style: _small.copyWith(color: EditorColors.hint),
                ),
              )
            : LayoutBuilder(
                builder: (context, box) {
                  final scale = _Scale(box.maxWidth, duration);
                  return Stack(
                    children: [
                      for (final bar in bars)
                        Positioned(
                          left: scale.at(bar.start),
                          width: math.max(
                            8,
                            scale.at(bar.end) - scale.at(bar.start),
                          ),
                          top: 0,
                          bottom: 0,
                          child: bar,
                        ),
                    ],
                  );
                },
              ),
      ),
    ),
  );

  static const _small = TextStyle(fontSize: AppFontSize.caption);
}

/// A caption or the text on the timeline, as long as it is shown.
class _Bar extends StatelessWidget {
  const _Bar({
    required this.start,
    required this.end,
    required this.text,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final Duration start;
  final Duration end;
  final String text;
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onTap != null,
    selected: selected,
    label: label,
    excludeSemantics: true,
    onTap: onTap,
    child: Material(
      color: selected ? EditorColors.onButton : EditorColors.button,
      borderRadius: BorderRadius.circular(AppRadius.tag),
      clipBehavior: Clip.antiAlias,
      child: AppInkWell(
        borderRadius: BorderRadius.circular(AppRadius.tag),
        onTap: onTap,
        child: Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
            child: Text(
              text,
              maxLines: 1,
              // Dots alone would fill a short bar.
              softWrap: false,
              overflow: TextOverflow.fade,
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                color: selected ? EditorColors.background : EditorColors.label,
                fontSize: AppFontSize.small,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
