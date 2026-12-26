import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../features/posts/domain/content_label.dart';
import '../../../../gen/dzeroth/posts/v1/posts.pbenum.dart' as pb;

/// Compact pill displaying an author-chosen [pb.ContentLabel] (`Fact`,
/// `Opinion`, `Rumor`, `Humor`, `Question`). Renders nothing for `UNSPECIFIED`.
class PostContentLabelBadge extends StatelessWidget {
  const PostContentLabelBadge({
    super.key,
    required this.label,
    this.compact = false,
  });

  final pb.ContentLabel label;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final parsed = PostContentLabel.fromWire(label);
    if (parsed == PostContentLabel.none) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final (bg, fg) = switch (parsed) {
      PostContentLabel.fact => (
        cs.primaryContainer.withValues(alpha: 0.7),
        cs.onPrimaryContainer,
      ),
      PostContentLabel.rumor => (
        cs.tertiaryContainer.withValues(alpha: 0.75),
        cs.onTertiaryContainer,
      ),
      _ => (cs.surfaceContainerHighest, cs.onSurfaceVariant),
    };
    return Semantics(
      label: 'Content label: ${parsed.displayLabel}',
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 6 : 8,
          vertical: compact ? 2 : 3,
        ),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Text(
          parsed.displayLabel,
          style: theme.textTheme.labelSmall?.copyWith(
            color: fg,
            fontWeight: FontWeight.w600,
            fontSize: compact ? 11 : 12,
          ),
        ),
      ),
    );
  }
}

/// Compact pill disclosing AI-generated media or post content.
class AiGeneratedBadge extends StatelessWidget {
  const AiGeneratedBadge({super.key, this.onDarkOverlay = false});

  final bool onDarkOverlay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final bg = onDarkOverlay
        ? cs.scrim.withValues(alpha: 0.72)
        : cs.surfaceContainerHighest;
    // The patch is dark in both themes, so its ink is light in both.
    final fg = onDarkOverlay
        ? AppColors.onPhotoBackground
        : cs.onSurfaceVariant;
    return Semantics(
      label: 'AI-generated content',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(AppRadius.tag),
        ),
        child: Text(
          'AI-generated',
          style: theme.textTheme.labelSmall?.copyWith(
            color: fg,
            fontWeight: FontWeight.w600,
            fontSize: AppFontSize.badge,
          ),
        ),
      ),
    );
  }
}
