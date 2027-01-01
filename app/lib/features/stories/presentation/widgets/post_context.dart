import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/states/app_tap_area.dart';
import '../../../../gen/dzeroth/posts/v1/posts.pb.dart' as posts;
import '../../../../gen/dzeroth/stories/v1/stories.pb.dart' as pb;
import '../../../../gen/dzeroth/stories/v1/stories.pbenum.dart';
import '../../../../shared/widgets/post/card/dzeroth_link_card.dart'
    show LinkedPost;
import '../../../../shared/widgets/post/card/post_attachment_frame.dart';
import '../../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../../shared/widgets/primitives/display/app_network_image.dart';
import '../../../../shared/widgets/user/verified_badge.dart';
import '../../data/stories_repository.dart';
import '../../domain/story_labels.dart';
import '../../domain/story_reason.dart';
import '../bloc/full_story_cubit.dart';
import 'full_story_sheet.dart';
import 'quick_full_story_sheet.dart' show StoryAnswerOpener;
import 'story_note_row.dart';

/// Full Story under a post, above its actions: the note most people found
/// helpful, or, before there is one, a line that asks [canRate] accounts to
/// rate what waits. That line never shows a note's words: nobody puts words
/// under a post alone.
///
/// A scam warning draws nothing here (its red pill says it). What the reader
/// does in the sheet it opens shows here at once; new data from the feed
/// replaces that.
class PostContext extends StatefulWidget {
  const PostContext({
    super.key,
    required this.repository,
    required this.postId,
    required this.summary,
    this.canRate = false,
    this.maxLines,
    this.onAnswer,
  });

  final StoriesRepository repository;
  final String postId;
  final pb.StorySummary summary;

  /// Whether the viewer's ratings count: nobody else is asked for one.
  final bool canRate;

  /// The lines of the note that are drawn; all of them when null.
  final int? maxLines;

  /// As [showFullStorySheet]'s.
  final StoryAnswerOpener? onAnswer;

  /// Whether a post with [s] has anything to draw here.
  static bool shows(pb.StorySummary s, {required bool canRate}) =>
      s.storyId.isNotEmpty &&
      !storyIsScam(s) &&
      (s.publishedNodeCount > 0 || (canRate && s.pendingNodeCount > 0));

  @override
  State<PostContext> createState() => _PostContextState();
}

class _PostContextState extends State<PostContext> {
  /// What the sheet left behind, or null before it was opened.
  FullStoryState? _seen;

  @override
  void didUpdateWidget(PostContext old) {
    super.didUpdateWidget(old);
    if (old.summary != widget.summary) _seen = null;
  }

  Future<void> _open({required bool toRate}) async {
    final asked = widget.summary;
    final seen = await showFullStorySheet(
      context,
      repository: widget.repository,
      postId: widget.postId,
      summary: _seen?.summary ?? asked,
      toRate: toRate,
      onAnswer: widget.onAnswer,
    );
    if (!mounted || seen.status != FullStoryStatus.ready) return;
    if (asked == widget.summary) setState(() => _seen = seen);
  }

  @override
  Widget build(BuildContext context) {
    final seen = _seen;
    final summary = seen?.summary ?? widget.summary;
    if (!PostContext.shows(summary, canRate: widget.canRate)) {
      return const SizedBox.shrink();
    }
    if (summary.publishedNodeCount > 0) {
      return Padding(
        padding: const EdgeInsets.only(top: AppSpacing.smd),
        child: StoryLeadCard(
          summary: summary,
          maxLines: widget.maxLines,
          onTap: () => unawaited(_open(toRate: false)),
        ),
      );
    }
    if (seen != null && !seen.leftToRate) return const SizedBox.shrink();
    return _RateInvitation(
      waiting: summary.pendingNodeCount,
      onTap: () => unawaited(_open(toRate: true)),
    );
  }
}

/// The note under a post: why it was added, what it says and where it comes
/// from. One button, which opens the full story.
class StoryLeadCard extends StatelessWidget {
  const StoryLeadCard({
    super.key,
    required this.summary,
    required this.onTap,
    this.maxLines,
  });

  final pb.StorySummary summary;
  final VoidCallback onTap;
  final int? maxLines;

  static const title = 'Readers added context';

  /// The whole card as a screen reader says it.
  static String spoken(pb.StorySummary s, [posts.EmbeddedPost? answer]) {
    final note = s.leadNote;
    return [
      title,
      ?StoryQuickReason.of(note.reason)?.label,
      if (_disputed(s)) 'Disputed',
      if (note.summary.isNotEmpty) note.summary,
      if (answer != null)
        [_nameOf(answer), if (answer.text.isNotEmpty) answer.text].join(', ')
      else if (note.answerPostId.isNotEmpty)
        'A reader answered with a post',
      if (note.sourceDomain.isNotEmpty) 'Source: ${note.sourceDomain}',
    ].join('. ');
  }

  static bool _disputed(pb.StorySummary s) =>
      s.status == StoryStatus.STORY_STATUS_DISPUTED;

  static String _nameOf(posts.EmbeddedPost post) =>
      post.author.displayName.isEmpty
      ? '@${post.author.handle}'
      : post.author.displayName;

  @override
  Widget build(BuildContext context) => summary.leadNote.answerPostId.isEmpty
      ? _card(context)
      : LinkedPost(
          id: summary.leadNote.answerPostId,
          builder: (context, post, {required gone}) =>
              _card(context, answer: post, loading: post == null && !gone),
        );

