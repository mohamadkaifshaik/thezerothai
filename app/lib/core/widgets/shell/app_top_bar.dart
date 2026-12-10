import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../features/onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../icons/dz_icon.dart';
import '../../icons/dz_icons.dart';
import '../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../shared/widgets/primitives/layout/app_tab_bar.dart'
    show PaneWideSliver;
import '../../feature_flags/feature_flags.dart';
import '../../feature_flags/ui_shell_feature_flag.dart';
import '../../theme/app_theme.dart';
import 'app_shell_scope.dart';
import '../states/app_tap_area.dart';

/// The look of an [AppTopBar].
///
/// * [classic]: the bar every screen has today (the `ui_shell` flag decides
///   between its redesigned and legacy forms).
/// * [screen]: the Dz screen header (Plans, Messages, Explore...): the
///   canvas's `height: 60px; padding: 8px` rendered content-box, so a 76 dp
///   row ([AppSize.dzHeaderRow]) over a 1 dp hairline, the 40 dp account
///   avatar at the start (it opens the drawer, as ever), a Jakarta 24/800
///   title and [AppRoundAction]s at the end. Not flag-dependent.
/// * [back]: the Dz back header (the pushed Z screens): a 44 dp back arrow
///   (48 dp tap area), an Inter 22/800 title and the same actions.
///   [AppTopBar.onBack] is its callback (without one the arrow pops the
///   route). Settings passes [AppTextStyles.dzBackTitleSettings] as its
///   `titleStyle`.
enum AppTopBarStyle { classic, screen, back, notifications }

