import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/widgets/app_shell_scope.dart';
import '../../../../core/widgets/app_top_bar.dart';
import '../../../../shared/widgets/primitives/app_tab_bar.dart';
import 'app_search_field.dart';

class ExplorePhoneHeader extends StatelessWidget {
  const ExplorePhoneHeader({
    super.key,
    required this.tabs,
    required this.onSettings,
  });

  final AppTabBar tabs;
  final VoidCallback onSettings;

  static double _searchHeight(BuildContext context) =>
      math.max(44, MediaQuery.textScalerOf(context).scale(15) * 1.2 + 16);

  static double _rowHeight(BuildContext context) =>
      8 + math.max(52, _searchHeight(context) + 8);

  static double heightOf(BuildContext context) =>
      _rowHeight(context) +
      AppTabBar.heightFor(context, style: AppTabBarStyle.zExplore);

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    return SliverAppBar(
      pinned: true,
      automaticallyImplyLeading: false,
      excludeHeaderSemantics: true,
      toolbarHeight: heightOf(context),
      titleSpacing: 0,
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      title: MediaQuery(
        data: MediaQuery.of(context),
        child: Column(
          children: [
            SizedBox(
              height: _rowHeight(context),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 10, 0),
                child: Row(
                  children: [
                    if (AppShellScope.maybeOf(context) != null) ...[
                      const AppAvatarButton(size: 40, monogram: 'D0'),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: SizedBox(
                        height: _searchHeight(context),
                        child: const AppSearchField(
                          hintText: 'Search Dzeroth',
                          phoneExplore: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: 'Explore settings',
                      onPressed: onSettings,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints.tightFor(
                        width: 48,
                        height: 48,
                      ),
                      icon: const DzIcon(DzIcons.sliders, size: 20),
                    ),
                  ],
                ),
              ),
            ),
            tabs,
          ],
        ),
      ),
    );
  }
}
