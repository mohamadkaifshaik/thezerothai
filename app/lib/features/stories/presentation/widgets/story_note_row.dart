import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/stories/v1/stories.pb.dart' as pb;
import '../../../../gen/dzeroth/stories/v1/stories.pbenum.dart';
import '../../../../shared/format/relative_time.dart';
import '../../../../shared/widgets/post/card/dzeroth_link_card.dart'
    show LinkedPost;
import '../../../../shared/widgets/post/card/embedded_post_card.dart';
import '../../../../shared/widgets/post/card/post_attachment_frame.dart';
import '../../../../shared/widgets/post/gates/unavailable_post_box.dart';
import '../../../../shared/widgets/post/link_preview/open_link.dart';
import '../../../../shared/widgets/primitives/buttons/app_more_button.dart';
import '../../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../../shared/widgets/primitives/layout/app_menu_item_row.dart';
import '../../../../shared/widgets/primitives/layout/fair_row.dart';
import '../../../../shared/widgets/user/verified_badge.dart';
import '../../domain/story_labels.dart';
import '../../domain/story_reason.dart';
import 'contributor_badge.dart';
import 'full_story_pill.dart';
import 'story_guards.dart';
import 'story_rating_row.dart';

/// One note, laid out like a post in the feed: who and when, why it was added,
/// what it says, its source and the row that rates it. Report is in its menu.
class StoryNoteRow extends StatelessWidget {
  const StoryNoteRow({
    super.key,
    required this.node,
    required this.onRate,
    required this.onReport,
    this.now,
  });

  final pb.StoryNode node;
  final ValueChanged<StoryVote> onRate;

  /// Called once the reader confirmed the report.
  final VoidCallback onReport;
  final DateTime? now;

  bool get _published =>
      node.status == StoryNodeStatus.STORY_NODE_STATUS_PUBLISHED;
  bool get _held =>
      node.status == StoryNodeStatus.STORY_NODE_STATUS_FLAGGED_FOR_REVIEW;

  /// Where a note stands when nobody can rate it here ('' for nothing to add),
  /// or null where the reader can.
  String? get _standing {
    if (_held) return 'Many ratings came at once. On hold for about an hour.';
    if (!node.authoredByViewer) return null;
    if (!_published) {
      return node.answerPostId.isEmpty
          ? 'Others rate your note.'
          : 'Others rate your post.';
    }
    return [
      if (node.helpfulCount > 0) '${node.helpfulCount} rated helpful',
      if (!node.hasAuthor() && node.answerPostId.isEmpty)
        'Shown without your name',
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final standing = _standing;
    return Padding(
      key: ValueKey('story-node-${node.nodeId}'),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Header(node: node, now: now ?? DateTime.now(), onReport: onReport),
          _Labels(node: node),
          if (node.answerPostId.isNotEmpty)
            _Answer(node: node)
          else ...[
            Text(node.summary, style: AppTextStyles.dzBody(theme)),
            const SizedBox(height: AppSpacing.sm),
          ],
          if (node.answerPostId.isEmpty || node.sourceUrl.isNotEmpty)
            _Source(node: node),
          if (standing == null)
            StoryRatingRow(node: node, onRate: onRate)
          else if (standing.isEmpty)
            const SizedBox(height: AppSpacing.smd)
          else
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.smd),
              child: Text(
                standing,
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
              ),
            ),
        ],
      ),
    );
  }
}

/// The author when they chose to be named and the note is published, else a
/// community member; the time; and the note's menu.
class _Header extends StatelessWidget {
  const _Header({
    required this.node,
    required this.now,
    required this.onReport,
  });

  final pb.StoryNode node;
  final DateTime now;
  final VoidCallback onReport;

