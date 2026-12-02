part of 'profile_screen.dart';

/// Owns the gesture-driven controller while the parent retains per-feed cubits.
/// Capability changes replace this widget by its stable tab-id key, keeping the
/// controller length aligned with the tabs the server currently supports.
class _ProfileTabPager extends StatefulWidget {
  const _ProfileTabPager({
    super.key,
    required this.specs,
    required this.selectedId,
    required this.outer,
    required this.header,
    required this.onChanged,
    required this.hasOpened,
    required this.bodyBuilder,
    this.onRefresh,
  });

  final List<_ProfileTabSpec> specs;
  final String selectedId;
  final ScrollController outer;
  final Widget header;
  final ValueChanged<String> onChanged;
  final bool Function(String id) hasOpened;
  final Widget Function(BuildContext context, _ProfileTabSpec tab) bodyBuilder;
  final Future<void> Function()? onRefresh;

  @override
  State<_ProfileTabPager> createState() => _ProfileTabPagerState();
}

class _ProfileTabPagerState extends State<_ProfileTabPager>
    with SingleTickerProviderStateMixin {
  late final TabController _controller;
  final Map<String, GlobalKey> _tabKeys = {};

  @override
  void initState() {
    super.initState();
    _controller = TabController(
      length: widget.specs.length,
      initialIndex: math.max(
        0,
        widget.specs.indexWhere((tab) => tab.id == widget.selectedId),
      ),
      vsync: this,
    )..addListener(_selectionChanged);
  }

  void _selectionChanged() {
    final id = widget.specs[_controller.index].id;
    if (id == widget.selectedId) return;
    widget.onChanged(id);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final tabContext = _tabKeys[id]?.currentContext;
      final render = tabContext?.findRenderObject();
      if (tabContext == null || render == null) return;
      // The phone bar has equal tabs and no scroller: nothing to reveal.
      Scrollable.maybeOf(
        tabContext,
        axis: Axis.horizontal,
      )?.position.ensureVisible(
        render,
        alignment: 0.5,
        duration: MediaQuery.disableAnimationsOf(tabContext)
            ? Duration.zero
            : kThemeAnimationDuration,
      );
    });
  }

  /// A tab selected from outside the bar (band B's media strip, "See all";
  /// T8c): the controller follows. A selection made in the bar already
  /// matches, so this does nothing for it.
  @override
  void didUpdateWidget(_ProfileTabPager oldWidget) {
    super.didUpdateWidget(oldWidget);
    final index = widget.specs.indexWhere((tab) => tab.id == widget.selectedId);
    if (index < 0 || index == _controller.index) return;
    _controller.animateTo(
      index,
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : null,
    );
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_selectionChanged)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tabs = [
      for (final tab in widget.specs)
        AppTab(
          label: tab.label,
          key: _tabKeys.putIfAbsent(tab.id, GlobalKey.new),
        ),
    ];
    final width = MediaQuery.sizeOf(context).width;
    // Phone (window < 600): the design's Profile bar, equal tabs with the
    // fixed teal underline that follows the swipe. At a large text scale the
    // labels no longer fit their share: the scrolling bar takes over, so none
    // is cut.
    final phoneBar =
        width < AppBreakpoints.mobile &&
        tabsSpread(context, tabs, width - 2 * AppSpacing.sm);
    return _scaffold(context, tabs, phoneBar);
  }

  Widget _scaffold(
    BuildContext context,
    List<AppTab> tabs,
    bool phoneBar,
  ) => _ProfileScrollScaffold(
    outer: widget.outer,
    header: widget.header,
    onRefresh: widget.onRefresh,
    tabBar: AppTabBar(
      equalWidth: false,
      style: phoneBar ? AppTabBarStyle.dzProfile : AppTabBarStyle.classic,
      controller: _controller,
      semanticLabel: 'Profile timelines',
      selectedIndex: _controller.index,
      onChanged: (index) => _controller.animateTo(
        index,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : null,
      ),
      tabs: tabs,
    ),
    body: TabBarView(
      controller: _controller,
      children: [
        for (final tab in widget.specs)
          Builder(
            key: ValueKey(tab.id),
            builder: (context) {
              // A swipe may expose a neighbor before selection settles. Show
              // a loading affordance without prefetching a feed nobody opens.
              if (tab.id != widget.selectedId && !widget.hasOpened(tab.id)) {
                return const PostListSkeleton(rows: 4);
              }
              return widget.bodyBuilder(context, tab);
            },
          ),
      ],
    ),
  );
}

/// The profile's scroll structure, independent of what the tabs show: a
/// `NestedScrollView` whose outer slivers are the header and the tab bar
/// pinned under the app bar, and whose body is the selected tab's scroll view
/// (which must start with a `SliverOverlapInjector`). Wide screens centre the
/// header and tab bar in the same column the feed uses.
///
/// [onRefresh] (the selected tab's refresh) wraps the whole view: a body's own
/// indicator never sees the overscroll of a nested scroll (checked in
/// Flutter 3.47), the wrapper does. Null = no pull-to-refresh (nothing to
/// refresh).
class _ProfileScrollScaffold extends StatelessWidget {
  const _ProfileScrollScaffold({
    required this.outer,
    required this.header,
    required this.tabBar,
    required this.body,
    this.onRefresh,
  });

