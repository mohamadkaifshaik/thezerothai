import 'dart:math' as math;

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icon_data.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/stories/v1/stories.pb.dart' as pb;
import '../../../../gen/dzeroth/stories/v1/stories.pbenum.dart';
import '../../../../shared/widgets/post/link_preview/open_link.dart';
import '../../../../shared/widgets/primitives/buttons/app_focus_ring.dart';
import '../../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../../shared/widgets/primitives/feedback/app_skeleton.dart';
import '../../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../../shared/widgets/primitives/layout/app_tab_bar.dart';
import '../../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../data/stories_repository.dart';
import '../../domain/story_labels.dart';
import '../bloc/full_story_cubit.dart';
import 'contributor_badge.dart';
import 'full_story_pill.dart';
import 'quick_full_story_sheet.dart';
import 'story_guards.dart';

/// Opens [postId]'s Full Story: the Timeline (BEFORE / this post / AFTER)
/// and Pending Review, where people rate new notes, with "Add context" at the
/// bottom. [summary] is what the feed already knows; the
/// sheet loads the rest. [pending] opens it on Pending Review.
Future<void> showFullStorySheet(
  BuildContext context, {
  required StoriesRepository repository,
  required String postId,
  required pb.StorySummary summary,
  bool pending = false,
}) {
  // Opened to rate, not to read.
  final recordReads = !pending && storyRewardsOn(context);
  return showAppSheet<void>(
    context: context,
    semanticLabel: 'Full story',
    builder: (_) => BlocProvider(
      create: (_) => FullStoryCubit(
        repository: repository,
        postId: postId,
        storyId: summary.storyId,
        recordReads: recordReads,
        initial: summary,
      )..load(),
      child: FullStorySheet(
        repository: repository,
        postId: postId,
        pending: pending,
      ),
    ),
  );
}

class FullStorySheet extends StatelessWidget {
  const FullStorySheet({
    super.key,
    required this.repository,
    required this.postId,
    this.pending = false,
  });

  final StoriesRepository repository;
  final String postId;

  /// Whether Pending Review shows first.
  final bool pending;

  Future<void> _add(BuildContext context) async {
    final cubit = context.read<FullStoryCubit>();
    final tabs = DefaultTabController.maybeOf(context);
    final r = await showQuickFullStorySheet(
      context,
      repository: repository,
      postId: postId,
      story: cubit.state.summary,
    );
    if (r == null) return;
    cubit.added(r);
    tabs?.animateTo(1);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final height = math.min(MediaQuery.sizeOf(context).height * 0.62, 560.0);
    return BlocConsumer<FullStoryCubit, FullStoryState>(
      listenWhen: (a, b) => b.message != null && a.message != b.message,
      listener: (context, state) {
        showAppSnack(context, state.message!);
        context.read<FullStoryCubit>().messageShown();
      },
      builder: (context, state) {
        final summary = state.summary ?? pb.StorySummary();
        final labels = StoryActLabels.of(summary.storyType);
        return DefaultTabController(
          length: 2,
          initialIndex: pending ? 1 : 0,
          child: Builder(
            builder: (context) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                  ),
                  child: _Header(summary: summary),
                ),
                ListenableBuilder(
                  listenable: DefaultTabController.of(context),
                  builder: (context, _) {
                    final controller = DefaultTabController.of(context);
                    return AppTabBar(
                      semanticLabel: 'Full story',
                      controller: controller,
                      selectedIndex: controller.index,
                      onChanged: controller.animateTo,
                      tabs: [
                        const AppTab(label: 'Timeline'),
                        AppTab(
                          label: state.pending.isEmpty
                              ? 'Pending Review'
                              : 'Pending Review (${state.pending.length})',
                        ),
                      ],
                    );
                  },
                ),
                Flexible(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: height),
                    child: switch (state.status) {
                      FullStoryStatus.loading => const _LoadingNotes(),
                      FullStoryStatus.failed => _Failed(
                        featureOff: state.featureOff,
                        onRetry: context.read<FullStoryCubit>().load,
                      ),
                      FullStoryStatus.ready => TabBarView(
                        children: [
                          _Timeline(state: state, labels: labels),
                          _Pending(state: state, labels: labels),
                        ],
                      ),
                    },
                  ),
                ),
                // A scam warning takes no context.
                if (!state.featureOff && !storyIsScam(summary))
                  Material(
                    color: theme.colorScheme.surface,
                    child: SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.md,
                          AppSpacing.sm,
                          AppSpacing.md,
                          AppSpacing.md,
                        ),
                        child: AppPillButton(
                          key: const ValueKey('full-story-add'),
                          label: 'Add context',
                          icon: DzIcons.plus,
                          stretch: true,
                          onPressed: postId.isEmpty
                              ? null
                              : () => _add(context),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.summary});

