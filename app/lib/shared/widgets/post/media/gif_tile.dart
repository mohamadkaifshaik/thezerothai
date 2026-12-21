part of 'post_media.dart';

/// A GIF in a post: the still with a badge and a play control; the full file
/// is requested only once the user taps play or autoplay starts it. A tap on
/// the playing GIF returns to the still (the user's pause, kept until the GIF
/// has left the screen). The whole tile is the target (far over 48dp); the
/// ALT chip stays a separate control.
class _GifTile extends StatefulWidget {
  const _GifTile({
    super.key,
    required this.media,
    this.onExpiredError,
    this.onRetry,
  });

  final common.MediaRef media;
  final VoidCallback? onExpiredError;
  final VoidCallback? onRetry;

  @override
  State<_GifTile> createState() => _GifTileState();
}

class _GifTileState extends State<_GifTile> with AutoplayTileState<_GifTile> {
  /// The viewer tapped play.
  bool _tapped = false;

  /// Autoplay has it on screen.
  bool _auto = false;

  /// The viewer stopped it: autoplay leaves it until it is off screen.
  bool _stopped = false;

  bool get _playing => !_stopped && (_tapped || _auto);

  common.MediaRef get media => widget.media;

  @override
  AutoplayKind get autoplayKind => AutoplayKind.gif;

  @override
  bool get canAutoplay =>
      autoplaySettingAllows && media.url.isNotEmpty && !_stopped;

  @override
  void setAutoplay(bool on) {
    if (on != _auto) setState(() => _auto = on);
  }

  @override
  void release() {
    if (!_stopped && !_tapped) return;
    setState(() {
      _stopped = false;
      _tapped = false;
    });
  }

  void _toggle() {
    // Nothing to play without the full file (the still stays).
    if (media.url.isEmpty) return;
    setState(() {
      if (_playing) {
        _stopped = true;
        _tapped = false;
      } else {
        _stopped = false;
        _tapped = true;
      }
    });
    autoplayChanged();
  }

  @override
  Widget build(BuildContext context) {
    watchAutoplay(context);
    final colors = Theme.of(context).colorScheme;
    final blank = ColoredBox(color: colors.surfaceContainerHigh);
    final still = media.thumbUrl.isEmpty
        ? blank
        : _networkImage(
            media.thumbUrl,
            colors,
            media: media,
            onExpiredError: widget.onExpiredError,
            onRetry: widget.onRetry,
          );
    final alt = media.altText;
    final canPlay = media.url.isNotEmpty;
    final label = [
      if (alt.isNotEmpty) alt,
      if (_playing) 'GIF, playing' else if (canPlay) 'GIF, play' else 'GIF',
    ].join(', ');
    final control = Semantics(
      button: canPlay,
      image: true,
      label: label,
      hint: canPlay
          ? (_playing ? 'Double tap to stop' : 'Double tap to play')
          : null,
      excludeSemantics: true,
      onTap: canPlay ? _toggle : null,
      child: MouseRegion(
        // A pointer shows it can be tapped (web and desktop).
        cursor: canPlay ? SystemMouseCursors.click : MouseCursor.defer,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: canPlay ? _toggle : null,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Only now is the full URL requested; the still shows meanwhile.
              _playing
                  ? _networkImage(
                      media.url,
                      colors,
                      media: media,
                      placeholder: still,
                      onExpiredError: widget.onExpiredError,
                      onRetry: widget.onRetry,
                    )
                  : still,
              if (!_playing && canPlay)
                Center(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: colors.surface.withValues(alpha: 0.8),
                      shape: BoxShape.circle,
                      border: Border.all(color: colors.outlineVariant),
                    ),
                    child: SizedBox.square(
                      dimension: AppSpacing.minTapTarget,
                      child: Icon(
                        Icons.play_arrow_rounded,
                        size: AppIconSize.lg,
                        color: colors.onSurface,
                      ),
                    ),
                  ),
                ),
              const PositionedDirectional(
                bottom: AppSpacing.sm,
                end: AppSpacing.sm,
                child: GifBadge(),
              ),
            ],
          ),
        ),
      ),
    );
    return _withAltChip(control, alt);
  }
}