  final ScrollController outer;
  final Widget header;

  /// Null = no tab bar (a protected account's posts, one view for all tabs).
  final Widget? tabBar;
  final Widget body;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final background = Theme.of(context).scaffoldBackgroundColor;
    final barBottom = _ProfileChrome.of(context).barBottom;
    return LayoutBuilder(
      builder: (context, constraints) {
        final inset = ShellGeometry.readableInset(
          context,
          constraints.maxWidth,
        );
        Widget centred(Widget sliver) => SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: inset),
          sliver: sliver,
        );
        final view = NestedScrollView(
          controller: outer,
          physics: const AlwaysScrollableScrollPhysics(),
          headerSliverBuilder: (context, innerBoxIsScrolled) => [
            // The hero's rounded bottom is its own edge: no hairline under it.
            // With tabs, the bar's height of its bottom is laid out under the
            // pinned strip below, so the tabs pin under the app bar and sit
            // right under the hero at the top.
            centred(
              tabBar == null
                  ? SliverToBoxAdapter(child: header)
                  : _SliverUnderlap(underlap: barBottom, child: header),
            ),
            if (tabBar != null)
              SliverOverlapAbsorber(
                handle: NestedScrollView.sliverOverlapAbsorberHandleFor(
                  context,
                ),
                sliver: centred(
                  PinnedHeaderSliver(
                    // The tabs sit in the reading column; on the tablet
                    // layout their hairline spans the pane.
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Clear: the app bar's place (over the hero's
                        // bottom edge until the hero has scrolled away).
                        SizedBox(height: barBottom),
                        ColoredBox(
                          color: background,
                          child: AppMainColumnBleed(
                            bleed: inset,
                            child: tabBar!,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
          body: body,
        );
        final refresh = onRefresh;
        return refresh == null
            ? view
            : RefreshIndicator(
                onRefresh: refresh,
                // The pager adds one viewport between the nested scroll and
                // its vertical feed. Ignore deeper post content and all
                // horizontal notifications when starting a refresh.
                notificationPredicate: (notification) =>
                    notification.depth <= (body is TabBarView ? 2 : 1) &&
                    notification.metrics.axis == Axis.vertical,
                child: view,
              );
      },
    );
  }
}

/// "You blocked @x - Show posts": the posts stay unrequested until the user
/// asks.
class _BlockedPostsBanner extends StatelessWidget {
  const _BlockedPostsBanner({required this.handle, required this.onShow});

  final String handle;
  final VoidCallback onShow;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'You blocked @$handle \u00B7',
              style: theme.textTheme.bodyMedium,
            ),
          ),
          TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(0, AppSpacing.minTapTarget),
            ),
            onPressed: onShow,
            child: const Text('Show posts'),
          ),
        ],
      ),
    );
  }
}

/// The session's engagement overlay, or null when no session is above (a
/// profile shown outside the app, as in some tests): then an undone repost is
/// only dropped by the next refresh, as before then.
EngagementCubit? _engagementOrNull(BuildContext context) {
  try {
    return context.read<EngagementCubit>();
  } on ProviderNotFoundException {
    return null;
  }
}

/// A box sliver whose last [underlap] dp are laid out under the next sliver:
/// the next one starts [underlap] early, over the box's bottom. The hero uses
/// it so the pinned tab bar's clear strip (the app bar's place) lies over the
/// hero's bottom edge while the hero is on screen.
class _SliverUnderlap extends SingleChildRenderObjectWidget {
  const _SliverUnderlap({required this.underlap, super.child});

  final double underlap;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderSliverUnderlap(underlap);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderSliverUnderlap renderObject,
  ) => renderObject.underlap = underlap;
}

class _RenderSliverUnderlap extends RenderSliverToBoxAdapter {
  _RenderSliverUnderlap(this._underlap);

  double _underlap;

  set underlap(double value) {
    if (value == _underlap) return;
    _underlap = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      geometry = SliverGeometry.zero;
      return;
    }
    final constraints = this.constraints;
    child.layout(constraints.asBoxConstraints(), parentUsesSize: true);
    final extent = child.size.height;
    final laidOut = math.max(0.0, extent - _underlap);
    // Paint extent = layout extent, so the next sliver sees no overlap and
    // starts at the laid-out end (a pinned header would otherwise be pushed
    // below the overlapped part). The box still paints in full while its
    // laid-out part is on screen, and takes touches over its whole height.
    final painted = calculatePaintOffset(constraints, from: 0, to: laidOut);
    geometry = SliverGeometry(
      scrollExtent: laidOut,
      paintExtent: painted,
      layoutExtent: painted,
      cacheExtent: calculateCacheOffset(constraints, from: 0, to: extent),
      maxPaintExtent: extent,
      hitTestExtent: calculatePaintOffset(constraints, from: 0, to: extent),
      hasVisualOverflow: true,
    );
    setChildParentData(child, constraints, geometry!);
  }
}
