import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/shell_fab.dart';
import '../../../../shared/widgets/post/post_list_skeleton.dart';
import '../../../../shared/widgets/primitives/nested_refresh.dart';
import '../../../lists/domain/home_tab_entry.dart';
import '../../../lists/presentation/bloc/home_tabs_cubit.dart';
import '../../../lists/presentation/bloc/home_tabs_state.dart';
import 'home_list_tab.dart';
import 'home_tab_bar.dart';
import 'home_top_bar.dart';

/// The body of Home with pinned timelines: Following, then one
/// [HomeListTab] per pinned tab, all fed by the [HomeTabsCubit] above.
///
/// Uses a [NestedScrollView] with [HomeTopBar] + [HomeTabBar] in the header
/// and a [TabBarView] in the body so users can swipe horizontally between
/// Home tabs while the teal active indicator animates in sync. Pulling down
/// refreshes the tab on screen ([NestedRefresh]: a tab's own indicator never
/// sees the nested scroll's overscroll).
class HomeTabsView extends StatefulWidget {
  const HomeTabsView({super.key, required this.following});

  final Widget Function(BuildContext context, Widget tabBar, bool active)
  following;

  @override
  State<HomeTabsView> createState() => _HomeTabsViewState();
}

class _HomeTabsViewState extends State<HomeTabsView>
    with TickerProviderStateMixin {
  final Set<String> _visited = {kFollowingTabKey};
  TabController? _controller;
  List<String> _tabKeys = const [kFollowingTabKey];

  void _syncController(HomeTabsState state) {
    final keys = <String>[
      kFollowingTabKey,
      for (final tab in state.tabs) tab.key,
    ];
    final same =
        _controller != null &&
        _tabKeys.length == keys.length &&
        [for (var i = 0; i < keys.length; i++) _tabKeys[i] == keys[i]]
            .every((e) => e);
    if (!same) {
      _tabKeys = keys;
      final initial = state.selectedIndex.clamp(0, keys.length - 1);
      _controller
        ?..removeListener(_onControllerChanged)
        ..dispose();
      _controller = TabController(
        length: keys.length,
        vsync: this,
        initialIndex: initial,
      )..addListener(_onControllerChanged);
      return;
    }
    final target = state.selectedIndex.clamp(0, keys.length - 1);
    if (_controller != null &&
        !_controller!.indexIsChanging &&
        _controller!.index != target) {
      _controller!.animateTo(
        target,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : null,
      );
    }
  }

  void _onControllerChanged() {
    final controller = _controller;
    if (controller == null || controller.indexIsChanging) return;
    final index = controller.index;
    if (index < 0 || index >= _tabKeys.length) return;
    final key = _tabKeys[index];
    final cubit = context.read<HomeTabsCubit>();
    if (cubit.state.selectedKey != key) {
      cubit.select(key);
    }
  }

  @override
  void dispose() {
    _controller
      ?..removeListener(_onControllerChanged)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<HomeTabsCubit, HomeTabsState>(
      builder: (context, state) {
        _syncController(state);
        final controller = _controller!;
        _visited
          ..removeWhere(
            (key) =>
                key != kFollowingTabKey && !state.tabs.any((t) => t.key == key),
          )
          ..add(state.selectedKey);
        final selected = state.selectedKey;
        final communitySelected = state.tabs.any(
          (tab) => tab.key == selected && tab.kind == HomeTabKind.community,
        );
        final communityArtboard =
            communitySelected &&
            MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
        final tabBar = HomeTabBar(
          community: communityArtboard,
          controller: controller,
        );
        return ShellFab(
          action: null,
          suppressFallback: communityArtboard,
          child: NestedRefresh(
            child: NestedScrollView(
              floatHeaderSlivers: true,
              headerSliverBuilder: (context, _) {
                final slivers = HomeTopBar.slivers(
                  context,
                  phoneTitle: communitySelected ? 'Home' : 'Posts',
                  pinned: true,
                  tabBar: tabBar,
                  community: communityArtboard,
                );
                return [
                  if (slivers.length > 1)
                    ...slivers.sublist(0, slivers.length - 1),
                  SliverOverlapAbsorber(
                    handle: NestedScrollView.sliverOverlapAbsorberHandleFor(
                      context,
                    ),
                    sliver: slivers.last,
                  ),
                ];
              },
              body: TabBarView(
                controller: controller,
                children: [
                  _KeepAliveTab(
                    key: const ValueKey(kFollowingTabKey),
                    active: selected == kFollowingTabKey,
                    child: widget.following(
                      context,
                      tabBar,
                      selected == kFollowingTabKey,
                    ),
                  ),
                  for (final tab in state.tabs)
                    _KeepAliveTab(
                      key: ValueKey(tab.key),
                      active: tab.key == selected,
                      child: _visited.contains(tab.key)
                          ? HomeListTab(
                              tab: tab,
                              active: tab.key == selected,
                              includeTopBar: false,
                            )
                          : const PostListSkeleton(rows: 4),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// A tab of the pager, kept alive (rows, cubit, scroll offset) while another
/// tab is shown.
///
/// Only the [active] tab scrolls on the nested view's inner controller: the
/// coordinator of a `NestedScrollView` moves every position attached to it,
/// so a hidden tab left attached would scroll along with the visible one. A
/// hidden tab's list keeps its offset on a controller of its own (the
/// position carries its pixels over when it changes controller).
class _KeepAliveTab extends StatefulWidget {
  const _KeepAliveTab({super.key, required this.active, required this.child});

  final bool active;
  final Widget child;

  @override
  State<_KeepAliveTab> createState() => _KeepAliveTabState();
}

class _KeepAliveTabState extends State<_KeepAliveTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final inner = widget.active
        ? PrimaryScrollController.maybeOf(context)
        : null;
    // The same widget type either way, so the tab is never rebuilt from
    // scratch when it is shown or hidden.
    return inner == null
        ? PrimaryScrollController.none(child: widget.child)
        : PrimaryScrollController(
            controller: inner,
            automaticallyInheritForPlatforms: TargetPlatform.values.toSet(),
            child: widget.child,
          );
  }
}
