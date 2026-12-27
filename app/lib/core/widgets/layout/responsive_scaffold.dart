import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';

import '../../../shared/widgets/primitives/buttons/app_fab.dart';
import '../../theme/app_theme.dart';
import 'app_focus_reveal.dart';
import '../shell/app_bottom_bar.dart';
import '../shell/app_nav_rail.dart';
import '../shell/app_shell_scope.dart';
import '../shell/shell_fab.dart';
import '../shell/shell_geometry.dart';
import 'tablet_snack_bars.dart';

export '../shell/app_nav_destination.dart';

/// Adaptive shell used by every top-level, authenticated screen:
///
/// - `< 600dp` (phone): the [AppFloatingBottomBar] floating over the
///   body as a pill, the avatar [drawer]
///   (opened from the screen's top bar through an [AppShellScope]) and the
///   page's floating button ([fab]), which drops to the corner while the bar
///   is scrolled away.
/// - `600-1199dp` (tablet): the [AppNavRail] pinned to the leading edge and the [body] filling the rest
///   of the width as one pane, with no outer `SafeArea`: the rail pads itself
///   by the leading, top and bottom insets; the pane ends at the trailing
///   inset (a strip in the page colour fills it) and gets the top and bottom
///   ones (its header pads by the top inset, its scrollables by the bottom
///   one). The pane is exactly the content of its [ShellGeometry].
///   The body keeps the whole content, or from 1024dp shares it with the
///   [sideColumn] when [sideColumnOnTablet]. From 840dp a [masterPane]
///   (list-detail: Settings, Plans) comes before the body instead, as the
///   list pane of `ShellGeometry.listPaneWidthFor` and a 1dp hairline; the
///   body is then the detail.
/// - `>= 1200dp` (desktop/web): the extended [AppNavRail], the 600dp content
///   column between two hairlines, and the 350dp [sideColumn] when a screen
///   provides one. The cluster is centred.
///
/// Settings and Sign out live in the drawer and in the account's menu; see
/// [AppNavGroup] for where a destination stands.
class ResponsiveScaffold extends StatefulWidget {
  const ResponsiveScaffold({
    super.key,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.destinations,
    required this.body,
    this.sideColumn,
    this.sideColumnOnTablet = false,
    this.create,
    this.fab,
    this.extendBodyUnderStatusBar = false,
    this.drawer,
    this.accountChipBuilder,
    this.masterPane,
    this.masterPaneWidth = AppSize.listPane,
    this.sideBesideMaster = false,
    this.widePage = false,
    this.showBottomBar = true,
    this.hideBottomBarOnScroll = true,
    this.moreHasOwnRows = true,
    this.onMoreFolded,
  });

  /// Tablet layout only: whether the More destination (the one with
  /// `onActivate`) has rows of its own. See [AppNavRail.moreHasOwnRows].
  final bool moreHasOwnRows;

  /// Tablet layout only: opens More with the destinations of
  /// `AppNavGroup.more`. See [AppNavRail.onMoreFolded].
  final void Function(BuildContext anchor, List<int> folded)? onMoreFolded;

  /// The selected destination, or null when none is (Settings).
  final int? selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final List<AppNavDestination> destinations;
  final Widget body;

  /// The boxes beside the page (cards: your next plans, trends) at desktop
  /// widths, and with [sideColumnOnTablet] on a tablet wide enough for both
  /// ([ShellGeometry.tabletFeedWidthFor]).
  final Widget? sideColumn;
  final bool sideColumnOnTablet;

  /// The rail's button on wide layouts: New post, or New plan on the plans'
  /// pages; null hides it.
  final ShellFabAction? create;

  /// The narrow layout's floating button: the current page's action (New
  /// post, New plan, New message...); null shows none. Wide layouts have
  /// [create] instead.
  final ShellFabAction? fab;

  /// The narrow layouts leave the top inset to the page: the body goes under
  /// the status bar (no top `SafeArea`), and the page pads itself. Only for
  /// a page that draws its own cover under the status bar (a community's
  /// page); every other page keeps the inset taken here. Ignored from 600dp.
  final bool extendBodyUnderStatusBar;

  /// The avatar drawer of the narrow layout.
  final Widget? drawer;

