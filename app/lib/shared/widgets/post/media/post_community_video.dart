part of 'post_video.dart';

class _CommunityVideoPlayer extends StatelessWidget {
  const _CommunityVideoPlayer({
    required this.picture,
    required this.duration,
    required this.muted,
    required this.onMute,
    required this.playing,
    required this.loading,
    required this.failed,
    required this.onPlay,
  });

  final Widget picture;
  final Duration? duration;
  final bool muted;
  final VoidCallback onMute;
  final bool playing;
  final bool loading;
  final bool failed;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    const scrim = AppPalette.mediaControlScrim;
    final theme = Theme.of(context);
    final totalSeconds = duration?.inSeconds ?? 0;
    final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
    return Stack(
      fit: StackFit.expand,
      children: [
        picture,
        if (loading)
          const Center(
            child: AppSpinner(size: AppIconSize.xl, color: AppPalette.white),
          )
        else if (failed || playing)
          Center(
            child: IconButton(
              tooltip: failed ? 'Retry video' : 'Pause video',
              onPressed: onPlay,
              icon: Icon(failed ? Icons.refresh : Icons.pause),
              iconSize: 26,
              style: IconButton.styleFrom(
                fixedSize: const Size.square(64),
                backgroundColor: AppPalette.mediaVideoPlayFill,
                foregroundColor: AppPalette.white,
              ),
            ),
          )
        else
          // No play glyph (as in Telegram): the picture itself is the button
          // that starts or resumes the clip.
          Tooltip(
            message: 'Play video',
            child: Semantics(
              button: true,
              label: 'Play video',
              excludeSemantics: true,
              onTap: onPlay,
              child: InkWell(onTap: onPlay),
            ),
          ),
        if (totalSeconds > 0)
          PositionedDirectional(
            start: 10,
            bottom: 10,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: scrim,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                child: Text(
                  '${totalSeconds ~/ 60}:$seconds',
                  style: AppTextStyles.dzFootnote(theme).copyWith(
                    color: AppPalette.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        PositionedDirectional(
          end: 6,
          bottom: 2,
          child: IconButton(
            tooltip: muted ? 'Unmute' : 'Mute',
            onPressed: onMute,
            style: IconButton.styleFrom(
              fixedSize: const Size.square(44),
              padding: EdgeInsets.zero,
              foregroundColor: AppPalette.white,
            ),
            icon: CircleAvatar(
              radius: 15,
              backgroundColor: scrim,
              foregroundColor: AppPalette.white,
              child: Icon(muted ? Icons.volume_off : Icons.volume_up, size: 16),
            ),
          ),
        ),
      ],
    );
  }
}