/// The top bar of a main screen: a row with, on narrow layouts, the account
/// **avatar button** (36dp avatar in a 48dp tap target) that opens the
/// shell's drawer, then the [title] and trailing [actions], over the 1px
/// hairline of the app bar theme.
///
/// The avatar button exists only below 600dp *and* inside the shell (an
/// [AppShellScope]); on wide layouts the navigation rail carries the account
/// chip, and the bar shows just the title.
///
/// With the `ui_shell` flag on (the redesign, ADR-0034):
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
/// With `ui_shell` off the legacy bar is drawn unchanged: 53dp, 92 % alpha,
/// the title block scaled down to fit a fixed row.
///
/// Use [AppTopBar.of] as a `Scaffold.appBar`, or [AppTopBar.sliver] at the
/// top of a `CustomScrollView` (floating and snapping, like the Home feed).
/// [AppTopBar.new] is the fixed 53dp bar: with `ui_shell` on it cannot grow,
/// so a title block taller than the row overflows (a layout error in debug
/// and tests). Use [AppTopBar.of] wherever the text scale can exceed 1.0.
///
/// Every variant reads the `ui_shell` flag from an [OnboardingBloc], which
/// must be provided above the bar; without one the build throws.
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
    required double height,
  }) : _height = height;

  /// The look; see [AppTopBarStyle].
  final AppTopBarStyle style;
  final String? accountMonogram;

  /// The title's type role on the Dz styles, when the artboard differs from
  /// the default ([AppTextStyles.dzScreenTitle] for [AppTopBarStyle.screen],
  /// [AppTextStyles.dzTitle] for [AppTopBarStyle.back]): e.g.
  /// [AppTextStyles.dzBackTitleSettings] on Settings,
  /// [AppTextStyles.dzScreenTitleZ] on Notifications. Ignored by
  /// [AppTopBarStyle.classic].
  final TextStyle? titleStyle;

  /// The bar sized for the text scale of [context]: the row is [heightOf],
  /// so a large text scale grows the bar instead of shrinking the title.
  /// Call it in `build` (it reads `MediaQuery` and the `ui_shell` flag, so
  /// the caller rebuilds when either changes).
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
    height: heightOf(
      context,
      title: title != null,
      subtitle: subtitle != null,
      wordmark: wordmark,
      titleWidgetHeight: titleWidget == null ? null : titleWidgetHeight,
      style: style,
      titleStyle: titleStyle,
    ),
  );

  /// The row height at the text scale of [context]:
  /// `max(headerRow, textScaler.scale(line heights) + padding)`. Always
  /// [AppSize.headerRow] with `ui_shell` off (the legacy bar is fixed).
  static double heightOf(
    BuildContext context, {
    bool title = true,
    bool subtitle = false,
    bool wordmark = false,
    double? titleWidgetHeight,
    AppTopBarStyle style = AppTopBarStyle.classic,
    TextStyle? titleStyle,
  }) {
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
      return row + _dzHeaderBorder(style);
    }
    if (!isFeatureEnabled(context, kFeatureUiShell)) {
      return math.max(
        AppSize.headerRow,
        (titleWidgetHeight ?? 0).ceilToDouble(),
      );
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
  /// [AppTopBar.sliver] when it is taller than the 53dp row. Opt-in: every
  /// other bar is unchanged.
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

  /// With `ui_shell` on, draws the centred "DZEROTH" wordmark instead of the
  /// [title] (Home). The [title] stays the accessible name of the header;
  /// pass no [title] when the screen has a heading of its own, and the
  /// wordmark is then left out of the semantics tree. Ignored with
  /// `ui_shell` off.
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
  );

  @override
  Size get preferredSize => Size.fromHeight(
    _height ??
        (style == AppTopBarStyle.classic
            ? AppSize.headerRow
            : AppSize.dzHeaderRow + _dzHeaderBorder(style)),
  );

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (style != AppTopBarStyle.classic) {
      return PreferredSize(
        preferredSize: preferredSize,
        child: _DzBarFrame(
          height: preferredSize.height,
          borderWidth: _dzHeaderBorder(style),
          child: _DzBarRow(
            style: style,
            title: title,
            titleStyle: titleStyle,
            actions: actions,
            showAccountAvatar: showAccountAvatar,
            onBack: onBack,
            accountMonogram: accountMonogram,
          ),
        ),
      );
    }
    if (!isFeatureEnabled(context, kFeatureUiShell)) {
      return PreferredSize(
        preferredSize: const Size.fromHeight(AppSize.headerRow),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.surface.withValues(alpha: _legacyAlpha),
            border: Border(bottom: BorderSide(color: colors.outlineVariant)),
          ),
          child: SafeArea(
            bottom: false,
            child: SizedBox(
              height: AppSize.headerRow,
              // The legacy bar has a fixed height: at a large text scale
              // the title block scales down to fit instead of overflowing.
              child: _BarRow(
                title: title,
                subtitle: subtitle,
                actions: actions,
                showAccountAvatar: showAccountAvatar,
                centerTitle: centerTitle,
                onBack: onBack,
                titleWidget: titleWidget,
                fitText: true,
              ),
            ),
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
              redesign: true,
            ),
          ),
        ),
      ),
    );
  }
}

/// Surface alpha with `ui_shell` on, and the legacy one.
const double _alpha = 0.88;
const double _legacyAlpha = 0.92;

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
      AppTopBarStyle.screen => AppTextStyles.dzScreenTitle(theme),
      AppTopBarStyle.notifications => AppTextStyles.dzScreenTitleZ(theme),
      _ => AppTextStyles.dzTitle(theme),
    };

