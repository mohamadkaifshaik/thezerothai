import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../features/onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../icons/dz_icon.dart';
import '../../icons/dz_icons.dart';
import '../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../shared/widgets/primitives/buttons/app_round_action.dart';
import '../../../shared/widgets/primitives/layout/app_tab_bar.dart'
    show PaneWideSliver;
import '../../theme/app_theme.dart';
import 'app_shell_scope.dart';
import '../states/app_tap_area.dart';

/// The look of an [AppTopBar].
///
/// * [classic]: the bar of the secondary screens.
/// * [primary]: the one header of every primary screen (Home, Explore,
///   Plans, Rankings, Messages, Notifications) at every width, sized only by
///   [AppHeaderTokens]: a 64 dp row, the 40 dp account avatar at the start
///   on phones (it opens the drawer; a Back arrow instead when
///   [AppTopBar.onBack] is set), an Inter Display 24/800 title
///   ([AppTextStyles.dzScreenTitle]) and 44 dp [AppRoundAction]s 8 dp apart
///   at the end, 16 dp from both edges. Three variants share that frame:
///   **Title** ([AppTopBar.title]), **Brand** ([AppTopBar.wordmark]: the
///   centred DZEROTH wordmark) and **Search** ([AppTopBar.titleWidget]: a
///   44 dp search pill in the title slot). A 1 dp hairline sits under the
///   row unless a tab bar follows ([AppTopBar.divider] false, or the
///   sliver's `bottom`): the tab bar's own hairline is then the only
///   divider.
/// * [back]: the Dz back header (the pushed Z screens): a 44 dp back arrow
///   (48 dp tap area), an Inter 22/800 title and the same actions.
///   [AppTopBar.onBack] is its callback (without one the arrow pops the
///   route). Settings passes [AppTextStyles.dzBackTitleSettings] as its
///   `titleStyle`.
enum AppTopBarStyle { classic, primary, back }

/// The top bar of a main screen: a row with, on narrow layouts, the account
/// **avatar button** (36dp avatar in a 48dp tap target) that opens the
/// shell's drawer, then the [title] and trailing [actions], over the 1px
/// hairline of the app bar theme.
///
/// The avatar button exists only below 600dp *and* inside the shell (an
/// [AppShellScope]); on wide layouts the navigation rail carries the account
/// chip, and the bar shows just the title.
///
/// The look (ADR-0034):
///
/// * the surface is the page colour at 88 % alpha, so content scrolls faintly
///   under it (decision D4 of the W0 plan: no blur; a blur is costly on the
///   web);
/// * the row is 53dp and **grows with the text scale** instead of scaling the
///   title down. A `Scaffold.appBar` reads [preferredSize] without a
///   `BuildContext`, so build it with [AppTopBar.of], which measures the
///   height from the ambient text scale. The sliver measures it itself;
/// * [wordmark] replaces the title with the "DZEROTH" wordmark (Home).

///
/// Use [AppTopBar.of] as a `Scaffold.appBar`, or [AppTopBar.sliver] at the
/// top of a `CustomScrollView` (floating and snapping, like the Home feed).
/// [AppTopBar.new] is the fixed 53dp bar: it cannot grow, so a title block
/// taller than the row overflows (a layout error in debug
/// and tests). Use [AppTopBar.of] wherever the text scale can exceed 1.0.

class AppTopBar extends StatelessWidget implements PreferredSizeWidget {
  const AppTopBar({
    super.key,
    this.title,
    this.subtitle,
    this.actions,
    this.showAccountAvatar = true,
    this.centerTitle = false,
    this.wordmark = false,
    this.onBack,
    this.titleWidget,
    this.style = AppTopBarStyle.classic,
    this.titleStyle,
    this.accountMonogram,
    this.divider = true,
  }) : _height = null;

  const AppTopBar._({
    super.key,
    this.title,
    this.subtitle,
    this.actions,
    this.showAccountAvatar = true,
    this.centerTitle = false,
    this.wordmark = false,
    this.onBack,
    this.titleWidget,
    this.style = AppTopBarStyle.classic,
    this.titleStyle,
    this.accountMonogram,
    this.divider = true,
    required double height,
  }) : _height = height;

