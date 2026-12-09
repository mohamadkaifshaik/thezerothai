import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../domain/ranking_models.dart';

/// Light Rankings header: viewer avatar + `Rankings` title + round filter
/// button, a 3-tab `District | State | Country` switcher with a short teal
/// underline, and horizontal content filter chips (`All`, `Plans`, `Videos`,
/// `Articles`, `Posts`). The Week / Month choice lives in the list heading
/// (see `RankingWindowDropdown`).
class RankingsHeader extends StatelessWidget {
  const RankingsHeader({
    super.key,
    required this.scope,
    required this.category,
    required this.viewerName,
    required this.viewerAvatarUrl,
    required this.onScopeChanged,
    required this.onCategoryChanged,
    this.onFilter,
    this.onShare,
  });

  final RankingScope scope;
  final RankingCategory category;
  final String viewerName;
  final String viewerAvatarUrl;
  final ValueChanged<RankingScope> onScopeChanged;
  final ValueChanged<RankingCategory> onCategoryChanged;
  final VoidCallback? onFilter;
  final void Function(BuildContext anchorContext)? onShare;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final cs = theme.colorScheme;

    return Container(
      width: double.infinity,
      color: cs.surface,
      child: SafeArea(
        bottom: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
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
                children: [
                  AppAvatar(
                    url: viewerAvatarUrl,
                    name: viewerName.isEmpty ? 'You' : viewerName,
                    radius: 22,
                  ),
                  const SizedBox(width: AppSpacing.smd),
                  Expanded(
                    child: Text(
                      'Rankings',
                      style: AppTextStyles.dzScreenTitle(
                        theme,
                      ).copyWith(fontSize: 28, fontWeight: FontWeight.w800),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (onShare != null) ...[
                    Builder(
                      builder: (shareCtx) => Tooltip(
                        message: 'Share rankings',
                        child: Semantics(
                          button: true,
                          label: 'Share rankings',
                          excludeSemantics: true,
                          child: Material(
                            color: cs.surfaceContainerLowest,
                            shape: const CircleBorder(),
                            elevation: 2,
                            shadowColor: cs.shadow.withValues(alpha: 0.26),
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: () => onShare!(shareCtx),
                              child: SizedBox(
                                width: 52,
                                height: 52,
                                child: Icon(
                                  Icons.ios_share_rounded,
                                  color: cs.onSurface,
                                  size: AppIconSize.md,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                  ],
                  if (onFilter != null)
                    Tooltip(
                      message: 'Ranking filters',
                      child: Semantics(
                        button: true,
                        label: 'Ranking filters',
                        excludeSemantics: true,
                        child: Material(
                          color: cs.surfaceContainerLowest,
                          shape: const CircleBorder(),
                          elevation: 2,
                          shadowColor: cs.shadow.withValues(alpha: 0.26),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: onFilter,
                            child: SizedBox(
                              width: 52,
                              height: 52,
                              child: Icon(
                                Icons.tune_rounded,
                                color: cs.onSurface,
                                size: AppIconSize.md,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            // 3-tab switcher: District | State | Country
            Container(
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: colors.hairline, width: 1),
                ),
              ),
              child: Row(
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
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.smd),
              child: SizedBox(
                height: 44,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                  ),
                  itemCount: RankingCategory.values.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(width: AppSpacing.sm),
                  itemBuilder: (context, index) {
                    final cat = RankingCategory.values[index];
                    return _CategoryChip(
                      label: cat.label,
                      selected: cat == category,
                      onTap: () => onCategoryChanged(cat),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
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
          PopupMenuItem<RankingWindow>(value: w, child: Text(_label(w))),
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
              style: AppTextStyles.dzRowTitleS(
                theme,
              ).copyWith(fontWeight: FontWeight.w500, color: cs.onSurface),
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
    final cs = theme.colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: '$label leaderboard',
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 52),
          alignment: Alignment.center,
          child: IntrinsicWidth(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: AppTextStyles.dzRowTitleS(theme).copyWith(
                    fontSize: 17,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    color: selected ? cs.onSurface : colors.text2,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  height: 4,
                  decoration: BoxDecoration(
                    color: selected
                        ? colors.navBarSelected
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(2),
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
    final light = theme.brightness == Brightness.light;
    final selectedBg = light ? AppPalette.navy : cs.primary;
    final selectedFg = light ? AppPalette.white : cs.onPrimary;
    return Semantics(
      button: true,
      selected: selected,
      label: '$label category',
      child: Center(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          child: Container(
            constraints: const BoxConstraints(
              minHeight: AppSpacing.minTapTarget,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            decoration: BoxDecoration(
              color: selected ? selectedBg : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadius.pill),
              border: Border.all(
                color: selected ? selectedBg : colors.uiBorder,
              ),
            ),
            alignment: Alignment.center,
            child: Text(
              label,
              style: AppTextStyles.dzRowTitleS(theme).copyWith(
                fontSize: 16,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? selectedFg : cs.onSurface,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
