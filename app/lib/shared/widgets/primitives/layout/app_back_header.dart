import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/states/app_tap_area.dart';
import '../buttons/app_icon_button.dart';
import 'app_main_column.dart';

/// The header of a page: [AppHeaderRow] over a hairline. Use it inside a main
/// column; as a `Scaffold.appBar` use `AppPageBar`, and `AppTopBar` where it
/// scrolls away with the page.
class AppBackHeader extends StatelessWidget {
  const AppBackHeader({
    super.key,
    required this.title,
    required this.onBack,
    this.close = false,
    this.backTooltip,
    this.titleContent,
    this.subtitle,
    this.titleTrailing,
    this.actions = const [],
    this.showBack = true,
    this.namesRoute = false,
    this.titleMaxLines = 1,
    this.line = true,
  });

  /// See [AppHeaderRow].
  final String title;
  final VoidCallback? onBack;
  final bool close;
  final String? backTooltip;
  final Widget? titleContent;
  final String? subtitle;
  final Widget? titleTrailing;
  final List<Widget> actions;
  final bool showBack;
  final bool namesRoute;
  final int? titleMaxLines;

  /// The hairline under it; none over a form.
  final bool line;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      // The controls across the pane on the tablet layout (T8f, one header
      // rule): Back at the pane's leading edge, the actions at its trailing
      // edge. A pass-through everywhere else.
      AppFullBleed(
        interactive: true,
        child: AppHeaderRow(
          title: title,
          onBack: onBack,
          close: close,
          backTooltip: backTooltip,
          titleContent: titleContent,
          subtitle: subtitle,
          titleTrailing: titleTrailing,
          actions: actions,
          showBack: showBack,
          namesRoute: namesRoute,
          titleMaxLines: titleMaxLines,
        ),
      ),
      // Spans the pane on the tablet layout (the column's bleed).
      if (line) const AppFullBleed(child: Divider(height: 1)),
    ],
  );
}

/// The row of every page header: a Back button (a cross where [close]), the
/// [title] (announced as a header, one line) and the [actions], 4 dp apart, at
/// the end. At least 60 dp on a phone and 68 on wider windows.
///
/// [titleContent] replaces the title text with richer content (a
/// conversation's avatar, name and handle, a search field); [title] is then
/// only the accessible name. [subtitle] puts one muted line under the title
/// (the viewer's @handle, "3 pending", the plan a People page is about); an
/// empty one keeps its line, unspoken, for text that is still loading.
/// [titleTrailing] sits right after the title text on its line (a verified
/// tick; a long title ellipsizes before it).
class AppHeaderRow extends StatelessWidget {
  const AppHeaderRow({
    super.key,
    required this.title,
    required this.onBack,
    this.close = false,
    this.backTooltip,
    this.titleContent,
    this.subtitle,
    this.titleTrailing,
    this.actions = const [],
    this.showBack = true,
    this.leading,
    this.namesRoute = false,
    this.verticalPadding = AppHeaderTokens.paddingV,
    this.titleMaxLines = 1,
    this.endInset,
  });

  /// Empty for a header that is only a search field.
  final String title;

  /// Null leaves the button disabled (a form mid-save).
  final VoidCallback? onBack;

  /// A form or a pop-up closes instead of going back.
  final bool close;

  /// "Back", or "Close" where [close], when null.
  final String? backTooltip;
  final Widget? titleContent;
  final String? subtitle;
  final Widget? titleTrailing;
  final List<Widget> actions;

  /// False where there is nothing to go back to: a rail destination, or a
  /// page beside the list it came from.
  final bool showBack;

  /// Before the title where there is no Back: a main page's account menu. It
  /// keeps its own distance from the edge.
  final Widget? leading;

  /// Whether a screen reader announces the page by [title] when it opens.
  final bool namesRoute;

  /// A search field's tap area is taller than what it draws, so it needs less
  /// around it.
  final double verticalPadding;

  /// The most lines of the title and the subtitle; null lets a title someone
  /// wrote (a plan's) take the ones it needs.
  final int? titleMaxLines;

  /// From the last action to the edge; the row's own when null.
  final double? endInset;

  static bool _phone(BuildContext context) =>
      MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;

  /// The height of a row whose content is [content] high.
  static double heightFor(BuildContext context, double content) => math.max(
    _phone(context) ? AppHeaderTokens.rowPhone : AppHeaderTokens.rowWide,
    (content + 2 * AppHeaderTokens.paddingV).ceilToDouble(),
  );

  /// The title's style on every page.
  static TextStyle titleStyle(BuildContext context) =>
      AppTextStyles.dzTitle(Theme.of(context));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final phone = _phone(context);
    final style = titleStyle(context);
    final subtitle = this.subtitle;
    final leading = showBack ? null : this.leading;
    return AppTapAreaHost(
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: heightFor(context, 0)),
        child: Padding(
          padding: EdgeInsetsDirectional.fromSTEB(
            showBack
                ? (phone ? AppSpacing.xs : AppSpacing.sm)
                : leading != null
                ? 0
                : (phone ? AppSpacing.md : 20),
            verticalPadding,
            endInset ?? (phone ? AppSpacing.sm : AppSpacing.smd),
            verticalPadding,
          ),
          child: Row(
            children: [
              if (showBack)
                AppIconButton(
                  tooltip: backTooltip ?? (close ? 'Close' : 'Back'),
                  icon: close ? DzIcons.close : DzIcons.back,
                  glyphSize: 24,
                  onPressed: onBack,
                ),
              ?leading,
              Expanded(
                child: Padding(
                  padding: EdgeInsetsDirectional.only(
                    start: showBack || leading != null
                        ? AppHeaderTokens.gap
                        : 0,
                  ),
                  child: Semantics(
                    // A search field is no heading.
                    header: title.isNotEmpty,
                    namesRoute: namesRoute ? true : null,
                    child: titleContent != null
                        ? DefaultTextStyle.merge(
                            style: style,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            child: titleContent!,
                          )
                        : (subtitle == null
                              ? _titleText(style)
                              : Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _titleText(style),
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
                                              height: 17 / 13,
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
              ),
              for (final action in actions) ...[
                const SizedBox(width: AppHeaderTokens.gap),
                // Very large text would push the last action off a phone.
                MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.6,
                  child: action,
                ),
              ],
            ],
          ),
        ),
      ),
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
