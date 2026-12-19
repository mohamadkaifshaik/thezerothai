import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/stories/v1/stories.pb.dart' as pb;
import '../../domain/story_labels.dart';

/// The text and fill colours of a [StoryPillTone] in the current brightness:
/// teal for an outcome added, amber for developing, violet for disputed, red
/// for a scam warning.
({Color fg, Color bg}) storyToneColors(BuildContext context, StoryPillTone t) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return switch (t) {
    StoryPillTone.verified => (
      fg: dark ? AppPalette.tealElectric : AppPalette.tealText,
      bg: AppPalette.teal.withValues(alpha: dark ? 0.18 : 0.12),
    ),
    StoryPillTone.developing => (
      fg: dark ? AppPalette.amberOnDark : AppPalette.amberOnLight,
      bg: dark
          ? AppPalette.amberOnDark.withValues(alpha: 0.16)
          : AppPalette.warningSurfaceLight,
    ),
    StoryPillTone.disputed => (
      fg: dark ? AppPalette.disputedOnDark : AppPalette.disputedOnLight,
      bg: dark
          ? AppPalette.disputedOnDark.withValues(alpha: 0.16)
          : AppPalette.disputedSurfaceLight,
    ),
    StoryPillTone.scam => (
      fg: dark ? AppPalette.dangerOnDark : AppPalette.danger,
      bg: dark
          ? AppPalette.dangerOnDark.withValues(alpha: 0.16)
          : AppPalette.dangerSurfaceLight,
    ),
  };
}

/// The "Full Story" pill under a post's text. It shows only once the story
/// has a published node, or carries a scam warning (the server sends the
/// summary only then); a tap opens the timeline sheet.
class FullStoryPill extends StatelessWidget {
  const FullStoryPill({super.key, required this.summary, required this.onTap});

  final pb.StorySummary summary;
  final VoidCallback onTap;

  /// Whether a post with [s] shows the pill at all.
  /// The tap area added above and below the drawn pill (half of 48 - 36).
  /// A caller that pads the pill can take this off its own gap.
  static const double hitSlop = 6;

  static bool visibleFor(pb.StorySummary s) =>
      s.storyId.isNotEmpty && (s.publishedNodeCount > 0 || storyIsScam(s));

  @override
  Widget build(BuildContext context) {
    final tone = storyPillTone(summary.status);
    final c = storyToneColors(context, tone);
    final label = storyPillLabel(summary);
    final icon = switch (tone) {
      // No check mark: it would read as the account verification badge.
      StoryPillTone.verified => Icons.timeline,
      StoryPillTone.developing => Icons.timelapse,
      StoryPillTone.disputed => Icons.forum_outlined,
      StoryPillTone.scam => null,
    };
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Semantics(
        button: true,
        label: '$label. Opens the full story.',
        excludeSemantics: true,
        // The pill draws 36 dp tall; the space above and below it takes taps
        // too, so the target is the full 48 dp.
        child: GestureDetector(
          key: const ValueKey('full-story-pill-target'),
          behavior: HitTestBehavior.translucent,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: hitSlop),
            child: Material(
              color: c.bg,
              shape: const StadiumBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: const ValueKey('full-story-pill'),
                onTap: onTap,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: AppSpacing.minTapTarget - 2 * hitSlop,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.smd,
                      vertical: AppSpacing.xs,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (icon != null) ...[
                          Icon(icon, size: 16, color: c.fg),
                          const SizedBox(width: AppSpacing.xs),
                        ],
                        Flexible(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(
                                  color: c.fg,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Icon(Icons.chevron_right, size: 16, color: c.fg),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
