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
/// about). [titleTrailing] sits right after the title text on its line (a
/// verified tick; a long title ellipsizes before it). [actions] sit at the
/// end (an overflow menu); all default to nothing, so existing callers are
/// unchanged.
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
    this.leading,
    this.verticalPadding = AppSpacing.sm,
    this.dividerColor,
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

  /// Replaces the back button (a root destination leads with the account
  /// avatar instead: there is nothing to go back to).
  final Widget? leading;
  final double verticalPadding;
  final Color? dividerColor;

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
                leading ??
                    IconButton(
                      tooltip: backTooltip,
                      icon: Icon(
                        backIcon ??
                            (phone ? Icons.chevron_left : Icons.arrow_back),
                      ),
                      onPressed: onBack,
                    ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Semantics(
                    header: true,
                    child:
                        titleContent ??
                        (subtitle == null
                            ? _titleText(titleStyle)
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _titleText(titleStyle),
                                  Text(
                                    subtitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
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
        AppFullBleed(child: Divider(height: 1, color: dividerColor)),
      ],
    );
  }

  Widget _titleText(TextStyle? style) {
    final text = Text(
      title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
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