  /// The look; see [AppTopBarStyle].
  final AppTopBarStyle style;
  final String? accountMonogram;

  /// [AppTopBarStyle.primary] only: the 1 dp hairline under the row. Pass
  /// false when a tab bar follows the header (its hairline is the divider).
  final bool divider;

  /// The title's type role on the Dz styles, when the artboard differs from
  /// the default ([AppTextStyles.dzScreenTitle] for [AppTopBarStyle.primary],
  /// [AppTextStyles.dzTitle] for [AppTopBarStyle.back]): e.g.
  /// [AppTextStyles.dzBackTitleSettings] on Settings. Primary screens never
  /// pass one. Ignored by [AppTopBarStyle.classic].
  final TextStyle? titleStyle;

  /// The bar sized for the text scale of [context]: the row is [heightOf],
  /// so a large text scale grows the bar instead of shrinking the title.
  /// Call it in `build` (it reads `MediaQuery`, so the caller rebuilds when
  /// the text scale changes).
  static AppTopBar of(
    BuildContext context, {
    Key? key,
    String? title,
    String? subtitle,
    List<Widget>? actions,
    bool showAccountAvatar = true,
    bool centerTitle = false,
    bool wordmark = false,
    VoidCallback? onBack,
    Widget? titleWidget,
    double? titleWidgetHeight,
    AppTopBarStyle style = AppTopBarStyle.classic,
    TextStyle? titleStyle,
    String? accountMonogram,
    bool divider = true,
  }) => AppTopBar._(
    key: key,
    title: title,
    subtitle: subtitle,
    actions: actions,
    showAccountAvatar: showAccountAvatar,
    centerTitle: centerTitle,
    wordmark: wordmark,
    onBack: onBack,
    titleWidget: titleWidget,
    style: style,
    titleStyle: titleStyle,
    accountMonogram: accountMonogram,
    divider: divider,
    height: heightOf(
      context,
      title: title != null,
      subtitle: subtitle != null,
      wordmark: wordmark,
      titleWidgetHeight: titleWidget == null ? null : titleWidgetHeight,
      style: style,
      titleStyle: titleStyle,
      divider: divider,
    ),
  );

  /// The row height at the text scale of [context]:
  /// `max(headerRow, textScaler.scale(line heights) + padding)`.
  static double heightOf(
    BuildContext context, {
    bool title = true,
    bool subtitle = false,
    bool wordmark = false,
    double? titleWidgetHeight,
    AppTopBarStyle style = AppTopBarStyle.classic,
    TextStyle? titleStyle,
    bool divider = true,
  }) {
    if (style == AppTopBarStyle.primary) {
      return _primaryRowHeight(
            context,
            wordmark: wordmark,
            titleWidgetHeight: titleWidgetHeight,
          ) +
          (divider ? AppHeaderTokens.divider : 0);
    }
    if (style != AppTopBarStyle.classic) {
      // The Dz header as the canvas renders it (content-box): a 76 dp row
      // (60 + 8 + 8) growing when the title's line outgrows its 60 dp
      // content, plus the 1 dp hairline under the row.
      final scaler = MediaQuery.textScalerOf(context);
      final textStyle = _dzTitleStyle(Theme.of(context), style, titleStyle);
      final line =
          scaler.scale(textStyle.fontSize ?? 24) * (textStyle.height ?? 1.25);
      final row = math.max(
        AppSize.dzHeaderRow,
        (line + _verticalPadding * 4 + _dzRowPadding * 2).ceilToDouble(),
      );
      return row + AppSize.dzHeaderBorder;
    }
    final theme = Theme.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    double line(TextStyle? style) {
      if (style == null) return 0;
      return scaler.scale(style.fontSize ?? 14) * (style.height ?? 1.2);
    }

    if (titleWidgetHeight != null) {
      // Never under the 53dp row (so the bar matches the others at the
      // default text scale); it grows only when the widget is taller.
      return math.max(AppSize.headerRow, titleWidgetHeight.ceilToDouble());
    }
    final text =
        (wordmark
            ? line(AppTextStyles.wordmark(theme))
            : title
            ? line(theme.textTheme.titleLarge)
            : 0.0) +
        (subtitle ? line(theme.textTheme.bodyMedium) : 0.0);
    return math.max(
      AppSize.headerRow,
      (text + _verticalPadding * 2).ceilToDouble(),
    );
  }