  /// [answer] is the post that is the note, once it is read; one its reader
  /// may not see leaves only the way to the full story.
  Widget _card(
    BuildContext context, {
    posts.EmbeddedPost? answer,
    bool loading = false,
  }) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final note = summary.leadNote;
    final reason = StoryQuickReason.of(note.reason);
    final small = theme.textTheme.bodySmall;
    return Semantics(
      container: true,
      button: true,
      label: '${spoken(summary, answer)}. See full story',
      excludeSemantics: true,
      onTap: onTap,
      child: PostAttachmentFrame(
        key: const ValueKey('post-context'),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.smd),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // As wide as the post, however short the note.
              const SizedBox(width: double.infinity),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DzIcon(DzIcons.book, size: 18, color: colors.accentText),
                      const SizedBox(width: AppSpacing.actionGap),
                      Flexible(
                        child: Text(
                          title,
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: AppTypeTokens.weightUi,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (reason != null) StoryReasonTag(reason: reason),
                  if (_disputed(summary))
                    const StoryTag(
                      label: 'Disputed',
                      tone: StoryPillTone.disputed,
                    ),
                ],
              ),
              if (note.summary.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.actionGap),
                Text(
                  note.summary,
                  maxLines: maxLines,
                  overflow: maxLines == null ? null : TextOverflow.ellipsis,
                  style: AppTextStyles.dzBody(theme),
                ),
              ],
              if (answer != null || loading) ...[
                const SizedBox(height: AppSpacing.sm),
                _AnswerLine(post: answer, maxLines: maxLines ?? 6),
                const SizedBox(height: 2),
              ],
              const SizedBox(height: AppSpacing.actionGap),
              Text.rich(
                TextSpan(
                  children: [
                    if (note.sourceDomain.isNotEmpty)
                      TextSpan(text: '${note.sourceDomain} · '),
                    TextSpan(
                      text: 'See full story',
                      style: TextStyle(
                        color: colors.accentText,
                        fontWeight: AppTypeTokens.weightUi,
                      ),
                    ),
                  ],
                ),
                style: small?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The post that is the note, small: its first photo (or its author), who
/// wrote it and what it says. The same height while it loads.
class _AnswerLine extends StatelessWidget {
  const _AnswerLine({required this.post, required this.maxLines});

  final posts.EmbeddedPost? post;
  final int maxLines;

  static const _leading = 56.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final post = this.post;
    final photo = post == null || post.media.isEmpty
        ? ''
        : post.media.first.thumbUrl;
    final tick = post == null
        ? null
        : verifiedKindOf(
            brand: post.author.verified,
            subscriber: post.author.subscriptionVerified,
          );
    final nameStyle = theme.textTheme.titleSmall;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: _leading),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox.square(
            dimension: _leading,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.thumb),
              child: post == null
                  ? ColoredBox(color: context.appColors.tealTint)
                  : photo.isNotEmpty
                  ? AppNetworkImage(
                      photo,
                      expand: true,
                      decodeWidth:
                          (_leading *
                                  2 *
                                  MediaQuery.devicePixelRatioOf(context))
                              .round(),
                    )
                  : Center(
                      child: AppAvatar(
                        url: post.author.avatarUrl,
                        radius: _leading / 2,
                        name: StoryLeadCard._nameOf(post),
                      ),
                    ),
            ),
          ),
          const SizedBox(width: AppSpacing.smd),
          Expanded(
            child: post == null
                ? const SizedBox.shrink()
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              StoryLeadCard._nameOf(post),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: nameStyle,
                            ),
                          ),
                          if (tick != null) ...[
                            const SizedBox(width: AppSpacing.xs),
                            VerifiedBadge(kind: tick, nameStyle: nameStyle),
                          ],
                        ],
                      ),
                      if (post.text.isNotEmpty)
                        Text(
                          post.text,
                          maxLines: maxLines,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.dzBody(theme),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// On a post that is somebody's full story and that readers found helpful: the
/// post it quotes shows it, so it says what it became instead of itself again.
class StoryAnswerMark extends StatelessWidget {
  const StoryAnswerMark({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.smd),
      child: MergeSemantics(
        child: Row(
          children: [
            DzIcon(DzIcons.book, size: 18, color: context.appColors.accentText),
            const SizedBox(width: AppSpacing.actionGap),
            Expanded(
              child: Text(
                'Readers found this full story helpful',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "A reader added context. Rate it": one quiet line.
class _RateInvitation extends StatelessWidget {
  const _RateInvitation({required this.waiting, required this.onTap});

  final int waiting;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final said = waiting == 1
        ? 'A reader added context.'
        : 'Readers added $waiting notes.';
    final asked = waiting == 1 ? 'Rate it' : 'Rate them';
    return Semantics(
      container: true,
      button: true,
      label: '$said $asked',
      excludeSemantics: true,
      onTap: onTap,
      child: AppTapArea(
        child: AppInkWell(
          key: const ValueKey('post-context-rate'),
          focusOutset: AppFocusEdge.aroundText,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AppIconSize.actionTarget,
            ),
            child: Row(
              children: [
                DzIcon(DzIcons.book, size: 18, color: colors.accentText),
                const SizedBox(width: AppSpacing.actionGap),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      text: '$said ',
                      children: [
                        TextSpan(
                          text: asked,
                          style: TextStyle(
                            color: colors.accentText,
                            fontWeight: AppTypeTokens.weightUi,
                          ),
                        ),
                      ],
                    ),
                    style: theme.textTheme.bodyMedium?.copyWith(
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
