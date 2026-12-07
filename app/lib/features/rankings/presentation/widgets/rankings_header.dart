import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../domain/ranking_models.dart';

/// Sticky navy header matching the Regional Rankings layout, using Dzeroth's
/// `navBarSurface`, `PlusJakartaSans` screen title, `Week / Month` segmented
/// pill toggle, 3-tab `District | State | Country` switcher, and horizontal
/// content filter chips (`All`, `Plans`, `Videos`, `Articles`, `Posts`).
class RankingsHeader extends StatelessWidget {
  const RankingsHeader({
    super.key,
    required this.regionLabel,
    required this.scope,
    required this.window,
    required this.category,
    required this.onScopeChanged,
    required this.onWindowChanged,
    required this.onCategoryChanged,
    this.onChangeRegion,
  });

  final String regionLabel;
  final RankingScope scope;
  final RankingWindow window;
  final RankingCategory category;
  final ValueChanged<RankingScope> onScopeChanged;
  final ValueChanged<RankingWindow> onWindowChanged;
  final ValueChanged<RankingCategory> onCategoryChanged;
  final VoidCallback? onChangeRegion;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final headerBg = colors.navBarSurface;
    final subtitle = regionLabel.isEmpty
        ? '${scope.label} Board'
        : '$regionLabel · ${scope.label} Board';

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Navy top section: Title, region subtitle, Week/Month toggle, and 3 geo tabs
        Container(
          width: double.infinity,
          color: headerBg,
          child: SafeArea(
            bottom: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.md,
                    AppSpacing.md,
                    AppSpacing.smd,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Top 10 Rankings',
                              style: AppTextStyles.dzScreenTitle(
                                theme,
                              ).copyWith(color: AppPalette.pearl),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            InkWell(
                              onTap: onChangeRegion,
                              borderRadius: BorderRadius.circular(AppRadius.sm),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(
                                    child: Text(
                                      subtitle,
                                      style: AppTextStyles.dzSubtitle(
                                        theme,
                                      ).copyWith(color: AppPalette.mutedOnDark),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  if (onChangeRegion != null) ...[
                                    const SizedBox(width: AppSpacing.xs),
                                    const Icon(
                                      Icons.keyboard_arrow_down_rounded,
                                      size: AppIconSize.sm,
                                      color: AppPalette.mutedOnDark,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      _WindowToggle(
                        window: window,
                        onChanged: onWindowChanged,
                      ),
                    ],
                  ),
                ),
                // 3-tab segmented switcher: District | State | Country
                Row(
                  children: [
                    for (final s in RankingScope.values)
                      Expanded(
                        child: _GeoScopeTab(
                          label: s.label,
                          selected: s == scope,
                          onTap: () => onScopeChanged(s),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        // Horizontal content filter chips on themed surface
        Container(
          width: double.infinity,
          color: theme.colorScheme.surface,
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.smd),
          child: SizedBox(
            height: AppSpacing.minTapTarget,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              itemCount: RankingCategory.values.length,
              separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.sm),
              itemBuilder: (context, index) {
                final cat = RankingCategory.values[index];
                final selected = cat == category;
                return _CategoryChip(
                  label: cat.label,
                  selected: selected,
                  onTap: () => onCategoryChanged(cat),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _WindowToggle extends StatelessWidget {
  const _WindowToggle({required this.window, required this.onChanged});

  final RankingWindow window;
  final ValueChanged<RankingWindow> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppPalette.navy2,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final w in RankingWindow.values)
            _WindowOption(
              label: w.label,
              selected: w == window,
              theme: theme,
              onTap: () => onChanged(w),
            ),
        ],
      ),
    );
  }
}

class _WindowOption extends StatelessWidget {
  const _WindowOption({
    required this.label,
    required this.selected,
    required this.theme,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final ThemeData theme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          constraints: const BoxConstraints(minHeight: 36),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? AppPalette.white : Colors.transparent,
            borderRadius: BorderRadius.circular(AppRadius.pill),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: AppTextStyles.dzBadge(theme).copyWith(
              fontSize: 13,
              color: selected ? AppPalette.navy : AppPalette.mutedOnDark,
            ),
          ),
        ),
      ),
    );
  }
}

class _GeoScopeTab extends StatelessWidget {
  const _GeoScopeTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    return Semantics(
      button: true,
      selected: selected,
      label: '$label leaderboard',
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(
            minHeight: AppSpacing.minTapTarget,
          ),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: selected ? colors.navBarSelected : Colors.transparent,
                width: 2.5,
              ),
            ),
          ),
          child: Text(
            label,
            style: AppTextStyles.dzRowTitleS(theme).copyWith(
              color: selected ? colors.navBarSelected : AppPalette.mutedOnDark,
            ),
          ),
        ),
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final cs = theme.colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: '$label category',
      child: Center(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          child: Container(
            constraints: const BoxConstraints(minHeight: 38),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: selected ? cs.surfaceContainerLowest : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadius.pill),
              border: Border.all(
                color: selected ? cs.onSurface : colors.uiBorder,
                width: selected ? 1.5 : 1,
              ),
            ),
            alignment: Alignment.center,
            child: Text(
              label,
              style: AppTextStyles.dzRowTitleS(theme).copyWith(
                fontSize: 14,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? cs.onSurface : colors.text2,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