  final pb.StorySummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tone = storyPillTone(summary.status);
    final c = storyToneColors(context, tone);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DecoratedBox(
          decoration: ShapeDecoration(
            color: c.bg,
            shape: const StadiumBorder(),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: 2,
            ),
            child: Text(
              storyPillLabel(summary),
              style: theme.textTheme.labelSmall?.copyWith(
                color: c.fg,
                fontWeight: AppTypeTokens.weightUi,
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          storyHeading(summary),
          key: const ValueKey('story-heading'),
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: AppSpacing.sm),
      ],
    );
  }
}

class _Failed extends StatelessWidget {
  const _Failed({required this.featureOff, required this.onRetry});

  final bool featureOff;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            featureOff
                ? "Full Story isn't available right now."
                : "Couldn't load the full story.",
            textAlign: TextAlign.center,
          ),
          if (!featureOff) ...[
            const SizedBox(height: AppSpacing.sm),
            AppPillButton(
              label: 'Retry',
              variant: AppButtonVariant.text,
              onPressed: onRetry,
            ),
          ],
        ],
      ),
    ),
  );
}

class _ActLabel extends StatelessWidget {
  const _ActLabel(this.text, {this.highlight = false});

  final String text;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = highlight
        ? storyToneColors(context, StoryPillTone.verified).fg
        : theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md, bottom: AppSpacing.sm),
      child: Semantics(
        header: true,
        child: Text(
          text,
          style: theme.textTheme.labelSmall?.copyWith(
            color: color,
            letterSpacing: 1.2,
            fontWeight: AppTypeTokens.weightUi,
          ),
        ),
      ),
    );
  }
}

class _Timeline extends StatelessWidget {
  const _Timeline({required this.state, required this.labels});

  final FullStoryState state;
  final StoryActLabels labels;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (state.published.isEmpty) {
      return const AppEmptyView(
        title:
            'Nothing is on the timeline yet. Notes join it once enough people '
            'rate them helpful in Pending Review.',
        centered: true,
      );
    }
    final here = storyToneColors(context, StoryPillTone.verified);
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        0,
        AppSpacing.md,
        AppSpacing.md,
      ),
      children: [
        _ActLabel(labels.before),
        if (state.before.isEmpty)
          const _Quiet('No context before this yet.')
        else
          for (final n in state.before) _NodeCard(node: n, pending: false),
        _ActLabel(labels.here, highlight: true),
        DecoratedBox(
          decoration: BoxDecoration(
            color: here.bg,
            borderRadius: BorderRadius.circular(AppRadius.field),
          ),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.smd),
            child: Row(
              children: [
                DzIcon(DzIcons.mapPin, size: 18, color: here.fg),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    'The post you came from',
                    style: theme.textTheme.bodyMedium?.copyWith(color: here.fg),
                  ),
                ),
              ],
            ),
          ),
        ),
        _ActLabel(labels.after),
        if (state.after.isEmpty)
          const _Quiet('No context after this yet.')
        else
          for (final n in state.after) _NodeCard(node: n, pending: false),
      ],
    );
  }
}

class _Pending extends StatelessWidget {
  const _Pending({required this.state, required this.labels});

  final FullStoryState state;
  final StoryActLabels labels;

