import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/widgets/shell/shell_fab.dart';
import '../../../../shared/widgets/post/card/post_list_skeleton.dart';
import '../../../../shared/widgets/primitives/layout/nested_refresh.dart';
import '../../../../shared/widgets/primitives/layout/nested_tab_page.dart';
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
        // Kept in build on purpose: the TabBar and TabBarView built below
        // need a controller whose length matches these tabs in this same
        // frame; a listener would run after a build with the old length.
        _syncController(state);
        final controller = _controller!;
        _visited
          ..removeWhere(
            (key) =>
                key != kFollowingTabKey && !state.tabs.any((t) => t.key == key),
          )
          ..add(state.selectedKey);
        final selected = state.selectedKey;
        final tabBar = HomeTabBar(controller: controller);
        return ShellFab(
          action: null,
          child: NestedRefresh(
            child: NestedScrollView(
              key: const PageStorageKey<String>('home-nested-scroll'),
              floatHeaderSlivers: true,
              headerSliverBuilder: (context, _) {
                final slivers = HomeTopBar.slivers(
                  context,
                  phoneTitle: 'Posts',
                  pinned: true,
                  tabBar: tabBar,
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
                  NestedTabPage(
                    key: const ValueKey(kFollowingTabKey),
                    tabs: controller,
                    index: 0,
                    child: widget.following(
                      context,
                      tabBar,
                      selected == kFollowingTabKey,
                    ),
                  ),
                  for (final (i, tab) in state.tabs.indexed)
                    NestedTabPage(
                      key: ValueKey(tab.key),
                      tabs: controller,
                      index: i + 1,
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