double _dzHeaderBorder(AppTopBarStyle style) =>
    style == AppTopBarStyle.notifications ? 0 : AppSize.dzHeaderBorder;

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
  });

  final AppTopBarStyle style;
  final TextStyle? titleStyle;
  final VoidCallback? onBack;
  final Widget? titleWidget;
  final double? titleWidgetHeight;

  final String? title;
  final String? subtitle;
  final List<Widget>? actions;
  final bool showAccountAvatar;
  final bool centerTitle;
  final bool wordmark;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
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
        shape: _dzHeaderBorder(style) == 0
            ? null
            : Border(bottom: BorderSide(color: colors.outlineVariant)),
        title: _AmbientTextScale(
          textScaler: MediaQuery.textScalerOf(context),
          // The row sits above the hairline the shape paints in the last dp.
          child: SizedBox(
            height: height,
            child: Padding(
              padding: EdgeInsets.only(bottom: _dzHeaderBorder(style)),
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
    if (isFeatureEnabled(context, kFeatureUiShell)) {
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
            redesign: true,
          ),
        ),
      );
    }
    // Legacy: a title plus a subtitle needs more than 53dp at 1.3x; a title
    // alone fits in 53dp.
    var height = subtitle == null
        ? AppSize.headerRow
        : MediaQuery.textScalerOf(context).scale(AppSize.headerRow);
    if (titleWidget != null && titleWidgetHeight != null) {
      height = math.max(height, titleWidgetHeight!.ceilToDouble());
    }
    return SliverAppBar(
      floating: true,
      snap: true,
      automaticallyImplyLeading: false,
      excludeHeaderSemantics: true,
      toolbarHeight: height < AppSize.headerRow ? AppSize.headerRow : height,
      titleSpacing: 0,
      backgroundColor: colors.surface.withValues(alpha: _legacyAlpha),
      title: _BarRow(
        title: title,
        subtitle: subtitle,
        actions: actions,
        showAccountAvatar: showAccountAvatar,
        centerTitle: centerTitle,
        onBack: onBack,
        titleWidget: titleWidget,
      ),
    );
  }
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
    this.fitText = false,
    this.wordmark = false,
    this.redesign = false,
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

  /// Legacy only: scale the title block down to the row height.
  final bool fitText;

  /// Redesign only: the wordmark instead of the title.
  final bool wordmark;

  /// `ui_shell` is on.
  final bool redesign;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final narrow = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    final scope = AppShellScope.maybeOf(context);
    final showAvatar =
        onBack == null && showAccountAvatar && narrow && scope != null;
    final showWordmark = redesign && wordmark;
    final centered = centerTitle || showWordmark;
    Widget titleBlock(double? width) {
      final block = Column(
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
      if (width == null) return block;
      return FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: SizedBox(width: width, child: block),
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
          ...?actions,
          SizedBox(width: redesign ? AppSpacing.sm : AppSpacing.xs),
        ],
      );
    }
    // Raised actions are discs: they need more air from the screen edge.
    final endGap = SizedBox(width: redesign ? AppSpacing.sm : AppSpacing.xs);
    final trailing = Row(
      mainAxisSize: MainAxisSize.min,
      children: [...?actions, endGap],
    );
    if (centered) {
      return Row(
        children: [
          Expanded(
            child: Align(alignment: Alignment.centerLeft, child: leading),
          ),
          Expanded(
            flex: 2,
            child: LayoutBuilder(
              builder: (context, constraints) => Center(
                child: titleBlock(fitText ? constraints.maxWidth : null),
              ),
            ),
          ),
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
        Expanded(
          child: fitText
              ? LayoutBuilder(
                  builder: (context, box) => titleBlock(box.maxWidth),
                )
              : titleBlock(null),
        ),
        ...?actions,
        endGap,
      ],
    );
  }
}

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
            : Border(bottom: BorderSide(color: colors.outlineVariant)),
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
  });

  final AppTopBarStyle style;
  final String? title;
  final TextStyle? titleStyle;
  final List<Widget>? actions;
  final bool showAccountAvatar;
  final VoidCallback? onBack;
  final String? accountMonogram;

  @override
  Widget build(BuildContext context) {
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

/// A trailing action of the top bar: a raised [AppIconButton] with `ui_shell`
/// on, the plain icon button of the legacy bar with it off.
///
/// It reads the flag from an [OnboardingBloc], which must be provided above
/// it; without one the build throws.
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
  Widget build(BuildContext context) {
    // Each action keeps AppSpacing.sm from the one before it, so neighbours
    // never touch (the end gap of the bar is separate).
    final Widget button = isFeatureEnabled(context, kFeatureUiShell)
        ? AppIconButton(
            icon: icon,
            tooltip: tooltip,
            onPressed: onPressed,
            raised: true,
          )
        : IconButton(tooltip: tooltip, onPressed: onPressed, icon: Icon(icon));
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: AppSpacing.sm),
      child: button,
    );
  }
}

/// The 36dp avatar in a 48dp tap target; opens the drawer. Public so other
/// header rows (the Explore search row) can lead with it on narrow layouts;
/// it needs an [AppShellScope] above it (so it exists with `ui_shell` only).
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
