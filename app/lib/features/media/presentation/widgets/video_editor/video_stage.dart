import '../../../../../core/theme/app_theme.dart';

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../../../../shared/widgets/post/media/video_picture.dart';

import '../../../data/image/text_layer_paint.dart';
import '../../../data/video/video_artwork.dart';
import '../../../domain/edit_layer.dart';
import '../../../domain/video_edit.dart';
import '../photo_editor/editor_canvas.dart';
import '../photo_editor/editor_chrome.dart';

/// The video shown on a key tests can find.
const kVideoStageFrameKey = ValueKey('video-stage-frame');

/// The frame of a clip of [aspect] (width / height) contained in [space],
/// centred.
Rect fitVideoRect(Size space, double aspect) {
  if (space.isEmpty || !aspect.isFinite || aspect <= 0) {
    return Offset.zero & space;
  }
  final fitted = applyBoxFit(
    BoxFit.contain,
    Size(aspect, 1),
    space,
  ).destination;
  return Alignment.center.inscribe(fitted, Offset.zero & space);
}

/// The editor's video: the frame contained in the space given, rounded as
/// X's, with the text and the caption at the playhead drawn over it exactly
/// as they are burned in (the same painter, at the same fractions).
///
/// With [onOverlayChanged] the text is an item: one finger drags it, two
/// pinch and turn it, the mouse wheel over it resizes it, a tap edits it
/// ([onEditOverlay]); while it moves the
/// trash shows, and letting go over it removes the text (null).
///
/// [cover] is shown in place of the video (an uploaded cover). [overlay]
/// builds controls over the whole stage with the frame's [EditorViewport].
class VideoStage extends StatefulWidget {
  const VideoStage({
    super.key,
    required this.player,
    this.overlay,
    this.captions = const [],
    this.cover,
    this.onOverlayChanged,
    this.onEditOverlay,
    this.controls,
  });

  final VideoPlayerController player;
  final TextLayer? overlay;
  final List<VideoCaption> captions;
  final Uint8List? cover;
  final ValueChanged<TextLayer?>? onOverlayChanged;
  final VoidCallback? onEditOverlay;
  final Widget Function(BuildContext, EditorViewport)? controls;

  /// How far above the stage's bottom the trash sits.
  static const double trashLift = 72;

  /// How close (to its centre) the finger must come for the trash to take
  /// the text.
  static const double trashReach = 48;

  @override
  State<VideoStage> createState() => _VideoStageState();
}

class _VideoStageState extends State<VideoStage> {
  final _stage = GlobalKey();

  /// The text as it moves, drawn in place of [VideoStage.overlay].
  TextLayer? _moving;
  TextLayer? _base;
  Offset _start = Offset.zero;
  bool _overTrash = false;

  /// The text as the mouse wheel left it, until the host has shown it: two
  /// notches may fall in one frame.
  TextLayer? _wheeled;

  @override
  void didUpdateWidget(VideoStage old) {
    super.didUpdateWidget(old);
    _wheeled = null;
  }

