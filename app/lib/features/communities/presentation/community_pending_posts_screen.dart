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
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../../../shared/widgets/user/user_list_skeleton.dart';
import '../data/communities_repository.dart';
import 'bloc/community_pending_posts_cubit.dart';
import 'communities_error_messages.dart';
import 'widgets/community_unavailable_view.dart';

/// `/communities/:id/pending`: the posts waiting for approval (post approval
/// on), oldest first, for the community's owner and moderators (the server
/// answers FORBIDDEN `not_moderator` to anyone else, shown as a sentence).
/// Each row shows the author and the text, because nobody but the author can
/// open a waiting post. Approve lists it in the community; Decline keeps it
/// off. Both tell the author. A tap on the author opens their profile.
class CommunityPendingPostsScreen extends StatefulWidget {
  const CommunityPendingPostsScreen({
    super.key,
    required this.communityId,
    this.now,
  });

  final String communityId;

  /// Reference time of the relative times; the clock when null (tests pass one).
  final DateTime? now;

  @override
  State<CommunityPendingPostsScreen> createState() =>
      _CommunityPendingPostsScreenState();
}

class _CommunityPendingPostsScreenState
    extends State<CommunityPendingPostsScreen> {
  late final CommunityPendingPostsCubit _pending = CommunityPendingPostsCubit(
    communityId: widget.communityId,
    communities: context.read<CommunitiesRepository>(),
  )..load();
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (!_scroll.hasClients) return;
      final p = _scroll.position;
      if (p.maxScrollExtent > 0 &&
          p.pixels >= p.maxScrollExtent * kPrefetchFraction) {
        _pending.loadMore();
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    _pending.close();
    super.dispose();
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRouter.communityPath(widget.communityId));
    }
  }

  Future<void> _answer(pb.PendingCommunityPost post, {required bool ok}) async {
    final error = ok
        ? await _pending.approve(post.postId)
        : await _pending.decline(post.postId);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            error != null
                ? communitiesErrorMessage(error)
                : ok
                ? 'Post approved. It now shows in the community.'
                : 'Post declined.',
          ),
        ),
      );
  }

  Widget _centered(Widget child) =>
      Center(child: SingleChildScrollView(child: child));

  Widget _body(PendingPostsState state) {
    final error = state.error;
    if (state.status == PendingPostsStatus.loading) {
      return const UserListSkeleton(semanticsLabel: 'Loading posts to review');
    }
    if (state.status == PendingPostsStatus.error && error != null) {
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
      return _centered(AppErrorView(error: error, onRetry: _pending.load));
    }
    if (state.posts.isEmpty && !state.hasMore) {
      return RefreshIndicator(
        onRefresh: _pending.load,
        child: LayoutBuilder(
          builder: (context, c) => SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: c.maxHeight),
              child: const Center(
                child: AppEmptyView(
                  icon: Icons.fact_check_outlined,
                  title: 'Nothing to review',
                  subtitle:
                      'Posts waiting for approval show up here, oldest '
                      'first.',
                ),
              ),
            ),
          ),
        ),
      );
    }
    final now = widget.now ?? DateTime.now();
    final footer =
        state.status == PendingPostsStatus.loadingMore ||
        state.loadMoreFailed ||
        (state.hasMore && state.posts.isEmpty);
    return RefreshIndicator(
      onRefresh: _pending.load,
      child: ListView.builder(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: state.posts.length + (footer ? 1 : 0),
        itemBuilder: (context, i) {
          if (i == state.posts.length) {
            if (state.loadMoreFailed) {
              return TextButton(
                onPressed: _pending.loadMore,
                child: const Text("Couldn't load more. Retry"),
              );
            }
            if (state.status != PendingPostsStatus.loadingMore) {
              return TextButton(
                onPressed: _pending.loadMore,
                child: const Text('Load more'),
              );
            }
            return const Padding(
              padding: EdgeInsets.all(AppSpacing.md),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            );
          }
          final post = state.posts[i];
          final author = post.author;
          return PendingPostRow(
            key: ValueKey('pending-${post.postId}'),
            post: post,
            now: now,
            busy: state.busy.contains(post.postId),
            onOpenAuthor: author.handle.isEmpty
                ? null
                : () => context.push(AppRouter.profilePath(author.handle)),
            onApprove: () => _answer(post, ok: true),
            onDecline: () => _answer(post, ok: false),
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
              AppBackHeader(title: 'Posts to review', onBack: _back),
              Expanded(
                child:
                    BlocBuilder<CommunityPendingPostsCubit, PendingPostsState>(
                      bloc: _pending,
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

/// One waiting post: the author (avatar, name, @handle, when they posted),
/// the text (up to eight lines) and what else it carries, then the two
/// answers, Decline (outlined) and Approve (strong), each a 48 dp pill,
/// under the post on every width.
class PendingPostRow extends StatelessWidget {
  const PendingPostRow({
    super.key,
    required this.post,
    required this.now,
    required this.busy,
    required this.onOpenAuthor,
    required this.onApprove,
    required this.onDecline,
  });

  final pb.PendingCommunityPost post;
  final DateTime now;
  final bool busy;

  /// Null when the author's account is gone (no profile to open).
  final VoidCallback? onOpenAuthor;
  final VoidCallback onApprove;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final author = post.author;
    final known = author.handle.isNotEmpty;
    final name = !known
        ? 'Unavailable account'
        : author.displayName.isNotEmpty
        ? author.displayName
        : author.handle;
    final at = post.hasCreatedAt() ? post.createdAt.toDateTime() : null;
    final when = at == null ? '' : formatRelativeTime(at, now);
    final spokenWhen = at == null ? '' : formatRelativeTimeSpoken(at, now);
    final extras = [
      if (post.isQuote) 'Quote',
      if (post.mediaCount == 1) '1 photo or video',
      if (post.mediaCount > 1) '${post.mediaCount} photos or videos',
    ];
    final person = Semantics(
      button: onOpenAuthor != null,
      label: [
        name,
        if (known) '@${author.handle}',
        if (spokenWhen.isNotEmpty) 'posted $spokenWhen',
      ].join(', '),
      excludeSemantics: true,
      child: InkWell(
        onTap: onOpenAuthor,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSpacing.minTapTarget),
          child: Row(
            children: [
              AppAvatar(url: author.avatarUrl, name: name, radius: 20),
              const SizedBox(width: AppSpacing.smd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      [
                        if (known) '@${author.handle}',
                        if (when.isNotEmpty) when,
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(color: muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final answers = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          button: true,
          label: 'Decline post by $name',
          excludeSemantics: true,
          onTap: busy ? null : onDecline,
          child: AppPillButton(
            label: 'Decline',
            compact: true,
            variant: AppButtonVariant.outline,
            onPressed: busy ? null : onDecline,
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Semantics(
          button: true,
          label: 'Approve post by $name',
          excludeSemantics: true,
          onTap: busy ? null : onApprove,
          child: AppPillButton(
            label: 'Approve',
            compact: true,
            variant: AppButtonVariant.navy,
            onPressed: busy ? null : onApprove,
          ),
        ),
      ],
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: context.appColors.hairline)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            person,
            if (post.text.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                post.text,
                maxLines: 8,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium,
              ),
            ],
            if (extras.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                extras.join(' · '),
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
              ),
            ],
            const SizedBox(height: AppSpacing.xs),
            Align(alignment: Alignment.centerRight, child: answers),
          ],
        ),
      ),
    );
  }
}
