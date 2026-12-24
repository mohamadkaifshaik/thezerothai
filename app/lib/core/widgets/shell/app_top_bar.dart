import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../features/onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../shared/widgets/primitives/display/dz_mark.dart';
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
///   logo and the DZEROTH wordmark, with the avatar at the end) and **Search** ([AppTopBar.titleWidget]: a
///   44 dp search pill in the title slot). A 1 dp hairline sits under the
///   row unless a tab bar follows ([AppTopBar.divider] false, or the
///   sliver's `bottom`): the tab bar's own hairline is then the only
///   divider.
///
/// A pushed screen's header is `AppBackHeader`.
enum AppTopBarStyle { classic, primary }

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
///   height from the ambient text scale. The sliver measures it itself.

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
    accountMonogram: accountMonogram,
    divider: divider,
    height: heightOf(
      context,
      title: title != null,
      subtitle: subtitle != null,
      wordmark: wordmark,
      titleWidgetHeight: titleWidget == null ? null : titleWidgetHeight,
      style: style,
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
        (title ? line(theme.textTheme.titleLarge) : 0.0) +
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

  /// [AppTopBarStyle.primary] only: draws the logo and the "DZEROTH"
  /// wordmark at the start instead of the [title], and puts the account
  /// avatar at the end (Home). The [title] stays the accessible name of the header;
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
        },
  );

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (style == AppTopBarStyle.primary) {
      return PreferredSize(
        preferredSize: preferredSize,
        child: _DzBarFrame(
          height: preferredSize.height,
          borderWidth: divider ? AppHeaderTokens.divider : 0,
          child: _DzBarRow(
            title: title,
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
    this.bottom,
    this.bottomHeight = 0,
    this.divider = true,
    this.floating = true,
  });

  final AppTopBarStyle style;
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
      // Null would fall back to the theme's hairline.
      shape: border == 0
          ? const Border()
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final narrow = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    final scope = AppShellScope.maybeOf(context);
    final showAvatar =
        onBack == null && showAccountAvatar && narrow && scope != null;
    Widget titleBlock() {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null)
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
    if (centerTitle) {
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
  });

  final double height;
  final double borderWidth;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        border: borderWidth == 0
            ? null
            : Border(bottom: BorderSide(color: _primaryDividerColor(context))),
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

/// The row of [AppTopBarStyle.primary] ([AppHeaderTokens]): the title between
/// the leading control and the actions.
class _DzBarRow extends StatelessWidget {
  const _DzBarRow({
    this.title,
    this.actions,
    this.showAccountAvatar = true,
    this.onBack,
    this.accountMonogram,
    this.wordmark = false,
    this.titleWidget,
  });

  final String? title;
  final List<Widget>? actions;
  final bool showAccountAvatar;
  final VoidCallback? onBack;
  final String? accountMonogram;
  final bool wordmark;
  final Widget? titleWidget;

  @override
  Widget build(BuildContext context) {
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
    if (wordmark) return _brand(context, showAvatar: showAvatar);
    final Widget? leading = onBack != null
        ? _BackArrow(onPressed: onBack!)
        : showAvatar
        ? AppAvatarButton(
            size: AppHeaderTokens.avatar,
            monogram: accountMonogram,
          )
        : null;
    final Widget middle;
    if (titleWidget != null) {
      middle = titleWidget!;
    } else {
      middle = title == null
          ? const SizedBox.shrink()
          : Semantics(
              header: true,
              // Large text beside several actions: the title gets a little
              // smaller before a word is cut.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  title!,
                  maxLines: 1,
                  style: AppTextStyles.dzScreenTitle(theme),
                ),
              ),
            );
    }
    return AppTapAreaHost(
      child: Padding(
        padding: const EdgeInsetsDirectional.only(
          start: AppHeaderTokens.paddingStart,
          end: AppHeaderTokens.paddingEnd,
        ),
        child: Row(
          children: [
            if (leading != null) ...[
              leading,
              const SizedBox(width: AppHeaderTokens.titleGap - slack),
            ] else
              // No leading control: the title starts at the visual inset.
              const SizedBox(width: slack),
            Expanded(child: middle),
            ..._trailing,
          ],
        ),
      ),
    );
  }

  List<Widget> get _trailing => [
    for (final action in actions ?? const <Widget>[])
      Padding(
        padding: const EdgeInsetsDirectional.only(
          start: AppHeaderTokens.actionGap,
        ),
        child: action,
      ),
  ];

  /// Home on a phone: the logo and the wordmark, the account avatar at the
  /// end.
  Widget _brand(BuildContext context, {required bool showAvatar}) {
    final text = Text(
      _wordmark,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.fade,
      style: AppTextStyles.dzWordmark(Theme.of(context))
          .copyWith(fontSize: 16, letterSpacing: 1.3),
    );
    const avatarSlack =
        (AppHeaderTokens.target - AppAvatarButton.avatarSize) / 2;
    return AppTapAreaHost(
      child: Padding(
        padding: EdgeInsetsDirectional.only(
          start: AppHeaderTokens.visualInset,
          end: AppHeaderTokens.visualInset - (showAvatar ? avatarSlack : 0),
        ),
        child: Row(
          children: [
            ExcludeSemantics(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.tag),
                child: const ColoredBox(
                  color: AppPalette.navy,
                  child: DzMark(size: 32),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: title == null
                  ? ExcludeSemantics(child: text)
                  : Semantics(
                      header: true,
                      label: title,
                      excludeSemantics: true,
                      child: text,
                    ),
            ),
            ..._trailing,
            if (showAvatar) AppAvatarButton(monogram: accountMonogram),
          ],
        ),
      ),
    );
  }
}

/// The 44 dp back arrow of a primary bar with [AppTopBar.onBack]: a 22 dp chevron, with a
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
