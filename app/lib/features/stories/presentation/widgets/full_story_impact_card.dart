import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/stories/v1/stories.pb.dart' as pb;
import '../../../../gen/dzeroth/stories/v1/stories.pbenum.dart';
import '../../../../shared/format/view_count.dart';
import '../../../../shared/widgets/primitives/buttons/app_text_action.dart';
import '../../data/stories_repository.dart';
import 'contributor_badge.dart';
import 'my_story_notes_sheet.dart';

/// [FullStoryImpactCard] of a profile, read on its own: nothing while it loads
/// and nothing when it fails, so the profile never waits for it or breaks with
/// it.
class FullStoryImpact extends StatefulWidget {
  const FullStoryImpact({super.key, required this.userId, required this.own});

  final String userId;

  /// The viewer's own profile: every note counts, and the way to the next tier
  /// shows. Another person's counts only the notes they put their name on.
  final bool own;

  @override
  State<FullStoryImpact> createState() => _FullStoryImpactState();
}

class _FullStoryImpactState extends State<FullStoryImpact> {
  pb.ContributorStats? _stats;

  StoriesRepository? get _repository {
    try {
      return context.read<StoriesRepository?>();
    } on ProviderNotFoundException {
      return null;
    }
  }

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(FullStoryImpact old) {
    super.didUpdateWidget(old);
    if (old.userId == widget.userId && old.own == widget.own) return;
    _stats = null;
    unawaited(_load());
  }

  Future<void> _load() async {
    final userId = widget.userId;
    try {
      final stats = await _repository?.contributorStats(
        userId: widget.own ? '' : userId,
      );
      if (mounted && userId == widget.userId) setState(() => _stats = stats);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final stats = _stats;
    if (stats == null) return const SizedBox.shrink();
    final repository = _repository;
    final Widget card;
    if (widget.own && !stats.hasNotes) {
      card = const FullStoryInvitation();
    } else if (!widget.own && stats.helpfulCount == 0) {
      return const SizedBox.shrink();
    } else {
      card = FullStoryImpactCard(
        stats: stats,
        own: widget.own,
        onViewStories: widget.own && repository != null
            ? () => unawaited(
                showMyStoryNotesSheet(context, repository: repository),
              )
            : null,
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.md,
      ),
      child: card,
    );
  }
}

/// What a person's Full Story notes did for others.
class FullStoryImpactCard extends StatelessWidget {
  const FullStoryImpactCard({
    super.key,
    required this.stats,
    required this.own,
    this.onViewStories,
  });

  final pb.ContributorStats stats;
  final bool own;