  TextLayer? get _shown => _moving ?? widget.overlay;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      key: _stage,
      builder: (context, constraints) {
        final space = constraints.biggest;
        return ValueListenableBuilder<VideoPlayerValue>(
          valueListenable: widget.player,
          builder: (context, value, _) {
            final rect = fitVideoRect(space, value.aspectRatio);
            final viewport = EditorViewport(rect);
            final text = _shown;
            final cue = widget.captions
                .where(
                  (c) => value.position >= c.start && value.position < c.end,
                )
                .firstOrNull;
            return Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fromRect(
                  rect: rect,
                  child: ClipRRect(
                    key: kVideoStageFrameKey,
                    borderRadius: BorderRadius.circular(AppRadius.field),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (widget.cover case final cover?)
                          Image.memory(
                            cover,
                            fit: BoxFit.cover,
                            gaplessPlayback: true,
                            errorBuilder: (_, _, _) =>
                                const ColoredBox(color: EditorColors.button),
                          )
                        else
                          VideoPicture(widget.player),
                        if (widget.cover == null && cue != null)
                          _caption(cue.text, rect.size),
                        if (widget.cover == null && text != null)
                          CustomPaint(painter: _TextLayerPainter(text)),
                      ],
                    ),
                  ),
                ),
                if (widget.cover == null &&
                    text != null &&
                    widget.onOverlayChanged != null)
                  _handle(text, rect),
                if (widget.controls case final controls?)
                  Positioned.fill(child: controls(context, viewport)),
                if (_moving != null)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: VideoStage.trashLift - 32,
                    child: Center(child: TrashTarget(active: _overTrash)),
                  ),
              ],
            );
          },
        );
      },
    );
  }

  /// The caption box as it is burned in: white bold text on a dark box,
  /// centred, its bottom 7 % above the frame's.
  Widget _caption(String text, Size frame) {
    final shortest = frame.shortestSide;
    final padding = math.max(1.0, shortest * .018);
    return Positioned(
      left: 0,
      right: 0,
      bottom: frame.height * .07,
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: frame.width * .88),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: videoCaptionBackground,
              borderRadius: BorderRadius.circular(padding),
            ),
            child: Padding(
              padding: EdgeInsets.all(padding),
              child: Text(
                text,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                textScaler: TextScaler.noScaling,
                style: videoTextStyle(shortest),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The text's touch area: its pill, turned with it, at least 48 dp.
  Widget _handle(TextLayer text, Rect rect) {
    final fontSize = textStyleFor(text, rect.shortestSide).fontSize!;
    final painter = layoutTextLayer(text, rect.size);
    final Size pill;
    try {
      pill = textPillSize(painter.size, fontSize);
    } finally {
      painter.dispose();
    }
    final width = math.max(48.0, pill.width);
    final height = math.max(48.0, pill.height);
    final centre = Offset(
      rect.left + text.x * rect.width,
      rect.top + text.y * rect.height,
    );
    return Positioned(
      left: centre.dx - width / 2,
      top: centre.dy - height / 2,
      width: width,
      height: height,
      child: Transform.rotate(
        angle: text.angle,
        child: Semantics(
          button: true,
          label: 'Video text: ${text.text}',
          hint: 'Double tap to edit',
          child: Listener(
            onPointerSignal: (event) {
              if (event is! PointerScrollEvent || event.scrollDelta.dy == 0) {
                return;
              }
              final factor = event.scrollDelta.dy < 0 ? 1.05 : 1 / 1.05;
              final from = _wheeled ?? text;
              final next = from.copyWith(
                scale: (from.scale * factor).clamp(0.2, 8.0),
              );
              _wheeled = next;
              widget.onOverlayChanged?.call(next);
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onEditOverlay,
              onScaleStart: (d) {
                setState(() {
                  _base = widget.overlay;
                  _moving = widget.overlay;
                  _start = d.focalPoint;
                  _overTrash = false;
                });
              },
              onScaleUpdate: (d) => _move(d, rect),
              onScaleEnd: (_) => _drop(),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: _moving == null
                      ? null
                      : Border.all(color: EditorColors.accent, width: 1.5),
                  borderRadius: BorderRadius.circular(AppRadius.tag),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _move(ScaleUpdateDetails d, Rect rect) {
    final base = _base;
    if (base == null || rect.isEmpty) return;
    final delta = d.focalPoint - _start;
    final box = _stage.currentContext?.findRenderObject() as RenderBox?;
    var overTrash = false;
    if (box != null && d.pointerCount == 1) {
      final local = box.globalToLocal(d.focalPoint);
      final trash = Offset(
        box.size.width / 2,
        box.size.height - VideoStage.trashLift,
      );
      overTrash = (local - trash).distance <= VideoStage.trashReach;
    }
    setState(() {
      _overTrash = overTrash;
      _moving = base.copyWith(
        x: (base.x + delta.dx / rect.width).clamp(0.0, 1.0),
        y: (base.y + delta.dy / rect.height).clamp(0.0, 1.0),
        scale: (base.scale * d.scale).clamp(0.2, 8.0),
        angle: base.angle + d.rotation,
      );
    });
  }

  void _drop() {
    final moved = _moving;
    final removed = _overTrash;
    setState(() {
      _moving = null;
      _base = null;
      _overTrash = false;
    });
    if (moved == null) return;
    if (removed) {
      widget.onOverlayChanged?.call(null);
    } else if (moved != widget.overlay) {
      widget.onOverlayChanged?.call(moved);
    }
  }
}

class _TextLayerPainter extends CustomPainter {
  const _TextLayerPainter(this.layer);

  final TextLayer layer;

  @override
  void paint(Canvas canvas, Size size) => paintTextLayer(canvas, size, layer);

  @override
  bool shouldRepaint(_TextLayerPainter old) => old.layer != layer;
}
