import 'dart:async';

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import '../../../../shared/format/relative_time.dart';
import '../../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../bloc/community_pending_posts_cubit.dart';
import '../communities_error_messages.dart';
import 'manage_list.dart';
import 'manage_post.dart';

/// The posts that wait for a moderator, oldest first. Nobody but the author
/// can open one, so its text stands here. On a wide screen A approves and D
/// declines the first one, so a queue takes seconds.
class ReviewTab extends StatefulWidget {
  const ReviewTab({
    super.key,
    required this.posts,
    required this.everyone,
    this.now,
  });

  final CommunityPendingPostsCubit posts;

  /// Every member's posts wait, not only those of new members.
  final bool everyone;
  final DateTime? now;

  @override
  State<ReviewTab> createState() => _ReviewTabState();
}

class _ReviewTabState extends State<ReviewTab> {
  Future<void> _answer(pb.PendingCommunityPost post, {required bool ok}) async {
    final error = ok
        ? await widget.posts.approve(post.postId)
        : await widget.posts.decline(post.postId);
    if (!mounted) return;
    showAppSnack(
      context,
      error != null
          ? communitiesErrorMessage(error)
          : ok
          ? 'Post approved. It now shows in the community.'
          : 'Post declined.',
    );
  }

  /// A key answers the first post that has no answer on its way.
  void _answerFirst({required bool ok}) {
    final state = widget.posts.state;
    for (final post in state.posts) {
      if (state.busy.contains(post.postId)) continue;
      return unawaited(_answer(post, ok: ok));
    }
  }

  @override
  Widget build(BuildContext context) {
    final keys = MediaQuery.sizeOf(context).width >= AppBreakpoints.desktop;
    final list = BlocBuilder<CommunityPendingPostsCubit, PendingPostsState>(
      bloc: widget.posts,
      builder: (context, state) => ManageList(
        loading: state.status == PendingPostsStatus.loading,
        loadingLabel: 'Loading posts to review',
        error: state.status == PendingPostsStatus.error ? state.error : null,
        empty: const AppEmptyView(
          icon: DzIcons.document,
          title: 'Nothing to review',
          subtitle: 'Posts waiting for approval show up here, oldest first.',
        ),
        onLoad: widget.posts.load,
        onMore: () => unawaited(widget.posts.loadMore()),
        hasMore: state.hasMore,
        loadingMore: state.status == PendingPostsStatus.loadingMore,
        moreFailed: state.loadMoreFailed,
        lead: ManageNote(
          widget.everyone
              ? "Every member's new post waits here."
              : "New members' posts wait here for their first 7 days.",
          trailing: keys ? const _Keys() : null,
        ),
        rows: [
          for (final post in state.posts)
            _row(post, busy: state.busy.contains(post.postId)),
        ],
      ),
    );
    if (!keys) return list;
    return CallbackShortcuts(
      // One press, one post: a key held down must not run through the list.
      bindings: {
        const SingleActivator(
          LogicalKeyboardKey.keyA,
          includeRepeats: false,
        ): () =>
            _answerFirst(ok: true),
        const SingleActivator(
          LogicalKeyboardKey.keyD,
          includeRepeats: false,
        ): () =>
            _answerFirst(ok: false),
      },
      // For the shortcuts alone: Tab goes to the posts.
      child: Focus(autofocus: true, skipTraversal: true, child: list),
    );
  }

  Widget _row(pb.PendingCommunityPost post, {required bool busy}) {
    final now = widget.now ?? DateTime.now();
    final author = post.hasAuthor() ? post.author : null;
    final at = post.hasCreatedAt() ? post.createdAt.toDateTime() : null;
    return ManagePost(
      key: ValueKey('pending-${post.postId}'),
      author: author,
      when: at == null ? '' : formatRelativeTime(at, now),
      spokenWhen: at == null
          ? ''
          : 'posted ${formatRelativeTimeSpoken(at, now)}',
      text: post.text,
      facts: [
        if (post.isQuote) 'Quote',
        if (post.mediaCount == 1) '1 photo or video',
        if (post.mediaCount > 1) '${post.mediaCount} photos or videos',
      ],
      onTap: author == null || author.handle.isEmpty
          ? null
          : () => context.push(AppRouter.profilePath(author.handle)),
      actions: ManageAnswers(
        of: 'post by ${ManagePost.nameOf(author)}',
        busy: busy,
        onApprove: () => _answer(post, ok: true),
        onDecline: () => _answer(post, ok: false),
      ),
    );
  }
}

/// "A Approve, D Decline": the keys of the queue.
class _Keys extends StatelessWidget {
  const _Keys();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      label: 'Press A to approve the first post, D to decline it',
      excludeSemantics: true,
      child: Row(
        spacing: AppSpacing.sm,
        children: [
          for (final (key, what) in const [('A', 'Approve'), ('D', 'Decline')])
            Row(
              spacing: AppSpacing.xs,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(color: context.appColors.uiBorder),
                    borderRadius: BorderRadius.circular(AppRadius.tag),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 7),
                    child: Text(
                      key,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: AppTypeTokens.weightUi,
                      ),
                    ),
                  ),
                ),
                Text(
                  what,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
