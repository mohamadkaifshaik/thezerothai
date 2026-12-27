import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/format/view_count.dart';
import '../../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../domain/ranking_models.dart';
import 'rank_row.dart' show rankSpoken;

/// The first three of a board, the first in the middle and highest.
class Podium extends StatelessWidget {
  const Podium({super.key, required this.entries, required this.onTap});

  /// Three or more, in the board's order.
  final List<LeaderboardEntry> entries;
  final void Function(LeaderboardEntry entry) onTap;

  /// Large text needs whole rows.
  static bool fits(BuildContext context, List<LeaderboardEntry> entries) =>
      entries.length >= 3 && MediaQuery.textScalerOf(context).scale(1) <= 1.35;

  @override
  Widget build(BuildContext context) {
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    Widget step(int i, double face, double height) => Expanded(
      child: _Step(
        entry: entries[i],
        tied: isTiedIn(entries, entries[i]),
        first: i == 0,
        phone: phone,
        face: face,
        height: height,
        onTap: () => onTap(entries[i]),
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
      ),
      child: Padding(
        padding: phone
            ? const EdgeInsets.fromLTRB(AppSpacing.md, 14, AppSpacing.md, 0)
            : const EdgeInsets.fromLTRB(20, 18, 20, 0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          spacing: phone ? 8 : 12,
          children: [
            step(1, phone ? 60 : 76, phone ? 60 : 70),
            step(0, phone ? 72 : 92, phone ? 84 : 96),
            step(2, phone ? 60 : 76, phone ? 48 : 54),
          ],
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.entry,
    required this.tied,
    required this.first,
    required this.phone,
    required this.face,
    required this.height,
    required this.onTap,
  });

  final LeaderboardEntry entry;
  final bool tied;
  final bool first;
  final bool phone;
  final double face;
  final double height;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      excludeSemantics: true,
      label: rankSpoken(entry, tied: tied),
      onTap: onTap,
      child: AppInkWell(
        onTap: onTap,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadius.field),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppAvatar(
              url: entry.avatarUrl,
              name: entry.displayName,
              radius: face / 2,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              entry.displayName,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleSmall?.copyWith(
                fontSize: phone ? 14 : 15,
                height: phone ? 20 / 14 : 20 / 15,
                fontWeight: AppTypeTokens.weightUi,
              ),
            ),
            Text(
              formatFullCount(entry.totalPoints),
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: AppFontSize.small,
                height: 18 / 13,
                color: theme.colorScheme.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Container(
              height: height,
              width: double.infinity,
              alignment: Alignment.topCenter,
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              decoration: BoxDecoration(
                color: first
                    ? AppPalette.tealElectric
                    : context.appColors.tealTint,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(AppRadius.field),
                ),
              ),
              child: Text(
                '${entry.rank}',
                style: TextStyle(
                  fontFamily: AppFonts.heading,
                  fontSize: phone ? 24 : 28,
                  height: phone ? 32 / 24 : 32 / 28,
                  fontWeight: AppTypeTokens.weightDisplay,
                  color: first ? AppPalette.navy : context.appColors.accentText,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
