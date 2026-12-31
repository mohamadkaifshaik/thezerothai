import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../primitives/buttons/app_icon_button.dart';
import 'video_dock.dart';
import 'video_picture.dart';

/// The space kept clear at the bottom for the phone's tab bar.
const double _kBottomClear = 96;

/// The gap between the window and the screen's edges.
const double _kMargin = 12;

/// The window's corners.
const double _kRadius = 14;

/// The window is never shorter than this, so its three rows of 48 dp
/// controls (Expand and Close, play and the 10 s steps, sound and resize)
/// never overlap: a wide clip's window is wider instead.
const double _kMinHeight = 150;

/// Nor narrower than this: its middle row (back 10 s, play, forward 10 s).
const double _kMinWidth = 150;

/// How long the window's controls stay after a tap while it plays.
const Duration _kControlsFor = Duration(seconds: 3);

/// The mini-player ([VideoDock]) over every screen, and the clip alone when
/// the app is in picture-in-picture. Sits above the app's routes, so it
/// brings its own [Overlay] for its buttons' tooltips; taps outside the
/// window reach the app below.
class VideoDockOverlay extends StatefulWidget {
  const VideoDockOverlay({super.key, required this.onExpand});

  /// Opens the viewer on the docked clip (the viewer takes its player).
  final ValueChanged<DockedVideo> onExpand;

  @override
  State<VideoDockOverlay> createState() => _VideoDockOverlayState();
}

class _VideoDockOverlayState extends State<VideoDockOverlay> {
  late final _entry = OverlayEntry(builder: _build);

  @override
  void didUpdateWidget(VideoDockOverlay old) {
    super.didUpdateWidget(old);
    _entry.markNeedsBuild();
  }

  @override
  void dispose() {
    _entry
      ..remove()
      ..dispose();
    super.dispose();
  }

  Widget _build(BuildContext context) {
    final dock = VideoDockScope.watch(context);
    final docked = dock?.docked;
    if (dock == null || docked == null) return const SizedBox.shrink();
    if (!dock.shown) return const SizedBox.shrink();
    final pip = dock.pip.active.value;
    // The window stays (unseen) through picture-in-picture, so it comes back
    // where it was and at its size.
    return Stack(
      fit: StackFit.expand,
      children: [
        Offstage(
          offstage: pip,
          child: _MiniPlayer(
            key: ObjectKey(docked.player),
            video: docked,
            onExpand: () => widget.onExpand(docked),
            onClose: dock.close,
          ),
        ),
        if (pip) _PipView(player: docked.player),
      ],
    );
  }

  // The entry watches the dock itself.
  @override
  Widget build(BuildContext context) => Overlay(initialEntries: [_entry]);
}

/// The whole (small) window in picture-in-picture: the clip on black.
class _PipView extends StatelessWidget {
  const _PipView({required this.player});

  final VideoPlayerController player;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: AppColors.photoBackground,
    child: Center(
      child: ValueListenableBuilder<VideoPlayerValue>(
        valueListenable: player,
        builder: (context, value, _) => value.isInitialized
            ? AspectRatio(
                aspectRatio: value.aspectRatio,
                child: VideoPicture(player),
              )
            : const SizedBox.shrink(),
      ),
    ),
  );
}

/// X's dock: a rounded floating clip. A tap shows Expand, Close, back and
/// on 10 s, play/pause and the resize corner. A drag moves it; on release
/// it snaps to the nearest corner, or closes when flung off the side.
class _MiniPlayer extends StatefulWidget {
  const _MiniPlayer({
    super.key,
    required this.video,
    required this.onExpand,
    required this.onClose,
  });

  final DockedVideo video;
  final VoidCallback onExpand;
  final VoidCallback onClose;

  @override
  State<_MiniPlayer> createState() => _MiniPlayerState();
}

class _MiniPlayerState extends State<_MiniPlayer> {
  /// The corner it rests in: X's starts at the top left.
  bool _right = false;
  bool _bottom = false;

  /// Where a drag holds it (its top left); null at rest.
  Offset? _drag;

  /// The width chosen with the resize corner; null for the default.
  double? _width;

  /// The resize corner is held: the window follows it without easing.
  bool _resizing = false;
  bool _controls = false;
  Timer? _hide;

  VideoPlayerController get _player => widget.video.player;

  @override
  void dispose() {
    _hide?.cancel();
    super.dispose();
  }

