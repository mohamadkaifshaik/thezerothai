import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/app_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/scroll/scroll_constants.dart';
import '../../../core/widgets/states/app_error_view.dart';
import '../../../gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import '../../../shared/format/relative_time.dart';
import '../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../../../shared/widgets/user/user_list_skeleton.dart';
import '../../lists/presentation/widgets/list_unavailable_view.dart'
    show kListOutlinedButtonStyle;
import '../../posts/data/posts_repository.dart';
import '../data/communities_repository.dart';
import 'bloc/community_hidden_posts_cubit.dart';
import 'bloc/community_moderation_cubit.dart';
import 'communities_error_messages.dart';
import 'widgets/community_unavailable_view.dart';
import 'widgets/moderation_log_row.dart'
    show kModerationLogInset, kModerationLogTileSize;

/// What a Hidden posts row shows of its post: the author's handle and the
/// text, or [gone] when the post can no longer be read.
typedef HiddenPostPreview = ({String handle, String text, bool gone});

/// `/communities/:id/hidden-posts`: the posts and replies a moderator hid
/// that are still hidden, the review queue (owner and moderators only; the
/// server answers FORBIDDEN `not_moderator` otherwise, shown as a sentence).
/// 1 `ListHiddenCommunityPosts` per page (ids only); each visible row reads
/// its post once through `GetPost` for the preview (cached for the visit).
/// Restore puts the post back in the Community and takes the row out; a tap
/// opens the post.
class CommunityHiddenPostsScreen extends StatefulWidget {
  const CommunityHiddenPostsScreen({
    super.key,
    required this.communityId,
    this.now,
  });

  final String communityId;

  /// Reference time of the relative times; the clock when null (tests pass one).
  final DateTime? now;

  @override
  State<CommunityHiddenPostsScreen> createState() =>
      _CommunityHiddenPostsScreenState();
}