  final String? title;

  /// A custom widget in the title slot (Explore's search field): it takes the
  /// space between the avatar and the actions, in place of [title] and
  /// [subtitle]. Size the bar with `titleWidgetHeight` of [AppTopBar.of] /
  /// [AppTopBar.sliver] when it is taller than the row. On
  /// [AppTopBarStyle.primary] it is the Search variant.
  final Widget? titleWidget;

  /// A second, secondary line under the title (the handle, a post count).
  final String? subtitle;

  final List<Widget>? actions;

  /// Whether narrow layouts show the account drawer button. Every primary
  /// destination keeps it: with Profile off the phone bar (ADR-0034) the avatar
  /// is how phones reach Profile and the secondary destinations.
  final bool showAccountAvatar;

  /// Centers the title independently of the leading and trailing controls.
  final bool centerTitle;

  /// Draws the centred "DZEROTH" wordmark instead of the
  /// [title] (Home). The [title] stays the accessible name of the header;
  /// pass no [title] when the screen has a heading of its own, and the
  /// wordmark is then left out of the semantics tree.
  final bool wordmark;

  /// A pushed screen's header (the PostDetail and PostThread designs): a
  /// leading Back button in place of the account avatar, and the title at
  /// 19 sp / 800, start-aligned on every platform. Null keeps the main-screen
  /// bar.
  final VoidCallback? onBack;

  /// The row height measured by [AppTopBar.of]; null for the fixed bar.
  final double? _height;

  /// The same bar as a floating, snapping sliver. It spans the whole pane
  /// ([PaneWideSliver]); give it [onBack] for a pushed screen's Back arrow,
  /// [titleWidget] (with [titleWidgetHeight]) for a custom title slot.
  ///
  /// [AppTopBarStyle.primary] only: `bottom` (with `bottomHeight`, e.g.
  /// [AppTabBar.heightFor]) is a tab bar that floats with the header and
  /// owns the divider; `divider: false` drops the hairline when a separate
  /// pinned tab bar follows; `floating: false` scrolls it away with the
  /// content instead of snapping back.
  static Widget sliver({
    Key? key,
    String? title,
    String? subtitle,
    List<Widget>? actions,
    bool showAccountAvatar = true,
    bool centerTitle = false,
    bool wordmark = false,
    VoidCallback? onBack,
    Widget? titleWidget,
    double? titleWidgetHeight,
    AppTopBarStyle style = AppTopBarStyle.classic,
    TextStyle? titleStyle,
    Widget? bottom,
    double bottomHeight = 0,
    bool divider = true,
    bool floating = true,
  }) => _SliverTopBar(
    key: key,
    title: title,
    subtitle: subtitle,
    actions: actions,
    showAccountAvatar: showAccountAvatar,
    centerTitle: centerTitle,
    wordmark: wordmark,
    onBack: onBack,
    titleWidget: titleWidget,
    titleWidgetHeight: titleWidgetHeight,
    style: style,
    titleStyle: titleStyle,
    bottom: bottom,
    bottomHeight: bottomHeight,
    divider: divider,
    floating: floating,
  );

  @override
  Size get preferredSize => Size.fromHeight(
    _height ??
        switch (style) {
          AppTopBarStyle.classic => AppSize.headerRow,
          AppTopBarStyle.primary =>
            AppHeaderTokens.row + (divider ? AppHeaderTokens.divider : 0),
          AppTopBarStyle.back => AppSize.dzHeaderRow + AppSize.dzHeaderBorder,
        },
  );

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (style != AppTopBarStyle.classic) {
      return PreferredSize(
        preferredSize: preferredSize,
        child: _DzBarFrame(
          height: preferredSize.height,
          borderWidth: _borderOf(style, divider: divider),
          primary: style == AppTopBarStyle.primary,
          child: _DzBarRow(
            style: style,
            title: title,
            titleStyle: titleStyle,
            actions: actions,
            showAccountAvatar: showAccountAvatar,
            onBack: onBack,
            accountMonogram: accountMonogram,
            wordmark: wordmark,
            titleWidget: titleWidget,
          ),
        ),
      );
    }
    return PreferredSize(
      preferredSize: preferredSize,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surface.withValues(alpha: _alpha),
          border: Border(bottom: BorderSide(color: colors.outlineVariant)),
        ),
        child: SafeArea(
          bottom: false,
          child: SizedBox(
            height: preferredSize.height,
            child: _BarRow(
              title: title,
              subtitle: subtitle,
              actions: actions,
              showAccountAvatar: showAccountAvatar,
              centerTitle: centerTitle,
              wordmark: wordmark,
              onBack: onBack,
              titleWidget: titleWidget,
            ),
          ),
        ),
      ),
    );
  }
}

