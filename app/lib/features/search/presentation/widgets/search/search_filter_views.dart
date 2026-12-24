import 'package:material_ui/material_ui.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../../../../core/widgets/shell/context_pane.dart';
import '../../../../../shared/widgets/primitives/display/app_chip.dart';
import '../../../domain/search_filters.dart';

const kSearchFromFollowingLabel = 'People you follow';
const kSearchFromAnyoneLabel = 'Anyone';
const kSearchMediaLabel = 'Photos and videos';

/// The filters above the posts where no side column has them: each pill turns
/// one on or off.
class SearchFilterRow extends StatelessWidget {
  const SearchFilterRow({
    super.key,
    required this.media,
    required this.onMedia,
    this.filters,
    this.followingEnabled = false,
    this.onChanged,
  });

  /// Only posts with photos or videos.
  final bool media;
  final ValueChanged<bool> onMedia;

  /// Null while [SearchFiltersCard] has them.
  final SearchFilters? filters;
  final bool followingEnabled;
  final ValueChanged<SearchFilters>? onChanged;

  @override
  Widget build(BuildContext context) {
    return AppFilterPillRow(
      label: 'Filter posts',
      pills: [
        AppFilterPill(
          label: kSearchMediaLabel,
          selected: media,
          onPressed: () => onMedia(!media),
        ),
        if (filters case final filters?) ...[
          if (followingEnabled)
            AppFilterPill(
              label: kSearchFromFollowingLabel,
              selected: filters.fromFollowing,
              onPressed: () => onChanged?.call(
                filters.copyWith(fromFollowing: !filters.fromFollowing),
              ),
            ),
          for (final when in [SearchWhen.week, SearchWhen.today])
            AppFilterPill(
              label: when.label,
              selected: filters.when == when,
              onPressed: () => onChanged?.call(
                filters.copyWith(
                  when: filters.when == when ? SearchWhen.any : when,
                ),
              ),
            ),
        ],
      ],
    );
  }
}

/// The same choices beside the results, in the shell's side column.
class SearchFiltersCard extends StatelessWidget {
  const SearchFiltersCard({
    super.key,
    required this.filters,
    required this.followingEnabled,
    required this.onChanged,
  });

  final SearchFilters filters;
  final bool followingEnabled;
  final ValueChanged<SearchFilters> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget group(String label, List<Widget> pills) => Semantics(
      container: true,
      explicitChildNodes: true,
      label: label,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Text(
              label,
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Wrap(spacing: AppSpacing.sm, children: pills),
        ],
      ),
    );
    return ContextPaneCard(
      title: 'Narrow it down',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          0,
          AppSpacing.md,
          AppSpacing.sm,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.sm,
          children: [
            if (followingEnabled)
              group('From', [
                AppFilterPill(
                  label: kSearchFromAnyoneLabel,
                  selected: !filters.fromFollowing,
                  onPressed: () =>
                      onChanged(filters.copyWith(fromFollowing: false)),
                ),
                AppFilterPill(
                  label: kSearchFromFollowingLabel,
                  selected: filters.fromFollowing,
                  onPressed: () =>
                      onChanged(filters.copyWith(fromFollowing: true)),
                ),
              ]),
            group('When', [
              for (final when in SearchWhen.values)
                AppFilterPill(
                  label: when.label,
                  selected: filters.when == when,
                  onPressed: () => onChanged(filters.copyWith(when: when)),
                ),
            ]),
          ],
        ),
      ),
    );
  }
}
