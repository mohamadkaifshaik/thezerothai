import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/states/app_tap_area.dart';
import '../../../../shared/widgets/primitives/buttons/app_focus_ring.dart';
import '../../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../domain/full_story_action.dart';
import '../../domain/story_labels.dart';
import 'full_story_pill.dart';

/// How much of the pill's label is drawn. The action row picks the widest one
/// that keeps it on one line; the spoken label and the tooltip never change.
enum FullStoryLabel {
  full('Full Story'),
  short('Story'),
  icon('');

  const FullStoryLabel(this.text);

  final String text;
}

/// Full Story in a post's action row, before Save: a quiet book to add
/// context, the same with a teal dot while notes wait for ratings, and a
/// filled pill once there is context to read.
///
/// The drawn box is [target] tall like its neighbours', in a 48 dp tap area.
class FullStoryActionButton extends StatelessWidget {
  const FullStoryActionButton({
    super.key,
    required this.action,
    this.label = FullStoryLabel.full,
    this.iconSize = AppIconSize.postAction,
    this.target = AppIconSize.actionTarget,
    this.idleColor,
  });

  final FullStoryAction action;
  final FullStoryLabel label;
  final double iconSize;
  final double target;

  /// The glyph's colour while there is nothing to read (the row's own).
  final Color? idleColor;

  static const double dotSize = 7;
  static const double _pillHeight = 32;
  static const double _pillPadding = 10;
  static const double _pillGap = 5;

  /// Around the pill, so it does not touch the actions beside it.
  static const double _pillMargin = 4;

  static TextStyle _labelStyle(ThemeData theme) =>
      AppTextStyles.dzCount(theme).copyWith(fontWeight: AppTypeTokens.weightUi);

  /// The width the button takes with [label], for the row to choose one.
  static double widthOf(
    BuildContext context, {
    required FullStoryActionState state,
    required FullStoryLabel label,
    required double target,
  }) {
    if (!state.isPill || label == FullStoryLabel.icon) return target;
    final painter = TextPainter(
      text: TextSpan(text: label.text, style: _labelStyle(Theme.of(context))),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return (width +
            AppIconSize.sm +
            _pillGap +
            2 * (_pillPadding + _pillMargin))
        .ceilToDouble();
  }

  void _tap() {
    unawaited(HapticFeedback.lightImpact());
    action.onPressed();
  }

  @override
  Widget build(BuildContext context) {
    final state = action.state;
    return AppTapArea(
      child: Tooltip(
        message: state.tooltip,
        excludeFromSemantics: true,
        child: Semantics(
          button: true,
          label: state.tooltip,
          excludeSemantics: true,
          onTap: action.onPressed,
          child: state.isPill ? _pill(context) : _glyph(context),
        ),
      ),
    );
  }

  Widget _glyph(BuildContext context) {
    final colors = context.appColors;
    return AppInkResponse(
      key: const ValueKey('full-story-action'),
      onTap: _tap,
      radius: AppSpacing.lg,
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      child: SizedBox.square(
        dimension: target,
        child: Center(
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              DzIcon(
                DzIcons.book,
                size: iconSize,
                color: idleColor ?? colors.text2,
              ),
              if (action.state == FullStoryActionState.pending)
                PositionedDirectional(
                  top: -2,
                  end: -3,
                  child: DecoratedBox(
                    key: const ValueKey('full-story-dot'),
                    decoration: BoxDecoration(
                      color: colors.primaryFill,
                      shape: BoxShape.circle,
                    ),
                    child: const SizedBox.square(dimension: dotSize),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _pill(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final disputed = storyToneColors(context, StoryPillTone.disputed);
    // Navy on teal: white on this teal is about 2.5:1.
    final (fill, ink) = action.state == FullStoryActionState.disputed
        ? (disputed.bg, disputed.fg)
        : (colors.primaryFill, colors.primaryFillLabel);
    final iconOnly = label == FullStoryLabel.icon;
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: target, minWidth: target),
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: _pillMargin),
          child: AppFocusRing(
            child: Material(
              color: fill,
              shape: const StadiumBorder(),
              clipBehavior: Clip.antiAlias,
              child: AppInkWell(
                key: const ValueKey('full-story-action'),
                customBorder: const StadiumBorder(),
                onTap: _tap,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: _pillHeight,
                    minWidth: _pillHeight,
                  ),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: iconOnly ? 0 : _pillPadding,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        DzIcon(DzIcons.book, size: AppIconSize.sm, color: ink),
                        if (!iconOnly) ...[
                          const SizedBox(width: _pillGap),
                          Flexible(
                            child: Text(
                              label.text,
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.ellipsis,
                              style: _labelStyle(theme).copyWith(color: ink),
                            ),
                          ),
                        ],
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
