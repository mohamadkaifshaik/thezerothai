import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/display/app_chip.dart';
import '../../../../shared/widgets/primitives/inputs/app_segmented_choice.dart';
import '../../../../shared/widgets/primitives/layout/app_menu_item_row.dart';
import '../../domain/ranking_models.dart';

/// "This week" / "This month".
String rankingWindowLabel(RankingWindow window) =>
    window == RankingWindow.week ? 'This week' : 'This month';

/// What a board shows: the tier, the period and what the points came from.
/// The period stands beside the tiers where there is room, else it is the
/// first pill.
class RankingsFilters extends StatelessWidget {
  const RankingsFilters({
    super.key,
    required this.scope,
    required this.window,
    required this.category,
    this.region,
    required this.onScope,
    required this.onWindow,
    required this.onCategory,
  });

  final RankingScope scope;
  final RankingWindow window;
  final RankingCategory category;

  /// First of the pills, where the header has no room for it.
  final Widget? region;
  final ValueChanged<RankingScope> onScope;
  final ValueChanged<RankingWindow> onWindow;
  final ValueChanged<RankingCategory> onCategory;

  /// The width from which both choices fit on one line.
  static const double _wide = 520;

  @override
  Widget build(BuildContext context) {
    // Four words side by side would break at large text.
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.35;
    final Widget tiers = large
        ? AppFilterPillRow(
            label: 'Board',
            pills: [
              for (final s in RankingScope.values)
                AppFilterPill(
                  label: s.label,
                  selected: s == scope,
                  onPressed: () => onScope(s),
                ),
            ],
          )
        : AppSegmentedChoice<RankingScope>(
            label: 'Board',
            choices: [for (final s in RankingScope.values) (s, s.label)],
            selected: scope,
            onChanged: onScope,
          );
    return LayoutBuilder(
      builder: (context, box) {
        final wide = !large && box.maxWidth >= _wide;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: large
                  ? EdgeInsets.zero
                  : const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      AppSpacing.xs,
                      AppSpacing.md,
                      0,
                    ),
              child: !wide
                  ? tiers
                  : Row(
                      spacing: AppSpacing.sm,
                      children: [
                        Expanded(flex: 8, child: tiers),
                        Expanded(
                          flex: 5,
                          child: AppSegmentedChoice<RankingWindow>(
                            label: 'Period',
                            choices: [
                              for (final w in RankingWindow.values)
                                (w, rankingWindowLabel(w)),
                            ],
                            selected: window,
                            onChanged: onWindow,
                          ),
                        ),
                      ],
                    ),
            ),
            AppFilterPillRow(
              label: 'What the points came from',
              pills: [
                ?region,
                if (!wide) _WindowPill(window: window, onChanged: onWindow),
                for (final c in RankingCategory.values)
                  AppFilterPill(
                    label: c.label,
                    selected: c == category,
                    onPressed: () => onCategory(c),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _WindowPill extends StatelessWidget {
  const _WindowPill({required this.window, required this.onChanged});

  final RankingWindow window;
  final ValueChanged<RankingWindow> onChanged;

  @override
  Widget build(BuildContext context) => _MenuPill<RankingWindow>(
    label: rankingWindowLabel(window),
    spoken: 'Period, ${rankingWindowLabel(window)}',
    onSelected: onChanged,
    items: (_) => [
      for (final w in RankingWindow.values)
        PopupMenuItem(
          value: w,
          child: AppMenuItemRow(
            icon: Icons.schedule,
            label: rankingWindowLabel(w),
            selected: w == window,
          ),
        ),
    ],
  );
}

/// The place whose board is shown: opens the others of this tier, and the
/// viewer's own city ([onOwnCity]).
class RankingRegionPill extends StatelessWidget {
  const RankingRegionPill({
    super.key,
    required this.label,
    required this.selectedCode,
    required this.regions,
    required this.onChanged,
    required this.ownCityLabel,
    required this.onOwnCity,
  });

  /// The region shown now.
  final String label;

  /// The browsed geo_code; empty on the viewer's own board.
  final String selectedCode;
  final List<({String code, String name})> regions;
  final void Function(String code, String name) onChanged;
  final String ownCityLabel;
  final VoidCallback onOwnCity;

  /// Not a geo_code.
  static const _ownCity = '#own-city';

  @override
  Widget build(BuildContext context) => _MenuPill<String>(
    label: label,
    spoken: 'Region, $label',
    icon: Icons.place_outlined,
    onSelected: (code) {
      if (code == _ownCity) return onOwnCity();
      final name = code.isEmpty
          ? ''
          : regions.firstWhere((r) => r.code == code).name;
      onChanged(code, name);
    },
    items: (_) => [
      if (regions.isNotEmpty) ...[
        PopupMenuItem(
          value: '',
          child: AppMenuItemRow(
            icon: Icons.home_outlined,
            label: 'Where you are',
            selected: selectedCode.isEmpty,
          ),
        ),
        for (final r in regions)
          PopupMenuItem(
            value: r.code,
            child: AppMenuItemRow(
              icon: Icons.location_on_outlined,
              label: r.name,
              selected: r.code == selectedCode,
            ),
          ),
        const PopupMenuDivider(),
      ],
      PopupMenuItem(
        value: _ownCity,
        child: AppMenuItemRow(
          icon: Icons.emoji_events_outlined,
          label: ownCityLabel,
        ),
      ),
    ],
  );
}

/// An [AppFilterPill] that opens a menu under itself.
class _MenuPill<T> extends StatelessWidget {
  const _MenuPill({
    required this.label,
    required this.spoken,
    required this.items,
    required this.onSelected,
    this.icon,
  });

  final String label;
  final String spoken;
  final IconData? icon;
  final PopupMenuItemBuilder<T> items;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) => AppFilterPill(
    label: label,
    semanticsLabel: spoken,
    icon: icon,
    opens: true,
    selected: false,
    onPressed: () async {
      final pill = context.findRenderObject()! as RenderBox;
      final overlay =
          Overlay.of(context).context.findRenderObject()! as RenderBox;
      final chosen = await showMenu<T>(
        context: context,
        position: RelativeRect.fromRect(
          pill.localToGlobal(Offset(0, pill.size.height), ancestor: overlay) &
              Size(pill.size.width, 0),
          Offset.zero & overlay.size,
        ),
        items: items(context),
      );
      if (chosen != null && context.mounted) onSelected(chosen);
    },
  );
}
