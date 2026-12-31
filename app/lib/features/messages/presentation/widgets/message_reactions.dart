import 'package:material_ui/material_ui.dart';

import '../../../../core/widgets/states/app_tap_area.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../domain/e2ee/pipeline/encrypted_messaging.dart'
    show ReactionSummary;

/// The quick reactions of a message menu, in order.
const kQuickReactions = <String>['👍', '❤️', '😂', '😮', '😢', '🙏'];

/// The button that opens the quick reactions.
const kReactLabel = 'React';

/// The menu entry's semantics label prefix ("React with 👍").
const kReactWithLabel = 'React with';

/// Wide enough for the quick reactions in a popup menu.
const kReactionMenuConstraints = BoxConstraints(minWidth: 112, maxWidth: 336);

/// A row of [kQuickReactions] (48 dp targets); the caller's current one is
/// tinted, and picking it again takes it back.
class ReactionQuickBar extends StatelessWidget {
  const ReactionQuickBar({super.key, required this.onPick, this.selected});

  /// The caller's current reaction on the message, if any.
  final String? selected;
  final ValueChanged<String> onPick;

  /// Key of the bar.
  static const barKey = ValueKey('reaction-quick-bar');

  @override
  Widget build(BuildContext context) {
    final accent = context.appColors.accentText;
    return Row(
      key: barKey,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final emoji in kQuickReactions)
          Semantics(
            button: true,
            selected: emoji == selected,
            label: '$kReactWithLabel $emoji',
            onTap: () => onPick(emoji),
            excludeSemantics: true,
            child: AppInkResponse(
              onTap: () => onPick(emoji),
              radius: AppSpacing.minTapTarget / 2,
              child: Container(
                width: AppSpacing.minTapTarget,
                height: AppSpacing.minTapTarget,
                alignment: Alignment.center,
                decoration: emoji == selected
                    ? BoxDecoration(
                        shape: BoxShape.circle,
                        color: accent.withValues(alpha: 0.16),
                      )
                    : null,
                child: Text(emoji, style: const TextStyle(fontSize: 24)),
              ),
            ),
          ),
      ],
    );
  }
}

/// [ReactionQuickBar] as the first entry of a popup menu: picking an emoji
/// closes the menu with that emoji (a `String`) as its value.
class ReactionMenuEntry extends PopupMenuEntry<Object> {
  const ReactionMenuEntry({super.key, this.selected});

  final String? selected;

  @override
  double get height => AppSpacing.minTapTarget + 8;

  @override
  bool represents(Object? value) => false;

  @override
  State<ReactionMenuEntry> createState() => _ReactionMenuEntryState();
}

class _ReactionMenuEntryState extends State<ReactionMenuEntry> {
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: AppSpacing.xs),
    child: ReactionQuickBar(
      selected: widget.selected,
      onPick: (emoji) => Navigator.pop<Object>(context, emoji),
    ),
  );
}

/// The reactions under a bubble: one pill per emoji with its count (the
/// caller's own in the accent). Tapping a pill toggles the caller's
/// reaction to that emoji; null [onToggle]: read-only.
class ReactionChips extends StatelessWidget {
  const ReactionChips({super.key, required this.reactions, this.onToggle});

  final List<ReactionSummary> reactions;
  final ValueChanged<String>? onToggle;

  /// Key of the chips row.
  static const chipsKey = ValueKey('reaction-chips');

  @override
  Widget build(BuildContext context) {
    if (reactions.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final accent = context.appColors.accentText;
    // Up over the bubble's edge.
    return Transform.translate(
      offset: const Offset(0, -6),
      child: Wrap(
        key: chipsKey,
        spacing: 4,
        runSpacing: 4,
        children: [
          for (final r in reactions)
            AppTapArea(
              child: Semantics(
                button: onToggle != null,
                selected: r.mine,
                label:
                    '${r.emoji} ${r.count}${r.mine ? ', including you' : ''}',
                onTap: onToggle == null ? null : () => onToggle!(r.emoji),
                excludeSemantics: true,
                child: Material(
                  color: r.mine
                      ? context.appColors.tealTint
                      : colors.surfaceContainer,
                  shape: StadiumBorder(
                    side: BorderSide(
                      color: r.mine ? accent : context.appColors.hairline,
                    ),
                  ),
                  child: AppInkWell(
                    customBorder: const StadiumBorder(),
                    onTap: onToggle == null ? null : () => onToggle!(r.emoji),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: 2,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 4,
                        children: [
                          Text(
                            r.emoji,
                            style: const TextStyle(fontSize: AppFontSize.small),
                          ),
                          Text(
                            '${r.count}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: AppFontSize.caption,
                              height: 16 / 12,
                              fontWeight: AppTypeTokens.weightUi,
                              color: r.mine ? accent : null,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The caller's emoji among [reactions], or null.
String? ownReaction(List<ReactionSummary> reactions) {
  for (final r in reactions) {
    if (r.mine) return r.emoji;
  }
  return null;
}