  void _showControls(bool on) {
    _hide?.cancel();
    setState(() => _controls = on);
    if (on) _hide = Timer(_kControlsFor, _autoHide);
  }

  void _autoHide() {
    // Reaching a button with a screen reader takes longer than this; a tap on
    // the window still puts the controls away.
    if (!mounted || MediaQuery.accessibleNavigationOf(context)) return;
    if (_player.value.isPlaying) {
      setState(() => _controls = false);
    }
  }

  /// Keeps the controls up while they are used.
  void _touched() {
    if (_controls) _showControls(true);
  }

  Future<void> _playPause() async {
    _touched();
    final value = _player.value;
    value.isPlaying ? await _player.pause() : await _player.play();
  }

  Future<void> _toggleSound() async {
    _touched();
    await _player.setVolume(_player.value.volume > 0 ? 0 : 1);
  }

  Future<void> _step(int seconds) async {
    _touched();
    final value = _player.value;
    if (!value.isInitialized) return;
    var at = value.position + Duration(seconds: seconds);
    if (at.isNegative) at = Duration.zero;
    if (at > value.duration) at = value.duration;
    await _player.seekTo(at);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final area = constraints.biggest;
      final padding = MediaQuery.paddingOf(context);
      final value = _player.value;
      final aspect = value.isInitialized && value.aspectRatio > 0
          ? value.aspectRatio.clamp(9 / 16, 16 / 9).toDouble()
          : 16 / 9;
      final maxWidth = math.max(0.0, area.width - 2 * _kMargin);
      final maxHeight = area.height * 0.45;
      // Never narrower than its middle row (back, play, forward) nor
      // shorter than its three rows.
      final minWidth = math.min(
        maxWidth,
        math.max(_kMinWidth, _kMinHeight * aspect),
      );
      // A wide clip opens at 62% of the width; a tall one at a third of the
      // height, so it does not cover half the screen. The corner resizes
      // either up to 45% of the height.
      final initial = math.min(area.width * 0.62, area.height * 0.32 * aspect);
      final width = math.min(
        (_width ?? initial).clamp(minWidth, maxWidth),
        math.max(minWidth, maxHeight * aspect),
      );
      final size = Size(width, width / aspect);
      final bounds = Rect.fromLTRB(
        padding.left + _kMargin,
        padding.top + kToolbarHeight,
        area.width - padding.right - _kMargin,
        area.height - padding.bottom - _kBottomClear,
      );
      Offset corner(bool right, bool bottom) => Offset(
        right ? bounds.right - size.width : bounds.left,
        bottom ? math.max(bounds.top, bounds.bottom - size.height) : bounds.top,
      );
      final at = _drag ?? corner(_right, _bottom);
      return Stack(
        children: [
          AnimatedPositioned(
            duration: _drag != null || _resizing
                ? Duration.zero
                : const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            left: at.dx,
            top: at.dy,
            width: size.width,
            height: size.height,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _showControls(!_controls),
              onPanStart: (_) => setState(() => _drag = at),
              onPanUpdate: (d) =>
                  setState(() => _drag = (_drag ?? at) + d.delta),
              onPanEnd: (d) {
                final from = _drag ?? at;
                // Where a fling would carry it.
                final center =
                    from +
                    size.center(Offset.zero) +
                    d.velocity.pixelsPerSecond * 0.12;
                if (center.dx < 0 || center.dx > area.width) {
                  widget.onClose();
                  return;
                }
                setState(() {
                  _drag = null;
                  _right = center.dx > area.width / 2;
                  _bottom = center.dy > area.height / 2;
                });
              },
              child: _window(size, maxWidth, minWidth),
            ),
          ),
        ],
      );
    },
  );

  Widget _window(Size size, double maxWidth, double minWidth) => Semantics(
    container: true,
    label: 'Mini player',
    child: DecoratedBox(
      decoration: const BoxDecoration(
        borderRadius: BorderRadius.all(Radius.circular(_kRadius)),
        boxShadow: [
          BoxShadow(
            color: AppVideoViewer.dockShadow,
            blurRadius: 16,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.all(Radius.circular(_kRadius)),
        child: Material(
          color: AppColors.photoBackground,
          child: Theme(
            data: appDarkTheme,
            child: ValueListenableBuilder<VideoPlayerValue>(
              valueListenable: _player,
              builder: (context, value, _) => Stack(
                fit: StackFit.expand,
                children: [
                  if (value.isInitialized) VideoPicture(_player),
                  if (_controls)
                    ..._controlsOver(value, size, maxWidth, minWidth),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: 2,
                    child: _Progress(value: value),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );

  List<Widget> _controlsOver(
    VideoPlayerValue value,
    Size size,
    double maxWidth,
    double minWidth,
  ) {
    final style = IconButton.styleFrom(
      foregroundColor: AppColors.onPhotoBackground,
    );
    return [
      const ColoredBox(color: AppVideoViewer.dockScrim),
      PositionedDirectional(
        top: 0,
        start: 0,
        child: AppIconButton(
          icon: DzIcons.expand,
          tooltip: 'Expand video',
          overMedia: true,
          color: AppColors.onPhotoBackground,
          onPressed: widget.onExpand,
        ),
      ),
      PositionedDirectional(
        top: 0,
        end: 0,
        child: AppIconButton(
          icon: DzIcons.close,
          tooltip: 'Close mini player',
          overMedia: true,
          color: AppColors.onPhotoBackground,
          onPressed: widget.onClose,
        ),
      ),
      Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'Back 10 seconds',
              style: style,
              onPressed: () => _step(-10),
              icon: const Icon(Icons.replay_10),
            ),
            AppIconButton(
              icon: value.isPlaying ? DzIcons.pause : DzIcons.play,
              tooltip: value.isPlaying ? 'Pause video' : 'Play video',
              glyphSize: 36,
              dimension: 52,
              color: AppColors.onPhotoBackground,
              onPressed: _playPause,
            ),
            IconButton(
              tooltip: 'Forward 10 seconds',
              style: style,
              onPressed: () => _step(10),
              icon: const Icon(Icons.forward_10),
            ),
          ],
        ),
      ),
      // Sound in the corner by the screen's edge, resize in the other.
      Positioned(
        bottom: 0,
        left: _right ? null : 0,
        right: _right ? 0 : null,
        child: AppIconButton(
          icon: value.volume > 0 ? DzIcons.sound : DzIcons.mute,
          tooltip: value.volume > 0 ? 'Mute video' : 'Unmute video',
          overMedia: true,
          color: AppColors.onPhotoBackground,
          onPressed: _toggleSound,
        ),
      ),
      // The resize corner, on the side away from the screen's edge.
      Positioned(
        bottom: 0,
        left: _right ? 0 : null,
        right: _right ? null : 0,
        child: Semantics(
          container: true,
          label: 'Resize mini player',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: (_) => setState(() {
              _resizing = true;
              _width = size.width;
            }),
            onPanUpdate: (d) {
              _touched();
              final grow = _right ? -d.delta.dx : d.delta.dx;
              setState(
                () => _width = ((_width ?? size.width) + grow).clamp(
                  minWidth,
                  maxWidth,
                ),
              );
            },
            onPanEnd: (_) => setState(() => _resizing = false),
            onPanCancel: () => setState(() => _resizing = false),
            child: SizedBox.square(
              dimension: AppSpacing.minTapTarget,
              child: CustomPaint(painter: _CornerPainter(left: _right)),
            ),
          ),
        ),
      ),
    ];
  }
}

/// The played part of the clip along the window's bottom edge.
class _Progress extends StatelessWidget {
  const _Progress({required this.value});

  final VideoPlayerValue value;

  @override
  Widget build(BuildContext context) {
    final total = value.duration.inMicroseconds;
    final played = total <= 0
        ? 0.0
        : (value.position.inMicroseconds / total).clamp(0.0, 1.0);
    return ColoredBox(
      color: AppVideoViewer.scrubTrack,
      child: FractionallySizedBox(
        alignment: AlignmentDirectional.centerStart,
        widthFactor: played,
        child: const ColoredBox(color: AppVideoViewer.scrubPlayed),
      ),
    );
  }
}

/// X's resize mark: an L in the window's inner bottom corner.
class _CornerPainter extends CustomPainter {
  const _CornerPainter({required this.left});

  /// The mark sits in the bottom left corner (the window is on the right).
  final bool left;

  @override
  void paint(Canvas canvas, Size size) {
    const inset = 12.0;
    const arm = 12.0;
    final x = left ? inset : size.width - inset;
    final y = size.height - inset;
    final path = Path()
      ..moveTo(x, y - arm)
      ..lineTo(x, y)
      ..lineTo(left ? x + arm : x - arm, y);
    canvas.drawPath(
      path,
      Paint()
        ..color = AppColors.onPhotoBackground
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_CornerPainter old) => old.left != left;
}