  static const _avatar = 36.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final muted = AppTextStyles.dzBody(theme)
        .copyWith(color: theme.colorScheme.onSurfaceVariant);
    // A post says itself who wrote it.
    final answer = node.answerPostId.isNotEmpty;
    final author = node.hasAuthor() && !answer ? node.author : null;
    final name = answer
        ? (node.authoredByViewer ? 'Your post' : "A reader's post")
        : author == null
        ? (node.authoredByViewer ? 'Your note' : 'Community member')
        : author.displayName.isEmpty
        ? '@${author.handle}'
        : author.displayName;
    final tick = author == null
        ? null
        : verifiedKindOf(
            brand: author.verified,
            subscriber: author.subscriptionVerified,
          );
    final time = node.hasCreatedAt()
        ? formatRelativeTime(node.createdAt.toDateTime(), now)
        : '';
    final handle = author != null && author.displayName.isNotEmpty
        ? '@${author.handle}'
        : '';
    final nameStyle = theme.textTheme.titleSmall;
    return Row(
      children: [
        if (author != null)
          AppAvatar(
            url: author.avatarUrl,
            radius: _avatar / 2,
            name: author.displayName.isEmpty
                ? author.handle
                : author.displayName,
          )
        else
          DecoratedBox(
            decoration: ShapeDecoration(
              color: colors.tealTint,
              shape: const CircleBorder(),
            ),
            child: SizedBox.square(
              dimension: _avatar,
              child: Center(
                child: DzIcon(DzIcons.book, size: 18, color: colors.accentText),
              ),
            ),
          ),
        const SizedBox(width: 10),
        Expanded(
          // As a feed post's: a name is never cut while the line has room.
          child: FairRow(
            keep: {if (time.isNotEmpty) (handle.isEmpty ? 1 : 2): .5},
            children: [
              Flexible(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: nameStyle,
                ),
              ),
              if (tick != null) ...[
                const SizedBox(width: AppSpacing.xs),
                VerifiedBadge(kind: tick, nameStyle: nameStyle),
              ],
              const SizedBox(width: AppSpacing.actionGap),
              for (final (i, part) in [
                if (handle.isNotEmpty) handle,
                if (time.isNotEmpty) time,
              ].indexed) ...[
                if (i > 0) Text(' · ', style: muted),
                Flexible(
                  child: Text(
                    part,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: muted,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (node.reportedByViewer)
          Text('Reported', style: theme.textTheme.labelSmall)
        else if (!node.authoredByViewer)
          AppMoreButton<int>(
            key: ValueKey('story-more-${node.nodeId}'),
            tooltip: 'More about this note',
            muted: true,
            onSelected: (_) => unawaited(_report(context)),
            itemBuilder: (_) => [
              PopupMenuItem(
                key: ValueKey('story-report-${node.nodeId}'),
                value: 0,
                child: const AppMenuItemRow(
                  icon: DzIcons.flag,
                  label: 'Report this note',
                  destructive: true,
                ),
              ),
            ],
          ),
      ],
    );
  }

  Future<void> _report(BuildContext context) async {
    if (await confirmReportNote(context)) onReport();
  }
}

/// The post that is the note, as a quote would show it; a tap opens it.
class _Answer extends StatelessWidget {
  const _Answer({required this.node});

  final pb.StoryNode node;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 2, bottom: AppSpacing.sm),
    child: LinkedPost(
      id: node.answerPostId,
      builder: (context, post, {required gone}) => post != null
          ? EmbeddedPostCard(
              embedded: post,
              spokenAs: 'Post',
              maxTextLines: 12,
              onTap: () => context.push(AppRouter.postPath(node.answerPostId)),
            )
          : UnavailablePostBox(
              message: gone ? "This post isn't available" : 'Loading the post…',
            ),
    ),
  );
}

/// Why the note was added, and its author's tier.
class _Labels extends StatelessWidget {
  const _Labels({required this.node});

  final pb.StoryNode node;

  @override
  Widget build(BuildContext context) {
    final reason = StoryQuickReason.of(node.reason);
    final tier = node.authorTier;
    final tiered =
        node.hasAuthor() &&
        tier != ContributorTier.CONTRIBUTOR_TIER_UNSPECIFIED;
    if (reason == null && !tiered) {
      return const SizedBox(height: AppSpacing.xs);
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.actionGap),
      child: Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (reason != null) StoryReasonTag(reason: reason),
          if (tiered) ContributorBadge(tier: tier, compact: true),
        ],
      ),
    );
  }
}

/// A note's reason in a small tinted pill. Community-rated, so it never uses
/// the red of a scam warning, which only dzeroth's team sets.
class StoryReasonTag extends StatelessWidget {
  const StoryReasonTag({super.key, required this.reason});

  final StoryQuickReason reason;

  @override
  Widget build(BuildContext context) => StoryTag(
    label: reason.label,
    tone: reason == StoryQuickReason.laterUpdate
        ? StoryPillTone.verified
        : StoryPillTone.developing,
  );
}

/// A word about a note or its story, in a small pill tinted by [tone].
class StoryTag extends StatelessWidget {
  const StoryTag({super.key, required this.label, required this.tone});

  final String label;
  final StoryPillTone tone;

  @override
  Widget build(BuildContext context) {
    final c = storyToneColors(context, tone);
    return DecoratedBox(
      decoration: ShapeDecoration(color: c.bg, shape: const StadiumBorder()),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: 2,
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelSmall
              ?.copyWith(color: c.fg, fontWeight: AppTypeTokens.weightUi),
        ),
      ),
    );
  }
}

/// What the note cites: the site, or that it cites nothing (raters weigh such
/// a note more carefully, and it needs more of them).
class _Source extends StatelessWidget {
  const _Source({required this.node});

  final pb.StoryNode node;

  /// The source's address can imitate another site (non-Latin letters or
  /// punycode): the row says so, and opening it asks first.
  bool get _lookalike {
    final uri = Uri.tryParse(node.sourceUrl);
    return uri != null && LinkDestination.of(uri.host).lookalike;
  }

  Future<void> _open(BuildContext context) async {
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
    final colors = context.appColors;
    final muted = theme.colorScheme.onSurfaceVariant;
    if (node.sourceUrl.isEmpty) {
      return Row(
        children: [
          DzIcon(DzIcons.info, size: 14, color: muted),
          const SizedBox(width: AppSpacing.xs),
          Flexible(
            child: Text(
              'No link attached',
              style: theme.textTheme.bodySmall?.copyWith(color: muted),
            ),
          ),
        ],
      );
    }
    final label = sourceChipLabel(node);
    void open() => unawaited(_open(context));
    return Tooltip(
      message: node.sourceUrl,
      excludeFromSemantics: true,
      child: Semantics(
        link: true,
        label: [
          'Source: $label',
          if (_lookalike) 'Address can imitate another site',
        ].join('. '),
        onTap: open,
        excludeSemantics: true,
        child: PostAttachmentFrame(
          key: ValueKey('story-source-${node.nodeId}'),
          onTap: open,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AppSpacing.minTapTarget,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.smd,
                vertical: AppSpacing.sm,
              ),
              child: Row(
                children: [
                  if (_lookalike)
                    DzIcon(
                      DzIcons.warning,
                      key: ValueKey('story-source-lookalike-${node.nodeId}'),
                      size: 18,
                      color: theme.colorScheme.error,
                    )
                  else
                    DzIcon(DzIcons.link, size: 18, color: colors.accentText),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.dzButtonS(theme),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
