import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../features/graph/domain/follow_requests_entry.dart';
import '../../../features/onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../shared/widgets/primitives/display/app_badge.dart';
import '../../../shared/widgets/primitives/display/dz_mark.dart';
import '../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../shared/widgets/primitives/layout/app_tab_bar.dart'
    show PaneWideSliver;
import '../../icons/dz_icon.dart';
import '../../icons/dz_icons.dart';
import '../../theme/app_theme.dart';
import 'app_shell_scope.dart';

/// The header of a main page as a sliver that floats and snaps: the
/// [AppHeaderRow] of every other page, and a tab bar under it.
///
/// It takes one of three things: a [title]; [AppTopBar.brand], the DZEROTH
/// wordmark (Home on a phone); or a [search] field that fills the row.
///
/// On a phone every main page starts with the account picture, which opens the
/// drawer from the same side; a page with a Back button has that instead.
class AppTopBar extends StatelessWidget implements PaneWideSliver {
  const AppTopBar({
    super.key,
    required String this.title,
    this.onBack,
    this.actions = const [],
    this.bottom,
    this.bottomHeight = 0,
    this.divider = true,
  }) : brand = false,
       menu = true,
       search = null,
       searchHeight = 0;

  /// [title] is the spoken name of the header.
  const AppTopBar.brand({
    super.key,
    required String this.title,
    this.bottom,
    this.bottomHeight = 0,
  }) : brand = true,
       menu = true,
       onBack = null,
       actions = const [],
       divider = true,
       search = null,
       searchHeight = 0;

  const AppTopBar.search({
    super.key,
    required Widget this.search,
    required this.searchHeight,
    this.menu = true,
    this.onBack,
    this.actions = const [],
    this.bottom,
    this.bottomHeight = 0,
    this.divider = true,
  }) : title = null,
       brand = false;

  final String? title;
  final bool brand;
  final Widget? search;

  /// False while the search field needs the row (someone types in it).
  final bool menu;

  /// The drawn height of [search] at the ambient text scale.
  final double searchHeight;

  /// A Back button before the title; null where there is nothing to go back
  /// to.
  final VoidCallback? onBack;
  final List<Widget> actions;

  /// A tab bar that floats with the header, [bottomHeight] high.
  final Widget? bottom;
  final double bottomHeight;

  /// The hairline under the row. False where a pinned tab bar follows: its
  /// own hairline is then the only one.
  final bool divider;

  static const double _hairline = 1;

  /// The row's height at the ambient text scale, without the hairline.
  static double rowHeight(BuildContext context) {
    final style = AppHeaderRow.titleStyle(context);
    return AppHeaderRow.heightFor(
      context,
      MediaQuery.textScalerOf(context).scale(style.fontSize!) * style.height!,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final bottom = this.bottom;
    final border = bottom == null && divider ? _hairline : 0.0;
    final row = search == null
        ? rowHeight(context)
        : AppHeaderRow.heightFor(context, searchHeight);
    return SliverAppBar(
      floating: true,
      snap: true,
      automaticallyImplyLeading: false,
      // The row marks its own title as the header: the app bar's wrapper
      // would merge the avatar button and the actions into it.
      excludeHeaderSemantics: true,
      toolbarHeight: row + border + (bottom == null ? 0 : bottomHeight),
      titleSpacing: 0,
      backgroundColor: colors.surface,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      elevation: 0,
      // Null would fall back to the theme's hairline.
      shape: border == 0
          ? const Border()
          : Border(bottom: BorderSide(color: context.appColors.hairline)),
      // Material's `AppBar` caps the text scale of its title at 1.34; the
      // row has grown to fit, so give the title the ambient scale back.
      title: MediaQuery(
        data: MediaQuery.of(context),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(height: row, child: _row(context)),
            SizedBox(height: border),
            ?bottom,
          ],
        ),
      ),
    );
  }

  Widget _row(BuildContext context) {
    // Only the phone shell has a drawer, and so a scope.
    final account =
        menu && onBack == null && AppShellScope.maybeOf(context) != null
        ? const Padding(
            padding: EdgeInsetsDirectional.only(
              start: AppSpacing.md - AppAvatarButton.slack,
            ),
            child: AppAvatarButton(),
          )
        : null;
    if (brand) return _Brand(title: title!, account: account);
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    return AppHeaderRow(
      title: title ?? '',
      showBack: onBack != null,
      onBack: onBack,
      leading: account,
      endInset: search == null ? null : (phone ? 12 : 16),
      // A search's touch target is taller than what it draws.
      verticalPadding: search == null
          ? AppHeaderTokens.paddingV
          : AppSpacing.xs,
      // Large text beside several actions: the title gets a little smaller
      // before a word is cut.
      titleContent:
          search ??
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(title!),
          ),
      actions: actions,
    );
  }
}

