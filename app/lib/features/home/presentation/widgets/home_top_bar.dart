import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/feature_flags/feature_flags.dart';
import '../../../../core/feature_flags/ui_shell_feature_flag.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/shell/app_shell_scope.dart';
import '../../../../core/widgets/shell/app_top_bar.dart';
import '../../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../../shared/widgets/primitives/layout/app_tab_bar.dart';
import '../../../notifications/domain/notifications_feature_flag.dart';
import '../../../onboarding/presentation/bloc/onboarding_bloc.dart';
import 'home_notifications_button.dart';

/// The Home header row: the centred DZEROTH wordmark on a phone, the
/// start-aligned "Home" title on the tablet and desktop layouts (the Feed
/// designs; the legacy bar keeps its title), and the round Pinned timelines
/// button at the end when [pinned].
abstract final class HomeTopBar {
  static bool _phone(BuildContext context) =>
      MediaQuery.sizeOf(context).width < AppBreakpoints.mobile ||
      !isFeatureEnabled(context, kFeatureUiShell);

  static bool useReference(BuildContext context) =>
      MediaQuery.sizeOf(context).width < AppBreakpoints.mobile &&
      isFeatureEnabled(context, kFeatureUiShell);

  static double _rowHeight(BuildContext context) => math.max(
    AppSize.dzHeaderRowCompact,
    MediaQuery.textScalerOf(context).scale(22) + 16,
  );

  static double _tabHeight(BuildContext context) =>
      AppTabBar.heightFor(context, style: AppTabBarStyle.zExplore);

  /// Where the "N new posts" pill sits below both header rows.
  static double belowHeaders(BuildContext context) => useReference(context)
      ? MediaQuery.paddingOf(context).top +
            _rowHeight(context) +
            _tabHeight(context) +
            AppSpacing.sm
      : AppTopBar.heightOf(context, wordmark: _phone(context)) +
            AppTabBar.heightFor(context) +
            AppSpacing.sm;

  static List<Widget> slivers(
    BuildContext context, {
    required String phoneTitle,
    required bool pinned,
    required Widget tabBar,
    bool community = false,
  }) {
    if (!useReference(context) && !community) {
      return [
        _legacySliver(context, phoneTitle: phoneTitle, pinned: pinned),
        AppPinnedTabBarSliver(style: AppTabBarStyle.zExplore, child: tabBar),
      ];
    }
    final theme = Theme.of(context);
    final drawer = AppShellScope.maybeOf(context)?.openDrawer;
    final (avatarUrl, name) = context.select((OnboardingBloc bloc) {
      final profile = bloc.state.profile;
      final displayName = profile?.displayName ?? '';
      return (
        profile?.avatarThumbUrl ?? '',
        displayName.isEmpty ? profile?.handle ?? '' : displayName,
      );
    });
    final rowHeight = _rowHeight(context);
    // AppBar caps its title's text scale. Use the ambient scale for the tabs
    // so their rendered height matches the height reserved by the toolbar.
    final referenceTabs = MediaQuery(
      data: MediaQuery.of(context),
      child: tabBar,
    );
    final showNotifications = isFeatureEnabled(context, kFeatureNotifications);
    return [
      SliverAppBar(
        floating: !community,
        snap: !community,
        automaticallyImplyLeading: false,
        excludeHeaderSemantics: true,
        titleSpacing: 0,
        toolbarHeight: rowHeight + _tabHeight(context),
        backgroundColor: theme.colorScheme.surface,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        title: SizedBox(
          width: double.infinity,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: rowHeight,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: NavigationToolbar(
                    centerMiddle: true,
                    middleSpacing: 4,
                    leading: Semantics(
                      button: drawer != null,
                      label: 'Open account menu',
                      excludeSemantics: true,
                      onTap: drawer,
                      child: Tooltip(
                        message: 'Open account menu',
                        child: InkResponse(
                          onTap: drawer,
                          containedInkWell: true,
                          customBorder: const CircleBorder(),
                          child: SizedBox.square(
                            dimension: AppSpacing.minTapTarget,
                            child: Center(
                              child: AppAvatar(
                                url: avatarUrl,
                                name: name,
                                radius: AppSize.dzHeaderAvatar / 2,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    middle: Semantics(
                      label: phoneTitle,
                      header: true,
                      excludeSemantics: true,
                      child: Text(
                        'DZEROTH',
                        style: AppTextStyles.dzWordmark(theme),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    trailing: showNotifications
                        ? const Padding(
                            padding: EdgeInsetsDirectional.only(end: 2),
                            child: HomeNotificationsButton(referenceStyle: true),
                          )
                        : const SizedBox(width: AppSpacing.minTapTarget),
                  ),
                ),
              ),
              if (theme.brightness == Brightness.light)
                Theme(
                  data: theme.copyWith(
                    colorScheme: theme.colorScheme.copyWith(
                      outlineVariant: AppPalette.lightContainerHighest,
                    ),
                  ),
                  child: referenceTabs,
                )
              else
                referenceTabs,
            ],
          ),
        ),
      ),
    ];
  }

  /// [phoneTitle] is the phone wordmark's accessible name.
  static Widget _legacySliver(
    BuildContext context, {
    required String phoneTitle,
    required bool pinned,
  }) {
    final phone = _phone(context);
    final showNotifications = isFeatureEnabled(context, kFeatureNotifications);
    return AppTopBar.sliver(
      title: phone ? phoneTitle : 'Home',
      centerTitle: phone,
      wordmark: phone,
      actions: showNotifications ? const [HomeNotificationsButton()] : null,
    );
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
