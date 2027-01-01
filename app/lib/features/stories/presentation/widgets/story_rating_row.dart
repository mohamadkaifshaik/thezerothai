import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icon_data.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/states/app_tap_area.dart';
import '../../../../gen/dzeroth/stories/v1/stories.pb.dart' as pb;
import '../../../../gen/dzeroth/stories/v1/stories.pbenum.dart';
import '../../../../shared/format/view_count.dart';
import '../../../../shared/widgets/primitives/buttons/app_ink_well.dart';

/// How a note is rated: one quiet line like a feed post's actions. Helpful and
/// Not helpful, and Not needed while the note is still in review.
///
/// The words stay beside the glyphs, since a crossed circle says nothing by
/// itself. Where they don't fit, a narrow screen shows the glyphs and counts;
/// large text flows onto another line instead and keeps its words.
class StoryRatingRow extends StatelessWidget {
  const StoryRatingRow({super.key, required this.node, required this.onRate});

  final pb.StoryNode node;
  final ValueChanged<StoryVote> onRate;

  static const _spacing = 2.0;

  /// From here on the reader asked for large text: words matter more than
  /// staying on one line.
  static const _largeText = 1.3;

  @override
  Widget build(BuildContext context) {
    final published =
        node.status == StoryNodeStatus.STORY_NODE_STATUS_PUBLISHED;
    // The vote, the words drawn, the words spoken, the count, the glyph.
    final choices = [
      (
        StoryVote.STORY_VOTE_HELPFUL,
        'Helpful',
        'Helpful',
        node.helpfulCount,
        DzIcons.thumbUp,
      ),
      (
        StoryVote.STORY_VOTE_UNHELPFUL,
        'Not helpful',
        'Not helpful',
        node.unhelpfulCount,
        DzIcons.thumbDown,
      ),
      if (!published)
        (
          StoryVote.STORY_VOTE_NO_CONTEXT_NEEDED,
          'Not needed',
          'No context needed',
          node.noContextNeededCount,
          DzIcons.ban,
        ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        var width = -2 * AppIconSize.actionSidePadding;
        for (final (vote, label, _, count, _) in choices) {
          width += _RateButton.widthOf(
            context,
            text: _RateButton.textOf(label, count, words: true),
            selected: node.viewerVote == vote,
          );
        }
        width += _spacing * (choices.length - 1);
        final words =
            width <= constraints.maxWidth ||
            MediaQuery.textScalerOf(context).scale(1) > _largeText;
        return AppTapArea.bleed(
          bleed: AppIconSize.actionSidePadding,
          child: Wrap(
            spacing: _spacing,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final (vote, label, spoken, count, icon) in choices)
                _RateButton(
                  key: ValueKey('vote-${vote.name}-${node.nodeId}'),
                  label: label,
                  spoken: spoken,
                  count: count,
                  icon: icon,
                  words: words,
                  selected: node.viewerVote == vote,
                  onTap: () => onRate(vote),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _RateButton extends StatelessWidget {
  const _RateButton({
    super.key,
    required this.label,
    required this.spoken,
    required this.count,
    required this.icon,
    required this.words,
    required this.selected,
    required this.onTap,
  });

  final String label;

  /// The full name, for the tooltip and a screen reader.
  final String spoken;
  final int count;
  final DzIconData icon;
  final bool words;
  final bool selected;
  final VoidCallback onTap;

  /// "Helpful 12"; no zero, as in the feed.
  static String textOf(String label, int count, {required bool words}) =>
      [if (words) label, if (count > 0) formatCompactCount(count)].join(' ');

  static TextStyle _style(ThemeData theme, {required bool selected}) =>
      AppTextStyles.dzCount(theme)
          .copyWith(fontWeight: selected ? AppTypeTokens.weightUi : null);

  static double widthOf(
    BuildContext context, {
    required String text,
    required bool selected,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: _style(Theme.of(context), selected: selected),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return math.max(
      AppIconSize.actionTarget,
      (width +
              AppIconSize.postAction +
              AppIconSize.actionCountGap +
              2 * AppIconSize.actionSidePadding)
          .ceilToDouble(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final color = selected ? colors.accentText : colors.text2;
    final text = textOf(label, count, words: words);
    final votes = count == 1 ? '1 vote' : '$count votes';
    void tap() {
      unawaited(HapticFeedback.lightImpact());
      onTap();
    }

    final button = Semantics(
      selected: selected,
      button: true,
      label: 'Rate $spoken, $votes${selected ? ', your rating' : ''}',
      onTap: onTap,
      excludeSemantics: true,
      child: AppInkResponse(
        onTap: tap,
        radius: AppSpacing.lg,
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: AppIconSize.actionTarget,
            minHeight: AppIconSize.actionTarget,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppIconSize.actionSidePadding,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                DzIcon(
                  icon,
                  size: AppIconSize.postAction,
                  color: color,
                  // Not by colour alone. A filled circle would hide its slash.
                  fill: selected && icon != DzIcons.ban ? 1 : 0,
                  strokeWidth: selected && icon == DzIcons.ban ? 3 : null,
                ),
                if (text.isNotEmpty) ...[
                  const SizedBox(width: AppIconSize.actionCountGap),
                  Flexible(
                    child: Text(
                      text,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.fade,
                      style: _style(
                        theme,
                        selected: selected,
                      ).copyWith(color: color),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
    return AppTapArea(
      child: words
          ? button
          : Tooltip(message: spoken, excludeFromSemantics: true, child: button),
    );
  }
}