/// Surface alpha of the bar.
const double _alpha = 0.88;

/// Space kept above and below the title block when the bar grows.
const double _verticalPadding = AppSpacing.xs;

/// The Dz header's own top and bottom padding (`padding: 8px ...`).
const double _dzRowPadding = 8;

/// The title role of a Dz header: [override] or the style's default.
TextStyle _dzTitleStyle(
  ThemeData theme,
  AppTopBarStyle style,
  TextStyle? override,
) =>
    override ??
    switch (style) {
      AppTopBarStyle.primary => AppTextStyles.dzScreenTitle(theme),
      _ => AppTextStyles.dzTitle(theme),
    };

/// The hairline under a Dz header row.
double _borderOf(AppTopBarStyle style, {required bool divider}) =>
    style == AppTopBarStyle.primary
    ? (divider ? AppHeaderTokens.divider : 0)
    : AppSize.dzHeaderBorder;

/// Vertical air kept above and below the primary header's content when a
/// large text scale grows the row past [AppHeaderTokens.row].
const double _primaryRowAir = 8;

/// The primary header's row at the ambient text scale: never under
/// [AppHeaderTokens.row]; it grows when the title, wordmark or search field
/// outgrows it.
double _primaryRowHeight(
  BuildContext context, {
  bool wordmark = false,
  double? titleWidgetHeight,
}) {
  final theme = Theme.of(context);
  final scaler = MediaQuery.textScalerOf(context);
  final double content;
  if (titleWidgetHeight != null) {
    content = titleWidgetHeight;
  } else {
    final style = wordmark
        ? AppTextStyles.dzWordmark(theme)
        : AppTextStyles.dzScreenTitle(theme);
    content = scaler.scale(style.fontSize ?? 24) * (style.height ?? 1.25);
  }
  return math.max(
    AppHeaderTokens.row,
    (content + 2 * _primaryRowAir).ceilToDouble(),
  );
}

/// The wordmark; a brand name, not translatable copy.
const String _wordmark = 'DZEROTH';

class _SliverTopBar extends StatelessWidget implements PaneWideSliver {
  const _SliverTopBar({
    super.key,
    this.title,
    this.subtitle,
    this.actions,
    this.showAccountAvatar = true,
    this.centerTitle = false,
    this.wordmark = false,
    this.onBack,
    this.titleWidget,
    this.titleWidgetHeight,
    this.style = AppTopBarStyle.classic,
    this.titleStyle,
    this.bottom,
    this.bottomHeight = 0,
    this.divider = true,
    this.floating = true,
  });

  final AppTopBarStyle style;
  final TextStyle? titleStyle;
  final VoidCallback? onBack;
  final Widget? titleWidget;
  final double? titleWidgetHeight;
  final Widget? bottom;
  final double bottomHeight;
  final bool divider;
  final bool floating;

