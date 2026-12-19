part of 'thread_screen.dart';

// The phone thread's reply section (screen 41): the "Post your reply" box
// under the author's chain, "Replies · N", each reply with who it answers,
// an "On: ..." line for a reply to an earlier post of the chain, and replies
// to a reply indented under it, the first shown and the rest folded.

/// One line of the reply section.
sealed class _ReplyEntry {
  const _ReplyEntry();
}

/// A reply: [nested] when it answers another reply, [contextText] the text
/// of the earlier chain post it answers (top-level replies only).
class _ReplyLine extends _ReplyEntry {
  const _ReplyLine({
    required this.view,
    required this.nested,
    this.contextText,
  });

  final pb.PostView view;
  final bool nested;
  final String? contextText;
}

/// "Show N more replies" under the top-level reply [topId].
class _MoreReplies extends _ReplyEntry {
  const _MoreReplies({
    required this.topId,
    required this.hidden,
    this.loadFromServer = false,
  });

  final String topId;
  final int hidden;
  final bool loadFromServer;
}

/// Inline loading spinner while fetching sub-replies for [topId].
class _LoadingSubReplies extends _ReplyEntry {
  const _LoadingSubReplies({required this.topId});

  final String topId;
}

/// The chain's posts in order, each once (the root and parent may be the
/// same post).
List<pb.PostView> _threadChain(List<pb.PostView> posts) {
  final seen = <String>{};
  return [
    for (final post in posts)
      if (seen.add(post.post.postId)) post,
  ];
}

/// Orders the loaded [replies] into top-level replies with their nested
/// descendants: a top-level reply answers a post of the [chain] (or one that
/// is not loaded); every deeper reply sits under its top-level ancestor. The
/// first descendant shows, the rest fold into "Show N more replies" unless the
/// top-level reply is in [expanded]; replies in [mine] always show and come
/// first, as the design puts the viewer's new reply at the top.
List<_ReplyEntry> _threadReplyEntries({
  required List<pb.PostView> replies,
  required List<pb.PostView> chain,
  required Set<String> mine,
  required Set<String> expanded,
  Map<String, List<pb.PostView>> subReplies = const {},
  Map<String, String> subRepliesNextTokens = const {},
  Set<String> loadingSubReplies = const {},
  bool showContextChip = false,
}) {
  final byId = {for (final r in replies) r.post.postId: r};
  final chainById = {for (final c in chain) c.post.postId: c};
  final firstChainId = chain.isEmpty ? null : chain.first.post.postId;

  String topOf(pb.PostView reply) {
    var current = reply;
    final seen = {current.post.postId};
    while (true) {
      final parent = byId[current.post.replyToPostId];
      if (parent == null || !seen.add(parent.post.postId)) {
        return current.post.postId;
      }
      current = parent;
    }
  }

  final tops = <pb.PostView>[];
  final below = <String, List<pb.PostView>>{};
  for (final reply in replies) {
    final top = topOf(reply);
    if (top == reply.post.postId) {
      tops.add(reply);
    } else {
      (below[top] ??= []).add(reply);
    }
  }
  final ordered = [
    ...tops.where((r) => mine.contains(r.post.postId)),
    ...tops.where((r) => !mine.contains(r.post.postId)),
  ];
  final entries = <_ReplyEntry>[];
  for (final top in ordered) {
    final topId = top.post.postId;
    final parent = showContextChip ? chainById[top.post.replyToPostId] : null;
    final text = parent == null || parent.post.postId == firstChainId
        ? ''
        : parent.post.text.trim();
    entries.add(
      _ReplyLine(
        view: top,
        nested: false,
        contextText: text.isEmpty ? null : text,
      ),
    );
    final localDescendants = below[topId] ?? const <pb.PostView>[];
    final loadedSubs = subReplies[topId] ?? const <pb.PostView>[];
    final seenDesc = <String>{};
    final descendants =
        <pb.PostView>[
          for (final r in localDescendants)
            if (seenDesc.add(r.post.postId)) r,
          for (final r in loadedSubs)
            if (seenDesc.add(r.post.postId)) r,
        ]..sort((a, b) {
          final byTime = a.post.createdAt.toDateTime().compareTo(
            b.post.createdAt.toDateTime(),
          );
          return byTime == 0 ? a.post.postId.compareTo(b.post.postId) : byTime;
        });
    final open = expanded.contains(topId);
    var hidden = 0;
    for (final (i, child) in descendants.indexed) {
      if (open || i == 0 || mine.contains(child.post.postId)) {
        entries.add(_ReplyLine(view: child, nested: true));
      } else {
        hidden++;
      }
    }
    final hasMoreSubs = (subRepliesNextTokens[topId] ?? '').isNotEmpty;
    final directCount = top.post.replyCount.toInt();
    final canFetchSubs =
        top.post.topReplyId.isEmpty && descendants.isEmpty && directCount > 0;
    if (hidden > 0) {
      entries.add(_MoreReplies(topId: topId, hidden: hidden));
    } else if (loadingSubReplies.contains(topId)) {
      entries.add(_LoadingSubReplies(topId: topId));
    } else if (canFetchSubs || hasMoreSubs) {
      entries.add(
        _MoreReplies(
          topId: topId,
          hidden: canFetchSubs ? directCount : 0,
          loadFromServer: true,
        ),
      );
    }
  }
  return entries;
}

