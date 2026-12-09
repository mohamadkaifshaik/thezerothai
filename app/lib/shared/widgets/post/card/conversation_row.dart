import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import 'post_card.dart';

/// Connect only adjacent posts with an actual parent/child relationship.
/// The rail sits in the avatar column, never across post text or controls.
class ConversationRow extends StatelessWidget {
  const ConversationRow({
    super.key,
    required this.child,
    this.connectBefore = false,
    this.connectAfter = false,
    this.threadReferenceStyle = false,
  });

  final Widget child;
  final bool connectBefore;
  final bool connectAfter;
  final bool threadReferenceStyle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    if (threadReferenceStyle) {
      return Stack(
        children: [
          if (connectAfter)
            PositionedDirectional(
              start:
                  AppSpacing.md + (AppThread.avatar - AppThread.railWidth) / 2,
              top: AppThread.rowTop + AppThread.avatar + AppThread.railGap,
              bottom: 0,
              width: AppThread.railWidth,
              child: ColoredBox(
                color: light
                    ? AppThread.rail
                    : theme.colorScheme.primary.withValues(
                        alpha: AppOpacity.threadRail,
                      ),
              ),
            ),
          child,
        ],
      );
    }
    // The middle of the card's avatar column, from its gutter.
    final rail = postCardGutterOf(context) + AppSpacing.minTapTarget / 2 - 1;
    // The design's teal rail: the accent at 35%.
    final railColor = Theme.of(context).colorScheme.primary
        .withValues(alpha: AppOpacity.threadRail);
    return Stack(
      children: [
        if (connectBefore)
          PositionedDirectional(
            start: rail,
            top: 0,
            height: kPostListTop,
            width: 2,
            child: ColoredBox(color: railColor),
          ),
        if (connectAfter)
          PositionedDirectional(
            start: rail,
            top: kPostListTop + AppSpacing.minTapTarget,
            bottom: 0,
            width: 2,
            child: ColoredBox(color: railColor),
          ),
        child,
      ],
    );
  }
}