  final String? title;
  final String? subtitle;
  final List<Widget>? actions;
  final bool showAccountAvatar;
  final bool centerTitle;
  final bool wordmark;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (style == AppTopBarStyle.primary) return _primary(context);
    if (style != AppTopBarStyle.classic) {
      final height = AppTopBar.heightOf(
        context,
        style: style,
        titleStyle: titleStyle,
      );
      return SliverAppBar(
        floating: true,
        snap: true,
        automaticallyImplyLeading: false,
        excludeHeaderSemantics: true,
        toolbarHeight: height,
        titleSpacing: 0,
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        shape: Border(bottom: BorderSide(color: colors.outlineVariant)),
        title: _AmbientTextScale(
          textScaler: MediaQuery.textScalerOf(context),
          // The row sits above the hairline the shape paints in the last dp.
          child: SizedBox(
            height: height,
            child: Padding(
              padding: const EdgeInsets.only(bottom: AppSize.dzHeaderBorder),
              child: _DzBarRow(
                style: style,
                title: title,
                titleStyle: titleStyle,
                actions: actions,
                showAccountAvatar: showAccountAvatar,
                onBack: onBack,
              ),
            ),
          ),
        ),
      );
    }
    return SliverAppBar(
      floating: true,
      snap: true,
      automaticallyImplyLeading: false,
      // The row marks its own title as the header: the app bar's wrapper
      // would merge the avatar button and the actions into it.
      excludeHeaderSemantics: true,
      // Grows with the text scale, for a title alone too.
      toolbarHeight: AppTopBar.heightOf(
        context,
        title: title != null,
        subtitle: subtitle != null,
        wordmark: wordmark,
        titleWidgetHeight: titleWidget == null ? null : titleWidgetHeight,
      ),
      titleSpacing: 0,
      backgroundColor: colors.surface.withValues(alpha: _alpha),
      // Material's `AppBar` caps the text scale of its title at 1.34; the
      // row has grown to fit, so give the title the ambient scale back.
      // Only the scaler is overridden: the paddings stay those the app
      // bar's own safe area has already consumed.
      title: _AmbientTextScale(
        textScaler: MediaQuery.textScalerOf(context),
        child: _BarRow(
          title: title,
          subtitle: subtitle,
          actions: actions,
          showAccountAvatar: showAccountAvatar,
          centerTitle: centerTitle,
          wordmark: wordmark,
          onBack: onBack,
          titleWidget: titleWidget,
        ),
      ),
    );
  }
}

extension on _SliverTopBar {
  /// The primary header as a sliver: the row, then [bottom] (a tab bar)
  /// under it, floating and snapping together.
  Widget _primary(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final hasBottom = bottom != null;
    final border = !hasBottom && divider ? AppHeaderTokens.divider : 0.0;
    final row = _primaryRowHeight(
      context,
      wordmark: wordmark,
      titleWidgetHeight: titleWidget == null ? null : titleWidgetHeight,
    );
    return SliverAppBar(
      floating: floating,
      snap: floating,
      automaticallyImplyLeading: false,
      excludeHeaderSemantics: true,
      toolbarHeight: row + border + (hasBottom ? bottomHeight : 0),
      titleSpacing: 0,
      backgroundColor: colors.surface,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      elevation: 0,
      shape: border == 0
          ? null
          : Border(bottom: BorderSide(color: _primaryDividerColor(context))),
      title: _AmbientTextScale(
        textScaler: MediaQuery.textScalerOf(context),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: row + border,
              child: Padding(
                padding: EdgeInsets.only(bottom: border),
                child: _DzBarRow(
                  style: AppTopBarStyle.primary,
                  title: title,
                  actions: actions,
                  showAccountAvatar: showAccountAvatar,
                  onBack: onBack,
                  wordmark: wordmark,
                  titleWidget: titleWidget,
                ),
              ),
            ),
            ?bottom,
          ],
        ),
      ),
    );
  }
}

/// The primary header's hairline: the same colour as the tab bars' (the
/// light divider, `outlineVariant` on dark).
Color _primaryDividerColor(BuildContext context) {
  final theme = Theme.of(context);
  return theme.brightness == Brightness.light
      ? AppPalette.notificationDividerLight
      : theme.colorScheme.outlineVariant;
}

/// Replaces only the text scaler of the nearest `MediaQuery` for [child].
class _AmbientTextScale extends StatelessWidget {
  const _AmbientTextScale({required this.textScaler, required this.child});

  final TextScaler textScaler;
  final Widget child;

  @override
  Widget build(BuildContext context) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: textScaler),
    child: child,
  );
}

/// The content of the bar: avatar button, title block, trailing actions.
class _BarRow extends StatelessWidget {
  const _BarRow({
    this.title,
    this.subtitle,
    this.actions,
    this.showAccountAvatar = true,
    this.centerTitle = false,
    this.wordmark = false,
    this.onBack,
    this.titleWidget,
  });

