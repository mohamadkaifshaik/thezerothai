import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/feature_flags/feature_flags.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/shell/app_top_bar.dart';
import '../../../../shared/widgets/primitives/buttons/app_round_action.dart';
import '../../../../shared/widgets/primitives/layout/app_tab_bar.dart';
import '../../../lists/domain/lists_feature_flag.dart';

/// The Home header: the shared primary header ([AppTopBarStyle.primary]).
/// On a phone it is the Brand variant (the logo, the DZEROTH wordmark and the
/// account avatar) with the timeline tabs floating under it; from 600dp it is
/// the Title variant ("Home"), with "Manage pinned tabs", over a pinned tab
/// bar. With one timeline there is no tab bar.
abstract final class HomeTopBar {
  static bool _phone(BuildContext context) =>
      MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;

  static double _tabHeight(BuildContext context) =>
      AppTabBar.heightFor(context, style: AppTabBarStyle.primary);

  /// Where the "Show N new posts" button sits in the feed's own box: just
  /// under the header. A [nested] feed's box starts under it already, but
  /// for the pinned tab bar of a wide window, which lies over its top.
  static double newPostsTop(
    BuildContext context, {
    required bool nested,
    required bool tabs,
  }) {
    final phone = _phone(context);
    if (nested) {
      return AppSpacing.sm + (tabs && !phone ? _tabHeight(context) : 0);
    }
    return (phone ? MediaQuery.paddingOf(context).top : 0) +
        AppTopBar.heightOf(
          context,
          style: AppTopBarStyle.primary,
          wordmark: phone,
        ) +
        AppSpacing.sm;
  }

  /// The header's slivers; [tabBar] is null with one timeline.
  static List<Widget> slivers(BuildContext context, {required Widget? tabBar}) {
    if (_phone(context)) {
      return [
        AppTopBar.sliver(
          style: AppTopBarStyle.primary,
          wordmark: true,
          title: 'Posts',
          // AppBar caps its title's text scale; the header restores the
          // ambient scale so the tabs' height matches the one reserved here.
          bottom: tabBar,
          bottomHeight: tabBar == null ? 0 : _tabHeight(context),
        ),
      ];
    }
    return [
      AppTopBar.sliver(
        style: AppTopBarStyle.primary,
        title: 'Home',
        divider: tabBar == null,
        actions: [
          // Lists and communities are pinned to Home on the Lists page.
          if (isFeatureEnabled(context, kFeatureLists))
            AppRoundAction(
              icon: DzIcons.sliders,
              tooltip: 'Manage pinned tabs',
              onPressed: () => context.go(AppRouter.listsPath),
            ),
        ],
      ),
      if (tabBar != null)
        AppPinnedTabBarSliver(style: AppTabBarStyle.primary, child: tabBar),
    ];
  }
}