  @override
  Widget build(BuildContext context) {
    if (state.pending.isEmpty) {
      return const AppEmptyView(
        title: 'No notes are waiting for review. Add context below.',
        centered: true,
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.md,
      ),
      children: [
        for (final n in state.pending)
          _NodeCard(
            node: n,
            pending: true,
            phaseLabel: proposedLabel(labels.phase(n.phase)),
          ),
      ],
    );
  }
}

/// What the sheet shows while the notes load: the shape of two note cards,
/// announced once as "Loading the full story".
class _LoadingNotes extends StatelessWidget {
  const _LoadingNotes();

  @override
  Widget build(BuildContext context) => AppSkeletonScope(
    key: const ValueKey('story-loading'),
    semanticsLabel: 'Loading the full story',
    child: ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(AppSpacing.md),
      children: [
        for (var i = 0; i < 2; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                AppSkeletonBlock(width: 96, height: 12),
                SizedBox(height: AppSpacing.sm),
                AppSkeletonBlock(height: 14),
                SizedBox(height: AppSpacing.xs),
                FractionallySizedBox(
                  widthFactor: 0.7,
                  child: AppSkeletonBlock(height: 14),
                ),
                SizedBox(height: AppSpacing.sm),
                AppSkeletonBlock(
                  width: 120,
                  height: 28,
                  radius: AppRadius.field,
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

class _Quiet extends StatelessWidget {
  const _Quiet(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
  );
}

class _NodeCard extends StatelessWidget {
  const _NodeCard({required this.node, required this.pending, this.phaseLabel});

  final pb.StoryNode node;
  final bool pending;
  final String? phaseLabel;

  /// The source's address can imitate another site (non-Latin letters or
  /// punycode): the chip says so, and opening it asks first.
  bool get _lookalike {
    final uri = Uri.tryParse(node.sourceUrl);
    return uri != null && LinkDestination.of(uri.host).lookalike;
  }

  Future<void> _openSource(BuildContext context) async {
    final uri = Uri.tryParse(node.sourceUrl);
    if (uri == null || !(uri.scheme == 'https' || uri.scheme == 'http')) {
      return;
    }
    if (LinkDestination.of(uri.host).lookalike) {
      // Published or not: a look-alike address is named and confirmed first.
      if (!await confirmLookalikeSource(context, uri)) return;
    } else if (node.status != StoryNodeStatus.STORY_NODE_STATUS_PUBLISHED) {
      if (!await confirmUnreviewedSource(context, uri)) return;
    }
    if (context.mounted) await openExternalLink(context, uri);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cubit = context.read<FullStoryCubit>();
    final held =
        node.status == StoryNodeStatus.STORY_NODE_STATUS_FLAGGED_FOR_REVIEW;
    final canReport = !node.authoredByViewer && !node.reportedByViewer;
    return Card(
      key: ValueKey('story-node-${node.nodeId}'),
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.smd,
          AppSpacing.smd,
          AppSpacing.xs,
          AppSpacing.smd,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (phaseLabel != null)
                  Text(
                    phaseLabel!,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      letterSpacing: 1.1,
                    ),
                  ),
                if (held) ...[
                  if (phaseLabel != null) const SizedBox(width: AppSpacing.sm),
                  Text(
                    'Held for review',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: storyToneColors(
                        context,
                        StoryPillTone.developing,
                      ).fg,
                    ),
                  ),
                ],
                const Spacer(),
                if (canReport)
                  AppIconButton(
                    key: ValueKey('story-report-${node.nodeId}'),
                    icon: DzIcons.flag,
                    tooltip: 'Report this note',
                    onPressed: () async {
                      if (await confirmReportNote(context)) {
                        await cubit.report(node.nodeId);
                      }
                    },
                  )
                else if (node.reportedByViewer)
                  Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.sm),
                    child: Text('Reported', style: theme.textTheme.labelSmall),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.sm),
              child: Text(node.summary, style: theme.textTheme.bodyMedium),
            ),
            if (!pending) _Byline(node: node),
            const SizedBox(height: AppSpacing.sm),
            _SourceTag(linked: node.sourceUrl.isNotEmpty),
            if (node.sourceUrl.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xs),
              AppFocusRing(
                child: ActionChip(
                  key: ValueKey('story-source-${node.nodeId}'),
                  avatar: _lookalike
                      ? DzIcon(
                          DzIcons.warning,
                          key: ValueKey(
                            'story-source-lookalike-${node.nodeId}',
                          ),
                          size: 16,
                          color: theme.colorScheme.error,
                          semanticLabel: 'Address can imitate another site',
                        )
                      : const DzIcon(DzIcons.link, size: 16),
                  label: ConstrainedBox(
                    // A long host ends in an ellipsis instead of running off a
                    // 320 dp screen; the full address is the tooltip.
                    constraints: const BoxConstraints(maxWidth: 220),
                    child: Text(
                      sourceChipLabel(node),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  tooltip: node.sourceUrl,
                  onPressed: () => _openSource(context),
                ),
              ),
            ],
            if (pending) ...[
              const SizedBox(height: AppSpacing.sm),
              if (node.authoredByViewer)
                Text(
                  'Your note. Others rate it.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                )
              else if (!held)
                _VoteRow(node: node),
            ] else if (node.helpfulCount > 0) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                '${node.helpfulCount} rated helpful',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Whether a note cites something: raters weigh one that does not more
/// carefully (and it needs more of them).
class _SourceTag extends StatelessWidget {
  const _SourceTag({required this.linked});

  final bool linked;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = linked
        ? context.appColors.accentText
        : theme.colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        DzIcon(
          linked ? DzIcons.checkCircle : DzIcons.info,
          size: 14,
          color: color,
        ),
        const SizedBox(width: AppSpacing.xs),
        Flexible(
          child: Text(
            linked ? 'Source linked' : 'No link attached',
            style: theme.textTheme.labelMedium?.copyWith(color: color),
          ),
        ),
      ],
    );
  }
}

/// Who a published note is from: its author when they chose to be named, else
/// a community member.
class _Byline extends StatelessWidget {
  const _Byline({required this.node});

  final pb.StoryNode node;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xs, right: AppSpacing.sm),
      child: node.hasAuthor()
          ? Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('Context by @${node.author.handle}', style: style),
                if (node.authorTier !=
                    ContributorTier.CONTRIBUTOR_TIER_UNSPECIFIED)
                  ContributorBadge(tier: node.authorTier, compact: true),
              ],
            )
          : Text(
              node.authoredByViewer
                  ? 'Your note, shown without your name'
                  : 'Context by a community member',
              style: style,
            ),
    );
  }
}

