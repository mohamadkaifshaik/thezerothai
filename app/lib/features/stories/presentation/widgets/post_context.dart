import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/states/app_tap_area.dart';
import '../../../../gen/dzeroth/stories/v1/stories.pb.dart' as pb;
import '../../../../gen/dzeroth/stories/v1/stories.pbenum.dart';
import '../../../../shared/widgets/post/card/post_attachment_frame.dart';
import '../../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../data/stories_repository.dart';
import '../../domain/story_labels.dart';
import '../../domain/story_reason.dart';
import '../bloc/full_story_cubit.dart';
import 'full_story_sheet.dart';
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
  });

  final StoriesRepository repository;
  final String postId;
  final pb.StorySummary summary;

  /// Whether the viewer's ratings count: nobody else is asked for one.
  final bool canRate;

  /// The lines of the note that are drawn; all of them when null.
  final int? maxLines;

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
  static String spoken(pb.StorySummary s) {
    final note = s.leadNote;
    return [
      title,
      ?StoryQuickReason.of(note.reason)?.label,
      if (_disputed(s)) 'Disputed',
      if (note.summary.isNotEmpty) note.summary,
      if (note.sourceDomain.isNotEmpty) 'Source: ${note.sourceDomain}',
    ].join('. ');
  }

  static bool _disputed(pb.StorySummary s) =>
      s.status == StoryStatus.STORY_STATUS_DISPUTED;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final note = summary.leadNote;
    final reason = StoryQuickReason.of(note.reason);
    final small = theme.textTheme.bodySmall;
    return Semantics(
      container: true,
      button: true,
      label: '${spoken(summary)}. See full story',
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
