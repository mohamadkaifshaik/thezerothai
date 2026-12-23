import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/shell/app_top_bar.dart';
import '../../../../shared/widgets/primitives/buttons/app_round_action.dart';
import '../../../../shared/widgets/primitives/display/app_chip.dart';
import '../../../../shared/widgets/primitives/layout/app_menu_item_row.dart';
import '../../../../shared/widgets/primitives/layout/app_tab_bar.dart';
import '../../domain/ranking_models.dart';

/// The Rankings header: the shared primary header ([AppTopBarStyle.primary],
/// Title variant: a phone's Back arrow, `Rankings`, round Share and Filter
/// actions) with, floating under it, the shared tab bar
/// ([AppTabBarStyle.primary]: `City | State | Country`) and the shared
/// filter pills ([AppFilterPillRow]: `All`, `Plans`, `Videos`, `Articles`,
/// `Posts`). A sliver: put it in a `NestedScrollView`'s header. The Week /
/// Month choice lives in the list heading (see `RankingWindowDropdown`).
class RankingsHeader extends StatelessWidget {
  const RankingsHeader({
    super.key,
    required this.scope,
    required this.category,
    required this.onScopeChanged,
    required this.onCategoryChanged,
    this.onFilter,
    this.onShare,
    this.onBack,
  });

  final RankingScope scope;
  final RankingCategory category;
  final ValueChanged<RankingScope> onScopeChanged;
  final ValueChanged<RankingCategory> onCategoryChanged;
  final VoidCallback? onFilter;
  final void Function(BuildContext anchorContext)? onShare;

  /// The Back arrow of a phone, where Rankings opens from the drawer.
  final VoidCallback? onBack;

  /// The pill row's height at the ambient text scale: the pill (36 dp, or
  /// its label's line when that is taller) in its 48 dp target, plus the
  /// row's vertical padding.
  static double _pillRowHeight(BuildContext context) {
    final label = AppTextStyles.dzChip(Theme.of(context));
    final line =
        MediaQuery.textScalerOf(context).scale(label.fontSize ?? 15) *
        (label.height ?? 1.33);
    final pill = math.max(AppPillTokens.height, line);
    return (math.max(AppSpacing.minTapTarget, pill) +
            2 * AppPillTokens.rowPaddingV)
        .ceilToDouble();
  }

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    final scopes = RankingScope.values;
    final tabs = AppTabBar(
      style: AppTabBarStyle.primary,
      semanticLabel: 'Leaderboard',
      selectedIndex: scopes.indexOf(scope),
      onChanged: (i) => onScopeChanged(scopes[i]),
      tabs: [for (final s in scopes) AppTab(label: s.label)],
    );
    final pills = AppFilterPillRow(
      label: 'Ranking category',
      pills: [
        for (final cat in RankingCategory.values)
          AppFilterPill(
            label: cat.label,
            semanticsLabel: '${cat.label} category',
            selected: cat == category,
            onPressed: () => onCategoryChanged(cat),
          ),
      ],
    );
    return AppTopBar.sliver(
      style: AppTopBarStyle.primary,
      title: 'Rankings',
      onBack: onBack,
      actions: [
        if (onShare != null)
          Builder(
            builder: (shareCtx) => AppRoundAction(
              icon: DzIcons.share,
              tooltip: 'Share rankings',
              onPressed: () => onShare!(shareCtx),
            ),
          ),
        if (onFilter != null)
          AppRoundAction(
            icon: DzIcons.sliders,
            tooltip: 'Ranking filters',
            onPressed: onFilter,
          ),
      ],
      bottom: ColoredBox(
        color: surface,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Material(type: MaterialType.transparency, child: tabs),
            SizedBox(height: _pillRowHeight(context), child: pills),
          ],
        ),
      ),
      bottomHeight:
          AppTabBar.heightFor(context, style: AppTabBarStyle.primary) +
          _pillRowHeight(context),
    );
  }
}

/// Outlined "This week ⌄" pill that opens a Week / Month menu.
class RankingWindowDropdown extends StatelessWidget {
  const RankingWindowDropdown({
    super.key,
    required this.window,
    required this.onChanged,
  });

  final RankingWindow window;
  final ValueChanged<RankingWindow> onChanged;

  static String _label(RankingWindow w) =>
      w == RankingWindow.week ? 'This week' : 'This month';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final cs = theme.colorScheme;
    return PopupMenuButton<RankingWindow>(
      tooltip: 'Ranking period',
      initialValue: window,
      onSelected: onChanged,
      itemBuilder: (_) => [
        for (final w in RankingWindow.values)
          PopupMenuItem<RankingWindow>(
            value: w,
            child: AppMenuItemRow(
              icon: Icons.schedule,
              label: _label(w),
              selected: w == window,
            ),
          ),
      ],
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(color: colors.uiBorder),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _label(window),
              style: AppTextStyles.dzRowTitleS(theme)
                  .copyWith(fontWeight: FontWeight.w500, color: cs.onSurface),
            ),
            const SizedBox(width: AppSpacing.xs),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: AppIconSize.md,
              color: cs.onSurface,
            ),
          ],
        ),
      ),
    );
  }
}

/// Outlined "Hyderabad ⌄" pill that switches the board to another region of
/// the current tier, or back to the viewer's own ("Your city").
class RankingRegionSwitcher extends StatelessWidget {
  const RankingRegionSwitcher({
    super.key,
    required this.label,
    required this.ownLabel,
    required this.selectedCode,
    required this.regions,
    required this.onChanged,
  });

  /// The region shown now.
  final String label;

  /// The menu entry for the viewer's own board, e.g. "Your city".
  final String ownLabel;

  /// The browsed geo_code; empty while on the viewer's own board.
  final String selectedCode;
  final List<({String code, String name})> regions;
  final void Function(String code, String name) onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final cs = theme.colorScheme;
    return PopupMenuButton<String>(
      tooltip: 'Change region, now $label',
      initialValue: selectedCode,
      onSelected: (code) {
        final name = code.isEmpty
            ? ''
            : regions.firstWhere((r) => r.code == code).name;
        onChanged(code, name);
      },
      itemBuilder: (_) => [
        PopupMenuItem<String>(
          value: '',
          child: AppMenuItemRow(
            icon: Icons.home_outlined,
            label: ownLabel,
            selected: selectedCode.isEmpty,
          ),
        ),
        const PopupMenuDivider(),
        for (final r in regions)
          PopupMenuItem<String>(
            value: r.code,
            child: AppMenuItemRow(
              icon: Icons.location_on_outlined,
              label: r.name,
              selected: r.code == selectedCode,
            ),
          ),
      ],
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(color: colors.uiBorder),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.place_outlined,
              size: AppIconSize.sm,
              color: cs.onSurface,
            ),
            const SizedBox(width: AppSpacing.xs),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.dzRowTitleS(theme)
                    .copyWith(fontWeight: FontWeight.w500, color: cs.onSurface),
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: AppIconSize.md,
              color: cs.onSurface,
            ),
          ],
        ),
      ),
    );
  }
}