class _VoteRow extends StatelessWidget {
  const _VoteRow({required this.node});

  final pb.StoryNode node;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<FullStoryCubit>();
    Widget button(StoryVote v, String label, int count, DzIconData icon) {
      final selected = node.viewerVote == v;
      final key = ValueKey('vote-${v.name}-${node.nodeId}');
      void tap() => cubit.vote(node.nodeId, v);
      final votes = count == 1 ? '1 vote' : '$count votes';
      return Semantics(
        selected: selected,
        button: true,
        label: 'Rate $label, $votes${selected ? ', your rating' : ''}',
        onTap: tap,
        excludeSemantics: true,
        child: selected
            ? AppPillButton(
                key: key,
                label: '$label · $count',
                variant: AppButtonVariant.navy,
                icon: icon,
                onPressed: tap,
              )
            : AppPillButton(
                key: key,
                label: '$label · $count',
                variant: AppButtonVariant.outline,
                icon: icon,
                onPressed: tap,
              ),
      );
    }

    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xs,
      children: [
        button(
          StoryVote.STORY_VOTE_HELPFUL,
          'Helpful',
          node.helpfulCount,
          DzIcons.thumbUp,
        ),
        button(
          StoryVote.STORY_VOTE_UNHELPFUL,
          'Not Helpful',
          node.unhelpfulCount,
          DzIcons.thumbDown,
        ),
        button(
          StoryVote.STORY_VOTE_NO_CONTEXT_NEEDED,
          'No Context Needed',
          node.noContextNeededCount,
          DzIcons.ban,
        ),
      ],
    );
  }
}