  /// Opens the viewer's own notes; null draws no link.
  final VoidCallback? onViewStories;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final people = stats.peopleHelped.toInt();
    return DecoratedBox(
      key: const ValueKey('full-story-impact'),
      decoration: BoxDecoration(
        color: colors.surfaceContainer,
        borderRadius: BorderRadius.circular(AppRadius.field),
        border: Border.all(color: colors.onSurface.withValues(alpha: 0.08)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                Semantics(
                  header: true,
                  label: 'Full Story impact',
                  excludeSemantics: true,
                  child: Text(
                    'FULL STORY IMPACT',
                    style: AppTextStyles.eyebrow(theme)
                        .copyWith(color: colors.onSurfaceVariant),
                  ),
                ),
                // The small badge: with the standard one the line breaks on a phone.
                ContributorBadge(tier: stats.tier, compact: true),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    formatFullCount(people),
                    key: const ValueKey('full-story-people-helped'),
                    style: theme.textTheme.displaySmall?.copyWith(
                      fontWeight: AppTypeTokens.weightDisplay,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  Text(
                    people == 1 ? 'person helped' : 'people helped',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.smd),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSpacing.sm,
                children: [
                  _Tile(
                    label: 'Helpful',
                    value: formatCompactCount(stats.helpfulCount),
                  ),
                  _Tile(
                    label: 'Accuracy',
                    // One of one is not "100 %".
                    value: stats.hasAccuracyPercent()
                        ? '${stats.accuracyPercent}%'
                        : '–',
                    spoken: stats.hasAccuracyPercent()
                        ? null
                        : 'Accuracy, shown after 5 rated notes',
                  ),
                  _Tile(
                    label: 'Context Pts',
                    value: formatCompactCount(stats.contextPoints.toInt()),
                    spoken:
                        '${formatFullCount(stats.contextPoints.toInt())} '
                        'context points',
                  ),
                ],
              ),
            ),
            if (own &&
                stats.nextTier !=
                    ContributorTier.CONTRIBUTOR_TIER_UNSPECIFIED) ...[
              const SizedBox(height: AppSpacing.md),
              _NextTier(stats: stats),
            ],
            if (onViewStories case final open?) ...[
              const SizedBox(height: AppSpacing.sm),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: AppTextAction(
                  key: const ValueKey('full-story-view-notes'),
                  label: 'View stories >',
                  semanticsLabel: 'View your Full Story notes',
                  onPressed: open,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.label, required this.value, this.spoken});

  final String label;
  final String value;

  /// In place of "[label], [value]".
  final String? spoken;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Semantics(
        label: spoken ?? '$label, $value',
        excludeSemantics: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: _pearl(context),
            borderRadius: BorderRadius.circular(AppRadius.thumb),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.smd,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    value,
                    maxLines: 1,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: AppTypeTokens.weightDisplay,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                // Shrinks at large text sizes: a word is never broken.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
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

/// The quiet ground inside the card.
Color _pearl(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? AppPalette.navy
    : AppPalette.pearl;

/// The way to the next tier: how many helpful notes, and the accuracy it takes.
class _NextTier extends StatelessWidget {
  const _NextTier({required this.stats});

  final pb.ContributorStats stats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final need = stats.nextTierHelpfulCount;
    final have = stats.helpfulCount;
    final name = contributorTierLabel(stats.nextTier);
    final accuracy = stats.hasAccuracyPercent()
        ? 'Accuracy ${stats.accuracyPercent}%, needs '
              '${stats.nextTierAccuracyPercent}%'
        : 'Needs ${stats.nextTierAccuracyPercent}% accuracy';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MergeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Next: $name', style: theme.textTheme.labelLarge),
              const SizedBox(height: AppSpacing.xs),
              Text(
                '${have < need ? have : need} of $need helpful notes · '
                '$accuracy',
                key: const ValueKey('full-story-next-tier'),
                style: muted,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        ExcludeSemantics(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            child: LinearProgressIndicator(
              value: need <= 0 ? 0 : (have / need).clamp(0.0, 1.0),
              minHeight: 6,
              color: context.appColors.accentText,
              backgroundColor: theme.colorScheme.onSurface.withValues(
                alpha: 0.08,
              ),
            ),
          ),
        ),
        if (stats.tierPaused) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Your tier is on hold until more of your recent notes are rated '
            'helpful.',
            style: muted,
          ),
        ],
      ],
    );
  }
}

/// The viewer's own profile before their first note.
class FullStoryInvitation extends StatelessWidget {
  const FullStoryInvitation({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      key: const ValueKey('full-story-invitation'),
      decoration: BoxDecoration(
        color: theme.brightness == Brightness.dark
            ? AppPalette.navy2
            : theme.colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(AppRadius.field),
        border: Border.all(
          color: theme.colorScheme.onSurface.withValues(alpha: 0.08),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.smd),
        child: Row(
          children: [
            DzIcon(
              DzIcons.book,
              size: AppIconSize.md,
              color: context.appColors.accentText,
            ),
            const SizedBox(width: AppSpacing.smd),
            Expanded(
              child: Text(
                'Know what a post leaves out? Tap the book under it. The '
                'people you help show here.',
                style: theme.textTheme.bodyMedium,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
