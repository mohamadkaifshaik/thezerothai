
import 'package:material_ui/material_ui.dart';

import '../../../../core/feature_flags/feature_flags.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/shell/app_top_bar.dart';
import '../../../../shared/widgets/primitives/layout/app_tab_bar.dart';
import '../../../notifications/domain/notifications_feature_flag.dart';
import 'home_notifications_button.dart';

/// The Home header: the shared primary header ([AppTopBarStyle.primary]).
/// On a phone (and on a community's Home) it is the Brand variant (the
/// centred DZEROTH wordmark, the account avatar and the Notifications bell)
/// with the timeline tabs floating under it; from 600dp it is the Title
/// variant ("Home") over a pinned tab bar.
abstract final class HomeTopBar {
  static bool _phone(BuildContext context) =>
      MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;

  static bool useReference(BuildContext context) => _phone(context);

  static double _tabHeight(BuildContext context) =>
      AppTabBar.heightFor(context, style: AppTabBarStyle.primary);

  /// Where the "N new posts" pill sits below both header rows.
  static double belowHeaders(BuildContext context) =>
      (useReference(context) ? MediaQuery.paddingOf(context).top : 0) +
      AppTopBar.heightOf(
        context,
        style: AppTopBarStyle.primary,
        wordmark: useReference(context),
        divider: false,
      ) +
      _tabHeight(context) +
      AppSpacing.sm;

  static List<Widget> slivers(
    BuildContext context, {
    required String phoneTitle,
    required bool pinned,
    required Widget tabBar,
    bool community = false,
  }) {
    if (!useReference(context) && !community) {
      // No bell here: wide layouts have Notifications in the rail, with its
      // own unread badge (roadmap P2-1, W9). The phone's header keeps it.
      return [
        AppTopBar.sliver(
          style: AppTopBarStyle.primary,
          title: 'Home',
          divider: false,
        ),
        AppPinnedTabBarSliver(style: AppTabBarStyle.primary, child: tabBar),
      ];
    }
    final showNotifications = isFeatureEnabled(context, kFeatureNotifications);
    return [
      AppTopBar.sliver(
        style: AppTopBarStyle.primary,
        wordmark: true,
        title: phoneTitle,
        floating: !community,
        actions: [if (showNotifications) const HomeNotificationsButton()],
        // AppBar caps its title's text scale; the header restores the
        // ambient scale so the tabs' height matches the one reserved here.
        bottom: tabBar,
        bottomHeight: _tabHeight(context),
      ),
    ];
  }
}

/// The D0 badge used by the Home artboard.
class HomeMonogram extends StatelessWidget {
  const HomeMonogram({super.key});

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 40,
    child: DecoratedBox(
      decoration: const BoxDecoration(
        color: AppPalette.navyDeep,
        shape: BoxShape.circle,
      ),
      child: Center(
        child: ExcludeSemantics(
          child: Text(
            'D0',
            style: AppTextStyles.dzMonogram(Theme.of(context))
                .copyWith(color: AppPalette.white),
          ),
        ),
      ),
    ),
  );
}
