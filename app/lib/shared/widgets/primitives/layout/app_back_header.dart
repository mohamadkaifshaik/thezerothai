import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import 'app_main_column.dart';

/// The header of a pushed list page (followers/following): a back button, the
/// [title] (announced as a header, one line) and a divider underneath. Use it
/// inside a main column; [onBack] decides where Back goes. Purely
/// presentational.
///
/// [titleContent] replaces the one-line title text with richer content (the
/// conversation header's avatar, name and handle); [title] is then only the
/// accessible name of the header. [subtitle] puts one muted line under the
/// title (the viewer's @handle, "3 pending", the plan a People page is
/// about); an empty one keeps its line, unspoken, for text that is still
/// loading. [titleTrailing] sits right after the title text on its line (a
/// verified tick; a long title ellipsizes before it). [actions] sit at the
/// end (an overflow menu).
///
/// Every pushed page has this one header: 64 dp, a chevron on a phone and an
/// arrow on wider layouts. As a `Scaffold.appBar` use `AppPageBar`.
class AppBackHeader extends StatelessWidget {
  const AppBackHeader({
    super.key,
    required this.title,
    required this.onBack,
    this.backTooltip = 'Back',
    this.backIcon,
    this.titleContent,
    this.subtitle,
    this.titleTrailing,
    this.actions = const [],
    this.showBack = true,
    this.namesRoute = false,
    this.verticalPadding = AppSpacing.sm,
    this.titleMaxLines = 1,
  });

  final String title;

  /// Null leaves the button disabled (a form mid-save).
  final VoidCallback? onBack;
  final String backTooltip;

  /// The leading button's glyph: a form that closes instead of going back
  /// uses [Icons.close].
  final IconData? backIcon;
  final Widget? titleContent;
  final String? subtitle;
  final Widget? titleTrailing;
  final List<Widget> actions;

  /// False where there is nothing to go back to: a rail destination, or a
  /// page beside the list it came from.
  final bool showBack;

  /// Whether a screen reader announces the page by [title] when it opens.
  final bool namesRoute;

  /// A conversation's header is taller inside, so it needs less around it.
  final double verticalPadding;

  /// The most lines of the title and the subtitle; null lets a title someone
  /// wrote (a plan's) take the ones it needs.
  final int? titleMaxLines;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    final titleStyle = phone
        ? AppTextStyles.dzTitle(theme)
        : theme.textTheme.titleLarge;
    final subtitle = this.subtitle;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // The controls across the pane on the tablet layout (T8f, one header
        // rule): Back at the pane's leading edge, the actions at its
        // trailing edge. A pass-through everywhere else.
        AppFullBleed(
          interactive: true,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: AppSpacing.xs,
              vertical: verticalPadding,
            ),
            child: Row(
              children: [
                if (showBack) ...[
                  IconButton(
                    tooltip: backTooltip,
                    icon: Icon(
                      backIcon ??
                          (phone ? Icons.chevron_left : Icons.arrow_back),
                    ),
                    onPressed: onBack,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                ] else
                  // The row keeps its height without the button's 48 dp.
                  const SizedBox(
                    width: AppSpacing.smd,
                    height: AppSpacing.minTapTarget,
                  ),
                Expanded(
                  child: Semantics(
                    header: true,
                    namesRoute: namesRoute ? true : null,
                    child: titleContent != null
                        ? DefaultTextStyle.merge(
                            style: titleStyle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            child: titleContent!,
                          )
                        : (subtitle == null
                              ? _titleText(titleStyle)
                              : Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _titleText(titleStyle),
                                    ExcludeSemantics(
                                      excluding: subtitle.isEmpty,
                                      child: Text(
                                        subtitle.isEmpty ? ' ' : subtitle,
                                        maxLines: titleMaxLines,
                                        overflow: titleMaxLines == null
                                            ? null
                                            : TextOverflow.ellipsis,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: theme
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                            ),
                                      ),
                                    ),
                                  ],
                                )),
                  ),
                ),
                ...actions,
              ],
            ),
          ),
        ),
        // Spans the pane on the tablet layout (the column's bleed).
        const AppFullBleed(child: Divider(height: 1)),
      ],
    );
  }

  Widget _titleText(TextStyle? style) {
    final text = Text(
      title,
      maxLines: titleMaxLines,
      overflow: titleMaxLines == null ? null : TextOverflow.ellipsis,
      style: style,
    );
    final trailing = titleTrailing;
    if (trailing == null) return text;
    return Row(
      children: [
        Flexible(child: text),
        const SizedBox(width: AppSpacing.xs),
        // The title's style, so a verified tick can size itself from it.
        DefaultTextStyle.merge(style: style, child: trailing),
      ],
    );
  }
}
