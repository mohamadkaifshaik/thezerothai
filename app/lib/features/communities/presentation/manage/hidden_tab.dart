import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../core/router/app_router.dart';
import '../../../../gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import '../../../../gen/dzeroth/posts/v1/posts.pb.dart' as posts_pb;
import '../../../../shared/format/relative_time.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../posts/data/posts_repository.dart';
import '../../data/communities_repository.dart';
import '../bloc/community_hidden_posts_cubit.dart';
import '../bloc/community_moderation_cubit.dart';
import '../communities_error_messages.dart';
import 'manage_list.dart';
import 'manage_post.dart';

/// The posts and replies a moderator hid that are still hidden, each with who
/// hid it and why, and Restore. The server lists ids: a row reads its post
/// once per visit.
class HiddenTab extends StatefulWidget {
  const HiddenTab({
    super.key,
    required this.communityId,
    required this.viewerUserId,
    this.now,
  });

  final String communityId;
  final String? viewerUserId;
  final DateTime? now;

  @override
  State<HiddenTab> createState() => _HiddenTabState();
}

class _HiddenTabState extends State<HiddenTab> {
  late final CommunityModerationCubit _moderation = CommunityModerationCubit(
    communityId: widget.communityId,
    communities: context.read<CommunitiesRepository>(),
  );
  late final CommunityHiddenPostsCubit _hidden = CommunityHiddenPostsCubit(
    communityId: widget.communityId,
    communities: context.read<CommunitiesRepository>(),
    moderation: _moderation,
  )..load();

  /// Each post as read, by id. Null: it can no longer be read.
  final Map<String, Future<posts_pb.Post?>> _posts = {};

  @override
  void dispose() {
    unawaited(_hidden.close());
    unawaited(_moderation.close());
    super.dispose();
  }

  /// The post, null when it is gone. A read that fails says nothing about it:
  /// the row still restores, and the next build of the list reads it again.
  Future<posts_pb.Post?> _read(String postId) =>
      _posts.putIfAbsent(postId, () async {
        final posts = context.read<PostsRepository?>();
        if (posts == null) return posts_pb.Post();
        try {
          return (await posts.getPost(postId)).post;
        } on NotFoundException {
          return null;
        } on AppException {
          unawaited(_posts.remove(postId));
          rethrow;
        }
      });

  Future<void> _restore(String postId) async {
    final error = await _hidden.restore(postId);
    if (!mounted) return;
    showAppSnack(
      context,
      error == null
          ? 'Restored to the community.'
          : communitiesErrorMessage(error),
    );
  }

  /// "Hidden by Meera: Rule 2, Show the page".
  String _why(pb.HiddenCommunityPost post) {
    final by = post.hiddenByDeleted
        ? ' by a deleted account'
        : !post.hasHiddenBy()
        ? ''
        : post.hiddenBy.userId == widget.viewerUserId
        ? ' by you'
        : ' by ${ManagePost.nameOf(post.hiddenBy)}';
    final reason = post.reason.isEmpty ? '' : ': ${post.reason}';
    return '${post.isReply ? 'Reply hidden' : 'Hidden'}$by$reason';
  }

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<CommunityHiddenPostsCubit, HiddenPostsState>(
        bloc: _hidden,
        builder: (context, state) => ManageList(
          loading: state.status == HiddenPostsStatus.loading,
          loadingLabel: 'Loading hidden posts',
          error: state.status == HiddenPostsStatus.error ? state.error : null,
          empty: const AppEmptyView(
            icon: DzIcons.eye,
            title: 'No hidden posts',
            subtitle:
                'Posts and replies a moderator hides show up here, so they '
                'can be reviewed and restored.',
          ),
          onLoad: _hidden.load,
          onMore: () => unawaited(_hidden.loadMore()),
          hasMore: state.hasMore,
          loadingMore: state.status == HiddenPostsStatus.loadingMore,
          moreFailed: state.loadMoreFailed,
          lead: const ManageNote(
            'Only moderators see these. The author can still see their own '
            'post.',
          ),
          rows: [for (final post in state.posts) _row(post)],
        ),
      );

  Widget _row(pb.HiddenCommunityPost hidden) {
    final now = widget.now ?? DateTime.now();
    final id = hidden.postId;
    final at = hidden.hasHiddenAt() ? hidden.hiddenAt.toDateTime() : null;
    return FutureBuilder<posts_pb.Post?>(
      key: ValueKey('hidden-$id'),
      future: _read(id),
      builder: (context, read) {
        final gone =
            read.connectionState == ConnectionState.done &&
            read.data == null &&
            !read.hasError;
        final post = read.data;
        return ManagePost(
          author: post != null && post.hasAuthor() ? post.author : null,
          when: at == null ? '' : formatRelativeTime(at, now),
          spokenWhen: at == null
              ? ''
              : 'hidden ${formatRelativeTimeSpoken(at, now)}',
          text: gone
              ? 'This post is no longer available.'
              : read.hasError
              ? "Couldn't load this post."
              : post?.text ?? '',
          why: _why(hidden),
          onTap: gone ? null : () => context.push(AppRouter.postPath(id)),
          actions:
              BlocSelector<
                CommunityModerationCubit,
                CommunityModerationState,
                bool
              >(
                bloc: _moderation,
                selector: (state) => state.isBusy(id),
                builder: (context, busy) => AppPillButton(
                  label: 'Restore',
                  semanticsLabel:
                      'Restore ${hidden.isReply ? 'reply' : 'post'}',
                  icon: DzIcons.undo,
                  compact: true,
                  variant: AppButtonVariant.outline,
                  onPressed: busy ? null : () => _restore(id),
                ),
              ),
        );
      },
    );
  }
}