  /// See [AppTopBar.titleWidget].
  final Widget? titleWidget;

  /// See [AppTopBar.onBack].
  final VoidCallback? onBack;

  final String? title;
  final String? subtitle;
  final List<Widget>? actions;
  final bool showAccountAvatar;
  final bool centerTitle;

  /// The wordmark instead of the title.
  final bool wordmark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final narrow = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    final scope = AppShellScope.maybeOf(context);
    final showAvatar =
        onBack == null && showAccountAvatar && narrow && scope != null;
    final showWordmark = wordmark;
    final centered = centerTitle || showWordmark;
    Widget titleBlock() {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showWordmark)
            _Wordmark(label: title)
          else if (title != null)
            Semantics(
              header: true,
              child: Text(
                title!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: onBack == null
                    ? theme.textTheme.titleLarge
                    : theme.textTheme.titleLarge?.copyWith(
                        fontSize: 19,
                        letterSpacing: -0.38,
                      ),
              ),
            ),
          if (subtitle != null)
            Text(
              subtitle!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      );
    }

    final leading = onBack != null
        // PostDetail/PostThread .dc.html: the 44 dp Back disc at x = 16
        // (its 48 dp target starts at 14) and the title at x = 68.
        ? Padding(
            padding: const EdgeInsetsDirectional.only(start: 14, end: 6),
            child: AppIconButton(
              icon: Icons.chevron_left,
              tooltip: 'Back',
              onPressed: onBack,
            ),
          )
        : showAvatar
        ? const Padding(
            padding: EdgeInsets.only(left: AppSpacing.sm),
            child: AppAvatarButton(),
          )
        : const SizedBox(width: AppSpacing.md);
    if (titleWidget != null) {
      return Row(
        children: [
          leading,
          if (showAvatar) const SizedBox(width: AppSpacing.sm),
          Expanded(child: Center(child: titleWidget)),
          ..._spaced(actions),
          const SizedBox(width: AppSpacing.sm),
        ],
      );
    }
    // Raised actions are discs: they need more air from the screen edge.
    const endGap = SizedBox(width: AppSpacing.sm);
    final trailing = Row(
      mainAxisSize: MainAxisSize.min,
      children: [..._spaced(actions), endGap],
    );
    if (centered) {
      return Row(
        children: [
          Expanded(
            child: Align(alignment: Alignment.centerLeft, child: leading),
          ),
          Expanded(flex: 2, child: Center(child: titleBlock())),
          Expanded(
            child: Align(alignment: Alignment.centerRight, child: trailing),
          ),
        ],
      );
    }
    return Row(
      children: [
        leading,
        if (showAvatar) const SizedBox(width: AppSpacing.sm),
        Expanded(child: titleBlock()),
        ..._spaced(actions),
        endGap,
      ],
    );
  }
}

/// The classic row's actions, each [AppTopBarAction] [AppHeaderTokens.actionGap]
/// from the widget before it (other action widgets keep their own spacing).
List<Widget> _spaced(List<Widget>? actions) => [
  for (final action in actions ?? const <Widget>[])
    if (action is AppTopBarAction)
      Padding(
        padding: const EdgeInsetsDirectional.only(
          start: AppHeaderTokens.actionGap,
        ),
        child: action,
      )
    else
      action,
];

/// The surface of a Dz header: the page colour with the 1 dp hairline under
/// the row (CSS content-box: the border adds to the row, it does not eat
/// into it). [height] is the row plus the hairline.
class _DzBarFrame extends StatelessWidget {
  const _DzBarFrame({
    required this.height,
    required this.borderWidth,
    required this.child,
    this.primary = false,
  });

