import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';

/// The quiet end of a finite feed: a check, one line ([label], "You're
/// caught up" by default) and, when the feed is longer than a screen, a
/// "Back to top" text button. Shown under the last row once the server has no next page,
/// so the feed has a visible end instead of trailing off into blank space.
class FeedEndMarker extends StatelessWidget {
  const FeedEndMarker({super.key, required this.label, this.onBackToTop});

  static const markerKey = ValueKey('feed-end-marker');
  static const backToTopLabel = 'Back to top';

  /// Home, Lists and Communities: the viewer has seen everything new.
  static const caughtUp = "You're caught up";

  /// A profile's tabs: the account has nothing older to show.
  static const profileEnd = "That's everything";

  final String label;

  /// Scrolls the feed back to its first row. Null hides the button; it is
  /// also hidden while the enclosing scrollable has less than a screen to
  /// scroll (a short feed, or only a collapsing header's slack).
  final VoidCallback? onBackToTop;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // The marker's own scrollable (the feed, or a nested body's inner
    // view), read from this element so no deactivated ancestor is touched.
    final position = Scrollable.maybeOf(context)?.position;
    final scrolls =
        position != null &&
        position.hasContentDimensions &&
        position.maxScrollExtent > position.viewportDimension;
    final onBackToTop = scrolls ? this.onBackToTop : null;
    return Padding(
      key: markerKey,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(
            child: DzIcon(
              DzIcons.checkCircle,
              size: AppIconSize.md,
              color: context.appColors.accentText,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            label,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (onBackToTop != null) ...[
            const SizedBox(height: AppSpacing.xs),
            AppPillButton(
              label: backToTopLabel,
              variant: AppButtonVariant.text,
              onPressed: onBackToTop,
            ),
          ],
        ],
      ),
    );
  }
}
