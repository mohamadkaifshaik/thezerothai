import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../shared/widgets/primitives/layout/app_tab_bar.dart';
import '../../../lists/presentation/bloc/home_tabs_cubit.dart';
import '../../../lists/presentation/bloc/home_tabs_state.dart';

/// The Home tab bar with pinned timelines: Following first, then the
/// pinned tabs in order. (Manage pinned opens from the Feed top bar:
/// `PinnedTimelinesButton`.) A thin
/// BLoC binding of [AppTabBar] (content-sized, scrolls when it overflows);
/// it reads the [HomeTabsCubit] above it and selects by tab key.
class HomeTabBar extends StatelessWidget {
  const HomeTabBar({super.key, this.community = false, this.controller});

  final bool community;
  final TabController? controller;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<HomeTabsCubit, HomeTabsState>(
      builder: (context, state) {
        final cubit = context.read<HomeTabsCubit>();
        return AppTabBar(
          autoWidth: true,
          style: AppTabBarStyle.zExplore,
          controller: controller,
          semanticLabel: 'Home timelines',
          selectedIndex: state.selectedIndex,
          onChanged: (i) {
            if (controller != null && i < controller!.length) {
              controller!.animateTo(
                i,
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : null,
              );
            }
            cubit.select(i == 0 ? kFollowingTabKey : state.tabs[i - 1].key);
          },
          tabs: [
            const AppTab(label: 'Following'),
            for (final tab in state.tabs) AppTab(label: state.labelOf(tab)),
          ],
        );
      },
    );
  }
}