  final double height;
  final double borderWidth;
  final bool primary;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        border: borderWidth == 0
            ? null
            : Border(
                bottom: BorderSide(
                  color: primary
                      ? _primaryDividerColor(context)
                      : colors.outlineVariant,
                ),
              ),
      ),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: height,
          child: Padding(
            padding: EdgeInsets.only(bottom: borderWidth),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// The row of the Dz header variants ([AppTopBarStyle.screen] and
/// [AppTopBarStyle.back]): 8 dp from the start edge, 12 dp from the end, the
/// title between the leading control and the actions.
class _DzBarRow extends StatelessWidget {
  const _DzBarRow({
    required this.style,
    this.title,
    this.titleStyle,
    this.actions,
    this.showAccountAvatar = true,
    this.onBack,
    this.accountMonogram,
    this.wordmark = false,
    this.titleWidget,
  });

  final AppTopBarStyle style;
  final String? title;
  final TextStyle? titleStyle;
  final List<Widget>? actions;
  final bool showAccountAvatar;
  final VoidCallback? onBack;
  final String? accountMonogram;
  final bool wordmark;
  final Widget? titleWidget;

  @override
  Widget build(BuildContext context) {
    if (style == AppTopBarStyle.primary) return _primary(context);
    final theme = Theme.of(context);
    final back = style == AppTopBarStyle.back;
    final narrow = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    final showAvatar =
        !back &&
        showAccountAvatar &&
        narrow &&
        AppShellScope.maybeOf(context) != null;
    final Widget leading;
    if (back) {
      leading = _BackArrow(
        onPressed: onBack ?? () => Navigator.maybePop(context),
      );
    } else if (showAvatar) {
      leading = AppAvatarButton(
        size: AppSize.dzHeaderAvatar,
        monogram: accountMonogram,
      );
    } else {
      leading = const SizedBox(width: AppSpacing.sm);
    }
    final textStyle = _dzTitleStyle(theme, style, titleStyle);
    // The host spans the row's side padding, so the back arrow's and the
    // round actions' 48 dp rings stay reachable where they reach past the
    // Row's own bounds (2 dp into the 8 / 12 dp padding).
    return AppTapAreaHost(
      child: Padding(
        padding: const EdgeInsetsDirectional.only(start: 8, end: 12),
        child: Row(
          children: [
            leading,
            SizedBox(width: back ? 6 : AppSpacing.smd - 4),
            Expanded(
              child: title == null
                  ? const SizedBox.shrink()
                  : Semantics(
                      header: true,
                      child: Text(
                        title!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textStyle,
                      ),
                    ),
            ),
            for (final action in actions ?? const <Widget>[])
              Padding(
                padding: const EdgeInsetsDirectional.only(start: AppSpacing.sm),
                child: action,
              ),
          ],
        ),
      ),
    );
  }
}

extension on _DzBarRow {
  /// The primary header's row ([AppHeaderTokens]).
  Widget _primary(BuildContext context) {
    final theme = Theme.of(context);
    final narrow = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    final showAvatar =
        onBack == null &&
        showAccountAvatar &&
        narrow &&
        AppShellScope.maybeOf(context) != null;
    // Both leading controls sit in a 48 dp target; the visual gap to the
    // title is [AppHeaderTokens.titleGap].
    const slack = (AppHeaderTokens.target - AppHeaderTokens.avatar) / 2;
    final Widget? leading = onBack != null
        ? _BackArrow(onPressed: onBack!)
        : showAvatar
        ? AppAvatarButton(
            size: AppHeaderTokens.avatar,
            monogram: accountMonogram,
          )
        : null;
    final trailing = <Widget>[
      for (final action in actions ?? const <Widget>[])
        Padding(
          padding: const EdgeInsetsDirectional.only(
            start: AppHeaderTokens.actionGap,
          ),
          child: action,
        ),
    ];
    final Widget middle;
    if (wordmark) {
      final text = Text(
        _wordmark,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.fade,
        style: AppTextStyles.dzWordmark(theme),
      );
      middle = title == null
          ? ExcludeSemantics(child: text)
          : Semantics(
              header: true,
              label: title,
              excludeSemantics: true,
              child: text,
            );
    } else if (titleWidget != null) {
      middle = titleWidget!;
    } else {
      middle = title == null
          ? const SizedBox.shrink()
          : Semantics(
              header: true,
              child: Text(
                title!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _dzTitleStyle(theme, AppTopBarStyle.primary, titleStyle),
              ),
            );
    }
    final Widget content;
    if (wordmark) {
      // The wordmark is centred on the screen, whatever the widths of the
      // controls at either end.
      content = NavigationToolbar(
        centerMiddle: true,
        middleSpacing: AppHeaderTokens.titleGap - slack,
        leading: leading,
        middle: middle,
        trailing: Row(mainAxisSize: MainAxisSize.min, children: trailing),
      );
    } else {
      content = Row(
        children: [
          if (leading != null) ...[
            leading,
            const SizedBox(width: AppHeaderTokens.titleGap - slack),
          ] else
            // No leading control: the title starts at the visual inset.
            const SizedBox(width: slack),
          Expanded(child: middle),
          ...trailing,
        ],
      );
    }
    return AppTapAreaHost(
      child: Padding(
        padding: const EdgeInsetsDirectional.only(
          start: AppHeaderTokens.paddingStart,
          end: AppHeaderTokens.paddingEnd,
        ),
        child: content,
      ),
    );
  }
}

/// The 44 dp back arrow of [AppTopBarStyle.back]: a 22 dp chevron, with a
/// 48 dp tap area around it (the layout keeps 44).
class _BackArrow extends StatelessWidget {
  const _BackArrow({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return AppTapArea(child: _arrow(context));
  }

  Widget _arrow(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Back',
      onTap: onPressed,
      excludeSemantics: true,
      child: Tooltip(
        message: 'Back',
        excludeFromSemantics: true,
        child: InkResponse(
          onTap: onPressed,
          radius: AppSize.dzHeaderAction / 2,
          child: SizedBox.square(
            dimension: AppSize.dzHeaderAction,
            child: Center(
              child: DzIcon(
                DzIcons.back,
                size: 22,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The "DZEROTH" wordmark of the Home bar. [label] (the screen's name) is its
/// accessible name and makes it the screen's header; without one the screen
/// has a heading of its own and the wordmark is decoration.
class _Wordmark extends StatelessWidget {
  const _Wordmark({this.label});

  final String? label;

  @override
  Widget build(BuildContext context) {
    final text = Text(
      _wordmark,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.fade,
      style: AppTextStyles.wordmark(Theme.of(context)),
    );
    if (label == null) return ExcludeSemantics(child: text);
    return Semantics(
      header: true,
      label: label,
      excludeSemantics: true,
      child: text,
    );
  }
}

/// A trailing action of the top bar with a Material icon: the same 44 dp
/// [AppRoundAction] disc as every header action. The header row spaces the
/// actions ([AppHeaderTokens.actionGap]).
class AppTopBarAction extends StatelessWidget {
  const AppTopBarAction({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => AppRoundAction.material(
    icon: icon,
    tooltip: tooltip,
    onPressed: onPressed,
  );
}

/// The 36dp avatar in a 48dp tap target; opens the drawer. Public so other
/// header rows (the Explore search row) can lead with it on narrow layouts;
/// it needs an [AppShellScope] above it.
class AppAvatarButton extends StatelessWidget {
  const AppAvatarButton({super.key, this.size = avatarSize, this.monogram});

  /// Diameter of the avatar inside the 48dp target (36; the Dz header uses
  /// 40).
  static const double avatarSize = 36;

  final double size;
  final String? monogram;

  @override
  Widget build(BuildContext context) {
    final scope = AppShellScope.maybeOf(context)!;
    final avatarUrl = context.select(
      (OnboardingBloc bloc) => bloc.state.profile?.avatarThumbUrl ?? '',
    );
    // No photo: the person's own initials, as on the rail's account chip.
    final name = context.select((OnboardingBloc bloc) {
      final profile = bloc.state.profile;
      if (profile == null) return '';
      return profile.displayName.isEmpty ? profile.handle : profile.displayName;
    });
    return Semantics(
      button: true,
      label: 'Open account menu',
      excludeSemantics: true,
      onTap: scope.openDrawer,
      child: InkResponse(
        onTap: scope.openDrawer,
        radius: AppSpacing.minTapTarget / 2,
        child: SizedBox(
          width: AppSpacing.minTapTarget,
          height: AppSpacing.minTapTarget,
          child: Center(
            child: AppAvatar(
              url: avatarUrl,
              radius: size / 2,
              name: name,
              monogram: monogram,
            ),
          ),
        ),
      ),
    );
  }
}