/// One reply of the phone thread.
class _ThreadReplyTile extends StatelessWidget {
  const _ThreadReplyTile({
    super.key,
    required this.line,
    required this.sent,
    required this.threadAuthor,
    required this.viewerUserId,
    required this.graphEnabled,
    required this.reportsEnabled,
    required this.engagementEnabled,
    required this.moderation,
    required this.onDelete,
    required this.onRelationship,
    required this.onReply,
  });

  final _ReplyLine line;

  /// The viewer sent this reply from here: tinted, with the "Sent" line.
  final bool sent;
  final bool threadAuthor;
  final String? viewerUserId;
  final bool graphEnabled;
  final bool reportsEnabled;
  final bool engagementEnabled;
  final PostModerationControl? moderation;
  final Future<void> Function(String postId) onDelete;
  final ValueChanged<graph.Relationship> onRelationship;
  final VoidCallback onReply;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    final view = line.view;
    final muted = light
        ? AppPostDetail.mutedLight
        : theme.colorScheme.onSurfaceVariant;
    final accent = light ? AppPalette.tealText : theme.colorScheme.primary;
    final small = AppTextStyles.dzMeta(theme)
        .copyWith(color: muted, letterSpacing: 0);
    final handle = view.post.replyToHandle;
    final contextText = line.contextText;
    final lead = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (handle.isNotEmpty)
          Text.rich(
            TextSpan(
              text: 'Replying to ',
              children: [
                TextSpan(
                  text: '@$handle',
                  style: TextStyle(color: accent, fontWeight: FontWeight.w600),
                ),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: small,
          ),
        if (contextText != null)
          Container(
            key: const ValueKey('reply-context'),
            margin: const EdgeInsets.only(top: 6),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: light
                  ? AppThread.contextChip
                  : theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              'On: “$contextText”',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: small.copyWith(
                color: light ? AppPalette.text2 : theme.colorScheme.onSurface,
              ),
            ),
          ),
      ],
    );
    final statusColor = light ? AppPalette.tealText : theme.colorScheme.primary;
    final status = sent
        ? Semantics(
            liveRegion: true,
            container: true,
            child: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  Container(
                    width: AppThread.statusDot,
                    height: AppThread.statusDot,
                    decoration: BoxDecoration(
                      color: statusColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Sent',
                    style: AppTextStyles.dzFootnote(theme).copyWith(
                      color: statusColor,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0,
                    ),
                  ),
                ],
              ),
            ),
          )
        : null;
    final rawCard = PostCard(
      indentBody: true,
      replyReferenceStyle: true,
      threadReplyStyle: true,
      compactMedia: true,
      nestedReply: line.nested,
      replyLead: lead,
      replyStatus: status,
      view: view,
      threadAuthor: threadAuthor,
      viewerUserId: viewerUserId,
      graphActionsEnabled: graphEnabled,
      reportsEnabled: reportsEnabled,
      engagementEnabled: engagementEnabled,
      moderationControl: moderation,
      onDelete: onDelete,
      onRelationshipChanged: onRelationship,
      onReply: onReply,
    );
    final card = view.hiddenByAuthor
        ? HiddenByAuthorReplyRow(child: rawCard)
        : rawCard;
    final rail = light
        ? AppThread.nestedRail
        : theme.colorScheme.outlineVariant;
    final body = line.nested
        ? Stack(
            children: [
              PositionedDirectional(
                key: const ValueKey('nested-rail'),
                start: AppThread.nestedIndent - 12,
                top: 0,
                bottom: 0,
                width: 2,
                child: ColoredBox(color: rail),
              ),
              Padding(
                padding: const EdgeInsetsDirectional.only(
                  start: AppThread.nestedIndent,
                ),
                child: card,
              ),
            ],
          )
        : card;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: sent
            ? (light
                  ? AppThread.ownReply
                  : theme.colorScheme.primary.withValues(
                      alpha: AppOpacity.rowTint,
                    ))
            : null,
        border: line.nested
            ? null
            : Border(top: BorderSide(color: AppPostDetail.rule(context))),
      ),
      child: InkWell(
        onTap: () {
          final isRoot =
              context
                  .read<ThreadCubit>()
                  .state
                  .focal
                  ?.post
                  .replyToPostId
                  .isEmpty ??
              true;
          final path = AppRouter.postPath(view.post.postId);
          if (isRoot) {
            context.push(path);
          } else {
            context.pushReplacement(path);
          }
        },
        child: body,
      ),
    );
  }
}

/// "Show N more replies" under a top-level reply.
class _ShowMoreReplies extends StatelessWidget {
  const _ShowMoreReplies({
    super.key,
    required this.hidden,
    required this.onTap,
  });

  final int hidden;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    final accent = light ? AppPalette.tealText : theme.colorScheme.primary;
    return InkWell(
      onTap: onTap,
      child: SizedBox(
        height: AppThread.moreHeight,
        child: Padding(
          padding: const EdgeInsetsDirectional.only(
            start: AppThread.moreIndent,
          ),
          child: Row(
            children: [
              ExcludeSemantics(
                child: Container(
                  width: 22,
                  height: 2,
                  margin: const EdgeInsetsDirectional.only(end: 10),
                  color: light
                      ? AppThread.moreLine
                      : theme.colorScheme.outlineVariant,
                ),
              ),
              Text(
                hidden > 0
                    ? 'Show $hidden more ${hidden == 1 ? 'reply' : 'replies'}'
                    : 'Show more replies',
                style: AppTextStyles.dzBody(theme).copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0,
                  color: accent,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