class _Brand extends StatelessWidget {
  const _Brand({required this.title, required this.account});

  final String title;

  /// The account picture, or null outside the shell: the logo then stands in
  /// its place.
  final Widget? account;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(end: AppSpacing.md),
    child: Row(
      children: [
        account ??
            const Padding(
              padding: EdgeInsetsDirectional.only(start: AppSpacing.md),
              child: ExcludeSemantics(child: DzLogo(size: 32)),
            ),
        SizedBox(width: account == null ? 10 : AppHeaderTokens.gap),
        Expanded(
          child: Semantics(
            header: true,
            label: title,
            excludeSemantics: true,
            child: Text(
              'DZEROTH',
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.fade,
              style: AppTextStyles.dzWordmark(Theme.of(context)),
            ),
          ),
        ),
      ],
    ),
  );
}

/// The account picture that starts the header of a main page on a phone: 34 dp
/// in a 48 dp tap target; opens the drawer of the [AppShellScope] above it. A
/// small menu mark tells it from a link to the profile, and a dot says that a
/// follow request waits inside.
class AppAvatarButton extends StatelessWidget {
  const AppAvatarButton({super.key});

  static const double avatarSize = 34;
  static const double _markSize = 16;

  /// Between the picture and the edge of its tap target.
  static const double slack = (AppSpacing.minTapTarget - avatarSize) / 2;

  @override
  Widget build(BuildContext context) {
    final scope = AppShellScope.maybeOf(context)!;
    final colors = Theme.of(context).colorScheme;
    final avatarUrl = context.select(
      (OnboardingBloc bloc) => bloc.state.profile?.avatarThumbUrl ?? '',
    );
    // No photo: the person's own initials, as on the rail's account chip.
    final name = context.select((OnboardingBloc bloc) {
      final profile = bloc.state.profile;
      if (profile == null) return '';
      return profile.displayName.isEmpty ? profile.handle : profile.displayName;
    });
    final waiting = context.select(
      (OnboardingBloc bloc) =>
          bloc.state.pendingFollowRequestCount > 0 &&
          followRequestsAllowed(
            enabledFeatures: bloc.state.enabledFeatures,
            isProtected: bloc.state.profile?.isPrivate ?? false,
          ),
    );
    return Semantics(
      button: true,
      label: waiting
          ? 'Open account menu, follow requests waiting'
          : 'Open account menu',
      excludeSemantics: true,
      onTap: scope.openDrawer,
      child: AppInkResponse(
        onTap: scope.openDrawer,
        radius: AppSpacing.minTapTarget / 2,
        child: SizedBox.square(
          dimension: AppSpacing.minTapTarget,
          child: Center(
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                AppAvatar(url: avatarUrl, radius: avatarSize / 2, name: name),
                PositionedDirectional(
                  end: -4,
                  bottom: -3,
                  child: DecoratedBox(
                    key: const ValueKey('account-menu-mark'),
                    decoration: ShapeDecoration(
                      color: colors.surface,
                      shape: CircleBorder(
                        side: BorderSide(color: colors.outlineVariant),
                      ),
                    ),
                    child: SizedBox.square(
                      dimension: _markSize,
                      child: Center(
                        child: DzIcon(
                          DzIcons.menu,
                          size: 10,
                          strokeWidth: 3,
                          color: colors.onSurface,
                        ),
                      ),
                    ),
                  ),
                ),
                if (waiting)
                  PositionedDirectional(
                    end: -2,
                    top: -2,
                    child: AppUnreadDot(
                      key: const ValueKey('account-menu-waiting'),
                      semanticsLabel: '',
                      ringColor: colors.surface,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