  /// Builds the account chip of the rail (`extended`: with the name block).
  final Widget Function(bool extended)? accountChipBuilder;

  /// A list pane between the rail and the [body] (master-detail: Settings,
  /// Messages).
  /// Shown at desktop widths, where it takes the place of the [sideColumn]
  /// (unless [sideBesideMaster]), and on the tablet layout from 840dp
  /// (band B), where it takes the place of the context pane. Ignored on
  /// phones and in band A.
  final Widget? masterPane;

  /// How wide the [masterPane] is; at most, on a tablet.
  final double masterPaneWidth;

  /// On the desktop, keep the [sideColumn] beside the [masterPane] when the
  /// window fits both ([ShellGeometry.desktopFourColumnsMin]): Messages,
  /// whose thread lends the peer's boxes to the column.
  final bool sideBesideMaster;

  /// On the desktop, the page takes the side column's room as well
  /// ([AppSize.widePage]): it has a column of its own (Plans).
  final bool widePage;

  final bool showBottomBar;
  final bool hideBottomBarOnScroll;

  @override
  State<ResponsiveScaffold> createState() => _ResponsiveScaffoldState();
}

class _ResponsiveScaffoldState extends State<ResponsiveScaffold> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  bool _showMobileNavigation = true;

  @override
  void didUpdateWidget(covariant ResponsiveScaffold oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A bar hidden by scrolling should not stay hidden after the user changes
    // to another top-level destination.
    if (oldWidget.selectedIndex != widget.selectedIndex ||
        oldWidget.showBottomBar != widget.showBottomBar ||
        oldWidget.hideBottomBarOnScroll != widget.hideBottomBarOnScroll) {
      _showMobileNavigation = true;
    }
  }

  bool _onScrollNotification(ScrollNotification notification) {
    if (!widget.hideBottomBarOnScroll ||
        MediaQuery.sizeOf(context).width >= AppBreakpoints.mobile ||
        notification.metrics.axis != Axis.vertical ||
        notification is! UserScrollNotification) {
      return false;
    }
    final show = switch (notification.direction) {
      ScrollDirection.forward => true,
      ScrollDirection.reverse => false,
      ScrollDirection.idle => _showMobileNavigation,
    };
    _showBar(show);
    return false;
  }

  void _showBar(bool show) {
    if (show != _showMobileNavigation) {
      setState(() => _showMobileNavigation = show);
    }
  }

  /// Tab moved to a control of the page that ends under the raised button
  /// [fab]: bar and button leave, as when the page is scrolled on.
  bool _onFocusInPage(FocusRevealed focus, Rect? fab) {
    final under = fab?.intersect(focus.rect);
    final hides =
        under != null &&
        !under.isEmpty &&
        // Not for a row that only passes below it.
        under.width * under.height > focus.rect.width * focus.rect.height / 4;
    _showBar(!hides);
    return true;
  }

  /// Preserves [widget.body]'s Element subtree across 600dp / 1200dp
  /// breakpoint crossings so resizing the window never unmounts the active
  /// screen or resets its scroll position and local state.
  final _bodyKey = GlobalKey(debugLabel: 'responsive-scaffold-body');

  Widget get _keyedBody => KeyedSubtree(key: _bodyKey, child: widget.body);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        if (width < AppBreakpoints.mobile) return _narrow(context);
        final isDesktop = width >= AppBreakpoints.desktop;
        if (!isDesktop) return _tablet(context, constraints.biggest);
        return _wide(context);
      },
    );
  }

  /// The tablet shell (600-1199dp): the pinned rail,
  /// then the body as one pane over the rest of the width.
  Widget _tablet(BuildContext context, Size window) {
    final padding = MediaQuery.paddingOf(context);
    final direction = Directionality.of(context);
    final geometry = ShellGeometry.contentRectFor(
      window,
      padding,
      ShellLayout.tablet,
      textDirection: direction,
    );
    final ltr = direction == TextDirection.ltr;
    final trailing = ltr ? padding.right : padding.left;
    final baseTheme = Theme.of(context);
    // This is the root Scaffold of the shell's routes, so it shows their
    // snack bars: centred over the pane area, not the rail.
    // Restoring [baseTheme] inside Scaffold.body prevents resize-driven
    // snackBarTheme.insetPadding updates from invalidating Theme.of(context)
    // dependents in the active screen.
    return TabletSnackBarTheme(
      content: geometry.content,
      child: _tabletScaffold(context, geometry, trailing, baseTheme),
    );
  }

  Widget _tabletScaffold(
    BuildContext context,
    ShellGeometryData geometry,
    double trailing,
    ThemeData baseTheme,
  ) {
    final bandB = geometry.band == ShellBand.expanded;
    // Band B list-detail (Settings, Messages): the list pane before the body,
    // which is then the detail.
    final master = bandB ? widget.masterPane : null;
    final feed =
        master == null && widget.sideColumn != null && widget.sideColumnOnTablet
        ? ShellGeometry.tabletFeedWidthFor(geometry.content.width)
        : null;
    final line = BorderSide(color: context.appColors.hairline);
    return Scaffold(
      body: Theme(
        data: baseTheme,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              key: const ValueKey('tablet-rail'),
              width: geometry.railWidth,
              // Focus order: the rail, then the pane.
              child: FocusTraversalGroup(
                child: AppNavRail(
                  destinations: widget.destinations,
                  selectedIndex: widget.selectedIndex,
                  onDestinationSelected: widget.onDestinationSelected,
                  create: widget.create,
                  account: widget.accountChipBuilder?.call(false),
                  moreHasOwnRows: widget.moreHasOwnRows,
                  onMoreFolded: widget.onMoreFolded,
                ),
              ),
            ),
            // Focus order: the rail, the list pane, then the detail.
            if (master != null)
              SizedBox(
                key: const ValueKey('tablet-list-pane'),
                width:
                    ShellGeometry.listPaneWidthFor(
                      geometry.content.width,
                      pane: widget.masterPaneWidth,
                    ) +
                    1,
                child: Container(
                  decoration: BoxDecoration(
                    border: BorderDirectional(end: line),
                  ),
                  child: MediaQuery.removePadding(
                    context: context,
                    removeLeft: true,
                    removeRight: true,
                    child: FocusTraversalGroup(child: master),
                  ),
                ),
              ),
            Expanded(
              // Keyed: the list pane appearing before it at 840dp must not
              // remount the page (the shell navigator and its pages' state).
              key: const ValueKey('tablet-primary'),
              // The rail took the leading inset and the strip below takes the
              // trailing one (a `ListView` pads only along its scroll axis, so
              // the pane must stop there itself): the pane is
              // `geometry.content` and keeps the top and bottom insets.
              child: MediaQuery.removePadding(
                context: context,
                removeLeft: true,
                removeRight: true,
                child: ShellGeometry(
                  data: geometry,
                  child: FocusTraversalGroup(child: _keyedBody),
                ),
              ),
            ),
            if (feed != null)
              Container(
                key: const ValueKey('tablet-side-column'),
                // The line before it stands in the page's own room.
                width: geometry.content.width - feed + 1,
                alignment: AlignmentDirectional.topStart,
                decoration: BoxDecoration(
                  border: BorderDirectional(start: line),
                ),
                padding: const EdgeInsetsDirectional.only(
                  start: 20,
                  end: AppSpacing.lg,
                ),
                child: SafeArea(
                  left: false,
                  right: false,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: AppSize.sideColumn,
                    ),
                    child: FocusTraversalGroup(child: widget.sideColumn!),
                  ),
                ),
              ),
            // The trailing inset (a landscape notch), in the page colour.
            SizedBox(
              width: trailing,
              child: ColoredBox(
                key: const ValueKey('tablet-trailing-inset'),
                color: Theme.of(context).scaffoldBackgroundColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _narrow(BuildContext context) {
    // The bar leaves out the rail-only destinations; indexes are translated
    // both ways (the selection of a rail-only one is "none").
    final primary = <int>[
      for (var i = 0; i < widget.destinations.length; i++)
        if (widget.destinations[i].group == AppNavGroup.bar) i,
    ];
    final bar = <int>[
      for (final i in primary)
        if (!widget.destinations[i].barLast) i,
      for (final i in primary)
        if (widget.destinations[i].barLast) i,
    ];
    final selected = widget.selectedIndex == null
        ? -1
        : bar.indexOf(widget.selectedIndex!);
    return _withShellScope(_narrowFloating(context, bar, selected));
  }

  Widget _withShellScope(Widget scaffold) {
    if (widget.drawer == null) return scaffold;
    return AppShellScope(
      openDrawer: () => _scaffoldKey.currentState?.openDrawer(),
      child: scaffold,
    );
  }

  /// The phone chrome: the bar floats over the body, so the body
  /// extends behind it and gets the bar's height as bottom padding (in
  /// `padding` and `viewPadding`, so scrollables, safe areas and the compose
  /// buttons of nested scaffolds all end above the pill). The padding stays
  /// while the bar is scrolled away, so the page does not jump.
  Widget _narrowFloating(BuildContext context, List<int> bar, int selected) {
    final padding = MediaQuery.paddingOf(context);
    // An open keyboard takes the bar away: it would float over the field.
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final hidden = !widget.showBottomBar || !_showMobileNavigation;
    final movement = AppMotion.of(context).movement;
    const duration = Duration(milliseconds: 180);
    final reserved = padding.bottom + AppFloatingBottomBar.reservedHeight;
    final fabRight = AppSpacing.md + padding.right;
    final fabRaised = reserved + AppSize.floatingFabGap;
    final fabDropped = padding.bottom + AppSpacing.md;
    final window = MediaQuery.sizeOf(context);
    final raised = widget.fab == null || !widget.showBottomBar
        ? null
        : Rect.fromLTWH(
            window.width - fabRight - AppSize.fab,
            window.height - fabRaised - AppSize.fab,
            AppSize.fab,
            AppSize.fab,
          );
    final page = SafeArea(
      top: !widget.extendBodyUnderStatusBar,
      bottom: false,
      child: NotificationListener<Notification>(
        onNotification: (notification) => switch (notification) {
          ScrollNotification() => _onScrollNotification(notification),
          FocusRevealed() => _onFocusInPage(notification, raised),
          _ => false,
        },
        // The same wrapper with or without the bar, so the page keeps its
        // state (and its focused field) when the keyboard opens.
        child: Builder(
          builder: (context) {
            // Below the SafeArea: only the bottom edge changes.
            final inner = MediaQuery.of(context);
            if (keyboardOpen || !widget.showBottomBar) {
              return MediaQuery(data: inner, child: _keyedBody);
            }
            return MediaQuery(
              data: inner.copyWith(
                padding: inner.padding.copyWith(bottom: reserved),
                viewPadding: inner.viewPadding.copyWith(bottom: reserved),
              ),
              child: _keyedBody,
            );
          },
        ),
      ),
    );
    // The bar and the button are children of the body, not the Scaffold's
    // own slots: the Scaffold paints snack bars above its body but under
    // those slots, and lifts them above both. Here a snack bar sits at the
    // bottom edge, over the bar and the button.
    final scaffold = Scaffold(
      key: _scaffoldKey,
      drawer: widget.drawer,
      // Tab got to the bar or the button: they show.
      body: NotificationListener<FocusRevealed>(
        onNotification: (_) {
          _showBar(true);
          return true;
        },
        child: Stack(
          children: [
            Positioned.fill(child: page),
            if (!keyboardOpen && widget.showBottomBar)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: IgnorePointer(
                  ignoring: hidden,
                  child: ExcludeSemantics(
                    excluding: hidden,
                    child: AnimatedSlide(
                      // Reduced motion: fade only.
                      offset: hidden && movement
                          ? const Offset(0, 1)
                          : Offset.zero,
                      duration: duration,
                      curve: Curves.easeOutCubic,
                      child: AnimatedOpacity(
                        opacity: hidden ? 0 : 1,
                        duration: duration,
                        curve: Curves.easeOutCubic,
                        child: AppFloatingBottomBar(
                          destinations: [
                            for (final i in bar) widget.destinations[i],
                          ],
                          selectedIndex: selected < 0 ? null : selected,
                          onSelected: (index) =>
                              widget.onDestinationSelected(bar[index]),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (widget.fab != null)
              // While the bar is scrolled away the button drops by the bar's
              // height into the corner, and rises with it again. It moves by
              // layout (not a Transform), so a tap at either spot hits it.
              AnimatedPositioned(
                duration: movement ? duration : Duration.zero,
                curve: Curves.easeOutCubic,
                right: fabRight,
                bottom: keyboardOpen
                    ? AppSpacing.md
                    : (hidden ? fabDropped : fabRaised),
                child: AppFab(
                  tooltip: widget.fab!.tooltip,
                  icon: widget.fab!.icon,
                  onPressed: widget.fab!.onPressed,
                ),
              ),
          ],
        ),
      ),
    );
    // The bottom safe area stays clear of the snack bar at the edge.
    final theme = Theme.of(context);
    final snack = theme.snackBarTheme;
    final inset =
        snack.insetPadding ?? const EdgeInsets.fromLTRB(15, 5, 15, 10);
    return Theme(
      data: theme.copyWith(
        snackBarTheme: snack.copyWith(
          insetPadding: inset.copyWith(bottom: inset.bottom + padding.bottom),
        ),
      ),
      child: scaffold,
    );
  }

  /// The desktop layout (>= 1200 dp, D1). Snack bars centre on
  /// the feed column, and Tab moves through the rail, the master pane, the
  /// column and the side column in turn.
  Widget _wide(BuildContext context) {
    final baseTheme = Theme.of(context);
    final line = BorderSide(color: context.appColors.hairline);
    final master = widget.masterPane;
    final wide = widget.widePage && master == null;
    final side =
        !wide && master == null ||
            (widget.sideBesideMaster &&
                MediaQuery.sizeOf(context).width >=
                    ShellGeometry.desktopFourColumnsMin)
        ? widget.sideColumn
        : null;
    Widget group(Widget child) => FocusTraversalGroup(child: child);
    final scaffold = Scaffold(
      body: Theme(
        data: baseTheme,
        child: SafeArea(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                key: const ValueKey('desktop-rail'),
                padding: const EdgeInsetsDirectional.only(
                  end: AppSize.railExtendedGap,
                ),
                child: SizedBox(
                  width: AppSize.railExtended,
                  child: group(
                    AppNavRail(
                      extended: true,
                      destinations: widget.destinations,
                      selectedIndex: widget.selectedIndex,
                      onDestinationSelected: widget.onDestinationSelected,
                      create: widget.create,
                      account: widget.accountChipBuilder?.call(true),
                      moreHasOwnRows: widget.moreHasOwnRows,
                    ),
                  ),
                ),
              ),
              if (master != null)
                SizedBox(
                  key: const ValueKey('desktop-master-pane'),
                  width: widget.masterPaneWidth,
                  child: Container(
                    decoration: BoxDecoration(
                      border: BorderDirectional(start: line),
                    ),
                    child: group(master),
                  ),
                ),
              // The page: at most 600dp between two hairlines, beside a
              // master pane what that leaves of 974dp; a wide page all of it,
              // with no lines.
              // Keyed so inserting or removing `master` before it never
              // unmounts `widget.body` or reparents the shell navigator.
              Flexible(
                key: const ValueKey('desktop-primary'),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: wide
                        ? AppSize.widePage
                        : master != null
                        ? AppSize.widePage - widget.masterPaneWidth
                        : AppSize.contentMax,
                  ),
                  child: Container(
                    decoration: wide
                        ? const BoxDecoration()
                        : BoxDecoration(
                            border: Border.symmetric(vertical: line),
                          ),
                    child: group(_keyedBody),
                  ),
                ),
              ),
              if (side != null)
                Padding(
                  key: const ValueKey('desktop-side-column'),
                  padding: const EdgeInsetsDirectional.only(
                    start: AppSpacing.lg,
                  ),
                  child: SizedBox(
                    width: AppSize.sideColumn,
                    child: group(side),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    return TabletSnackBarTheme(
      content: ShellGeometry.desktopColumnFor(
        MediaQuery.sizeOf(context),
        MediaQuery.paddingOf(context),
        master: master == null ? null : widget.masterPaneWidth,
        side: side != null,
        sideBesideMaster: master != null && side != null,
        wide: wide,
        textDirection: Directionality.of(context),
      ),
      child: scaffold,
    );
  }
}
