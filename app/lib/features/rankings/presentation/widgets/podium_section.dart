import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/app_avatar.dart';
import '../../domain/ranking_models.dart';

/// Top 3 Podium section: elevated #1 center card with amber `1st` ribbon and
/// teal score, flanked by #2 (left) and #3 (right).
class PodiumSection extends StatelessWidget {
  const PodiumSection({
    super.key,
    required this.entries,
    required this.selectedUserId,
    required this.onSelect,
  });

  final List<LeaderboardEntry> entries;
  final String? selectedUserId;
  final ValueChanged<LeaderboardEntry> onSelect;

  static final NumberFormat _ptsFmt = NumberFormat('#,##0');

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final first = entries[0];
    final second = entries.length > 1 ? entries[1] : null;
    final third = entries.length > 2 ? entries[2] : null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.xs,
        AppSpacing.md,
        AppSpacing.md,
      ),
      child: Column(
        children: [
          Text(
            'Top 3 Podium',
            style: AppTextStyles.dzHeading(theme),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: second != null
                    ? _PodiumCard(
                        entry: second,
                        isFirst: false,
                        selected: second.userId == selectedUserId,
                        formattedPoints: '${_ptsFmt.format(second.totalPoints)} pts',
                        onTap: () => onSelect(second),
                      )
                    : const SizedBox.shrink(),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                flex: 11,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.smd),
                  child: _PodiumCard(
                    entry: first,
                    isFirst: true,
                    selected: first.userId == selectedUserId,
                    formattedPoints: '${_ptsFmt.format(first.totalPoints)} pts',
                    onTap: () => onSelect(first),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: third != null
                    ? _PodiumCard(
                        entry: third,
                        isFirst: false,
                        selected: third.userId == selectedUserId,
                        formattedPoints: '${_ptsFmt.format(third.totalPoints)} pts',
                        onTap: () => onSelect(third),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PodiumCard extends StatelessWidget {
  const _PodiumCard({
    required this.entry,
    required this.isFirst,
    required this.selected,
    required this.formattedPoints,
    required this.onTap,
  });

  final LeaderboardEntry entry;
  final bool isFirst;
  final bool selected;
  final String formattedPoints;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final colors = context.appColors;
    final isDark = theme.brightness == Brightness.dark;

    return Semantics(
      button: true,
      label:
          'Rank ${entry.rank}, ${entry.displayName}, ${entry.primaryStrength}, $formattedPoints',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.cardSmall),
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.topCenter,
            children: [
              Container(
                width: double.infinity,
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.sm,
                  isFirst ? AppSpacing.lg : AppSpacing.smd,
                  AppSpacing.sm,
                  AppSpacing.smd,
                ),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(AppRadius.cardSmall),
                  border: Border.all(
                    color: selected
                        ? colors.selectedIndicator
                        : colors.hairline,
                    width: selected ? 1.5 : 1,
                  ),
                  boxShadow: isDark ? null : AppShadows.card,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Align(
                      alignment: AlignmentDirectional.topEnd,
                      child: Text(
                        '#${entry.rank}',
                        style: AppTextStyles.dzCount(theme).copyWith(
                          fontWeight: FontWeight.w700,
                          color: cs.onSurface,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: isFirst
                            ? Border.all(color: colors.warning, width: 2.5)
                            : null,
                      ),
                      child: AppAvatar(
                        url: entry.avatarUrl,
                        name: entry.displayName,
                        radius: isFirst ? 28 : 24,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      entry.displayName,
                      style: AppTextStyles.dzRowTitleS(theme),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: cs.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: Text(
                        entry.primaryStrength,
                        style: AppTextStyles.dzBadge(theme).copyWith(
                          color: cs.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      formattedPoints,
                      style: AppTextStyles.dzCount(theme).copyWith(
                        fontSize: isFirst ? 15 : 13,
                        fontWeight: FontWeight.w800,
                        color: isFirst ? colors.accentText : cs.onSurface,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (isFirst)
                Positioned(
                  top: -10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: colors.warning,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                    child: Text(
                      '1st',
                      style: AppTextStyles.dzBadge(theme).copyWith(
                        color: AppPalette.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