class _CommunityHiddenPostsScreenState
    extends State<CommunityHiddenPostsScreen> {
  late final CommunityModerationCubit _moderation = CommunityModerationCubit(
    communityId: widget.communityId,
    communities: context.read<CommunitiesRepository>(),
  );
  late final CommunityHiddenPostsCubit _hidden = CommunityHiddenPostsCubit(
    communityId: widget.communityId,
    communities: context.read<CommunitiesRepository>(),
    moderation: _moderation,
  )..load();
  final _scroll = ScrollController();
  final Map<String, Future<HiddenPostPreview>> _previews = {};

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (!_scroll.hasClients) return;
      final p = _scroll.position;
      if (p.maxScrollExtent > 0 &&
          p.pixels >= p.maxScrollExtent * kPrefetchFraction) {
        _hidden.loadMore();
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    _hidden.close();
    _moderation.close();
    super.dispose();
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRouter.communityPath(widget.communityId));
    }
  }

  /// The preview of [postId], read once per visit. A read that fails for any
  /// reason other than NOT_FOUND shows no text (the row still restores).
  Future<HiddenPostPreview> _preview(String postId) =>
      _previews.putIfAbsent(postId, () async {
        final posts = context.read<PostsRepository?>();
        if (posts == null) return (handle: '', text: '', gone: false);
        try {
          final view = await posts.getPost(postId);
          return (
            handle: view.post.author.handle,
            text: view.post.text,
            gone: false,
          );
        } on NotFoundException {
          return (handle: '', text: '', gone: true);
        } on AppException {
          return (handle: '', text: '', gone: false);
        }
      });

  Future<void> _restore(String postId) async {
    final error = await _hidden.restore(postId);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            error == null
                ? 'Restored to the Community.'
                : communitiesErrorMessage(error),
          ),
        ),
      );
  }

  Widget _centered(Widget child) =>
      Center(child: SingleChildScrollView(child: child));

  Widget _body(HiddenPostsState state) {
    final error = state.error;
    if (state.status == HiddenPostsStatus.loading) {
      return const UserListSkeleton(semanticsLabel: 'Loading hidden posts');
    }
    if (state.status == HiddenPostsStatus.error && error != null) {
      if (error is NotFoundException) {
        return _centered(const CommunityUnavailableView());
      }
      if (error is CommunityForbiddenException ||
          error is FeatureDisabledException) {
        return _centered(
          AppEmptyView(
            icon: Icons.lock_outline,
            title: communitiesErrorMessage(error),
          ),
        );
      }
      return _centered(AppErrorView(error: error, onRetry: _hidden.load));
    }
    if (state.posts.isEmpty && !state.hasMore) {
      return RefreshIndicator(
        onRefresh: _hidden.load,
        child: LayoutBuilder(
          builder: (context, c) => SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: c.maxHeight),
              child: const Center(
                child: AppEmptyView(
                  icon: Icons.visibility_outlined,
                  title: 'No hidden posts',
                  subtitle:
                      'Posts and replies a moderator hides show up here, so '
                      'they can be reviewed and restored.',
                ),
              ),
            ),
          ),
        ),
      );
    }
    final now = widget.now ?? DateTime.now();
    final footer =
        state.status == HiddenPostsStatus.loadingMore ||
        state.loadMoreFailed ||
        (state.hasMore && state.posts.isEmpty);
    return RefreshIndicator(
      onRefresh: _hidden.load,
      child: ListView.builder(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: state.posts.length + (footer ? 1 : 0),
        itemBuilder: (context, i) {
          if (i == state.posts.length) {
            if (state.loadMoreFailed) {
              return TextButton(
                onPressed: _hidden.loadMore,
                child: const Text("Couldn't load more. Retry"),
              );
            }
            if (state.status != HiddenPostsStatus.loadingMore) {
              return TextButton(
                onPressed: _hidden.loadMore,
                child: const Text('Load more'),
              );
            }
            return const Padding(
              padding: EdgeInsets.all(AppSpacing.md),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            );
          }
          final post = state.posts[i];
          return BlocBuilder<
            CommunityModerationCubit,
            CommunityModerationState
          >(
            bloc: _moderation,
            buildWhen: (a, b) => a.isBusy(post.postId) != b.isBusy(post.postId),
            builder: (context, mod) => FutureBuilder<HiddenPostPreview>(
              future: _preview(post.postId),
              builder: (context, snap) => HiddenPostRow(
                key: ValueKey('hidden-${post.postId}'),
                post: post,
                preview: snap.data,
                now: now,
                busy: mod.isBusy(post.postId),
                onOpen: () => context.push(AppRouter.postPath(post.postId)),
                onRestore: () => _restore(post.postId),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: AppMainColumn(
          child: Column(
            children: [
              AppBackHeader(title: 'Hidden posts', onBack: _back),
              Expanded(
                child: BlocBuilder<CommunityHiddenPostsCubit, HiddenPostsState>(
                  bloc: _hidden,
                  builder: (context, state) => _body(state),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One hidden post or reply: a tile, "Post by @handle" or "Reply by
/// @handle", two lines of its text, when it was hidden, and Restore. The row
/// opens the post; Restore is its own 48 dp control.
class HiddenPostRow extends StatelessWidget {
  const HiddenPostRow({
    super.key,
    required this.post,
    required this.preview,
    required this.now,
    required this.busy,
    required this.onOpen,
    required this.onRestore,
  });

  final pb.HiddenCommunityPost post;

  /// Null while the post is being read.
  final HiddenPostPreview? preview;
  final DateTime now;
  final bool busy;
  final VoidCallback onOpen;
  final VoidCallback onRestore;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final kind = post.isReply ? 'Reply' : 'Post';
    final p = preview;
    final title = p == null || p.handle.isEmpty
        ? (post.isReply ? 'Hidden reply' : 'Hidden post')
        : '$kind by @${p.handle}';
    final text = p == null
        ? ''
        : p.gone
        ? 'This post is no longer available.'
        : p.text;
    final at = post.hasHiddenAt() ? post.hiddenAt.toDateTime() : null;
    final time = at == null ? '' : 'Hidden ${formatRelativeTime(at, now)}';
    final spoken = at == null
        ? ''
        : 'hidden ${formatRelativeTimeSpoken(at, now)}';
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: context.appColors.hairline)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Semantics(
              button: true,
              label: [
                title,
                if (text.isNotEmpty) text,
                if (spoken.isNotEmpty) spoken,
              ].join(', '),
              excludeSemantics: true,
              child: InkWell(
                onTap: onOpen,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    kModerationLogInset,
                    AppSpacing.smd + 2,
                    AppSpacing.sm,
                    AppSpacing.smd + 2,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: kModerationLogTileSize,
                        height: kModerationLogTileSize,
                        decoration: BoxDecoration(
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.06,
                          ),
                          borderRadius: BorderRadius.circular(AppRadius.tile),
                        ),
                        child: Icon(
                          post.isReply
                              ? Icons.chat_bubble_outline
                              : Icons.visibility_off_outlined,
                          size: AppIconSize.md,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.smd + 2),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                                height: 1.4,
                              ),
                            ),
                            if (text.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                text,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  height: 1.4,
                                  fontStyle: p?.gone == true
                                      ? FontStyle.italic
                                      : null,
                                ),
                              ),
                            ],
                            if (time.isNotEmpty) ...[
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                time,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontWeight: FontWeight.w500,
                                  color: muted,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              0,
              AppSpacing.smd,
              kModerationLogInset,
              0,
            ),
            child: Semantics(
              button: true,
              label: 'Restore ${post.isReply ? 'reply' : 'post'}',
              excludeSemantics: true,
              onTap: busy ? null : onRestore,
              child: OutlinedButton(
                style: kListOutlinedButtonStyle,
                onPressed: busy ? null : onRestore,
                child: const Text('Restore'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
