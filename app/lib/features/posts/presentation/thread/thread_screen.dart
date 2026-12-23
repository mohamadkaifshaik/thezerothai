import '../../../../shared/widgets/primitives/feedback/app_load_more_footer.dart';
import '../../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../../shared/widgets/primitives/feedback/app_spinner.dart';
import '../post_subscription_policy.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/feature_flags/feature_flags.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/storage/app_database.dart';
import '../../../../core/telemetry/usage_reporter.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/states/app_error_view.dart';
import '../../../../core/widgets/shell/app_top_bar.dart';
import '../../../../core/widgets/scroll/scroll_constants.dart';
import '../../../../core/widgets/shell/shell_geometry.dart';
import '../../../engagement/presentation/post_open_recorder.dart';
import '../../../engagement/presentation/bloc/engagement_cubit.dart';
import '../../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../../../../gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import '../../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/post/gates/blocked_post_gate.dart';
import '../../../../shared/widgets/post/card/conversation_row.dart';
import '../../../../shared/widgets/primitives/inputs/character_counter.dart';
import '../../../../shared/widgets/post/pending/pending_post_row.dart';
import '../../../../shared/widgets/post/card/post_card.dart';
import '../../../../shared/widgets/post/card/post_trust_widgets.dart';
import '../../../../shared/widgets/post/menus/post_moderation_control.dart';
import '../../../../shared/widgets/post/card/post_list_skeleton.dart';
import '../../../../shared/widgets/post/gates/unavailable_post_box.dart';
import '../../../communities/data/communities_repository.dart';
import '../../../communities/domain/communities_feature_flag.dart';
import '../../../engagement/domain/engagement_feature_flag.dart';
import '../../../graph/data/graph_repository.dart'
    show GraphRepository, relationshipChangesOf;
import '../../../graph/domain/graph_feature_flag.dart';
import '../../../moderation/domain/reports_feature_flag.dart';
import '../../../notifications/presentation/bloc/push_cubit.dart';
import '../../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../../settings/presentation/bloc/data_usage_cubit.dart';
import '../../data/live_thread_poller.dart';
import '../../../media/domain/media_feature_flag.dart';
import '../../data/posts_repository.dart';
import '../../domain/composer_attachment_rules.dart' show kFeatureGif;
import '../../domain/posts_feature_flag.dart';
import '../../domain/reply_pickers.dart';
import '../../domain/reply_start.dart';
import '../../domain/reply_audience.dart';
import '../../domain/viewer_author_snapshot.dart';
import '../composer/composer_cubit.dart';
import 'thread_cubit.dart';
import '../composer/reply_sender.dart';
import 'thread_moderation_cubit.dart';
import '../composer/composer_screen.dart';
import '../post_error_messages.dart';
import '../drafts/draft_problem_hint.dart';
import '../shared/post_unavailable_view.dart';
import '../../../../core/session/user_ids.dart';
import '../../../../core/widgets/shell/shell_bottom_inset_sliver.dart';
import '../../../../shared/widgets/primitives/buttons/app_back_button.dart';
import '../../../../core/widgets/states/app_tap_area.dart';

part 'thread_context.dart';
part 'thread_footer.dart';
part 'thread_list.dart';
part 'thread_replies_section.dart';
part 'thread_replies_phone.dart';
part 'thread_view.dart';

/// `/post/:id` with FEATURE_REPLIES on: the post, its parent/root context
/// (or "This post is unavailable" tombstones), its replies and an inline
/// reply composer (replies-and-threads).
///
/// - One `GetThread` per open (default page of 10), more replies on demand
///   (scroll near the end or "Show more replies"), pull-to-refresh; no
///   polling.
/// - FEATURE_DISABLED from the server (flag turned off under us) renders
///   [fallbackBuilder], the plain post view, instead of an error.
/// - A new reply is appended from the CreatePost response (no refetch);
///   a failed one keeps its text and shows a snackbar.
/// The communities repository while `communities` is on, else null:
/// a thread never reads it for a caller who cannot see Communities.
CommunitiesRepository? _communitiesRepositoryIfOn(BuildContext context) {
  if (!featureEnabledSnapshot(context, kFeatureCommunities)) return null;
  try {
    return context.read<CommunitiesRepository>();
  } on ProviderNotFoundException {
    return null;
  }
}

/// Back from a post page: the previous page, or Home when there is none (a
/// deep link).
void leavePostScreen(BuildContext context) {
  if (context.canPop()) {
    context.pop();
  } else {
    context.go(AppRouter.homePath);
  }
}

/// Navigates from a reply back to its root post: pops when the root post is
/// immediately below on the router stack, otherwise replaces the current route.
void navigateBackToRootPost(BuildContext context, String rootId) {
  final targetPath = AppRouter.postPath(rootId);
  final router = GoRouter.maybeOf(context);
  final matches = router?.routerDelegate.currentConfiguration.matches;
  if (router != null &&
      router.canPop() &&
      matches != null &&
      matches.length >= 2 &&
      matches[matches.length - 2].matchedLocation == targetPath) {
    context.pop();
    return;
  }
  context.pushReplacement(targetPath);
}

/// Phone header shared by the conversation and the single-post fallback.
class PostPageHeader extends StatelessWidget {
  const PostPageHeader({
    super.key,
    this.threadLength = 0,
    this.authorHandle,
    this.backToRootPostId,
  });

  final int threadLength;
  final String? authorHandle;

  /// When viewing a nested reply/sub-thread, set to the root post id so a
  /// sticky 1-tap "Back to Post" pill jumps straight back to the main post.
  final String? backToRootPostId;

  Widget _backToPostButton(BuildContext context, String rootId) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 170),
      child: AppTapArea(
        child: TextButton.icon(
          key: const ValueKey('back-to-root-post'),
          onPressed: () => navigateBackToRootPost(context, rootId),
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            minimumSize: const Size(0, 36),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          icon: const Icon(Icons.turn_left_rounded, size: 16),
          label: const Text(
            'Back to Post',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final thread = threadLength > 0;
    final rootId = backToRootPostId;
    // [authorHandle] stays for callers; screen 41 names no author here.
    const title = 'Post';
    if (!thread) {
      return AppBackHeader(
        title: title,
        onBack: () => leavePostScreen(context),
        verticalPadding: 10,
        dividerColor: AppPostDetail.rule(context),
        titleContent: Text(title, style: AppTextStyles.dzBackTitle(theme)),
        actions: [
          if (rootId != null && rootId.isNotEmpty)
            _backToPostButton(context, rootId),
        ],
      );
    }
    final light = theme.brightness == Brightness.light;
    final ink = theme.colorScheme.onSurface;
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          style: AppTextStyles.dzBackTitleThread(theme)
              .copyWith(color: ink, letterSpacing: 0),
        ),
        Text(
          'Thread · $threadLength posts',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.dzMeta(theme).copyWith(
            color: light ? AppPostDetail.mutedLight : null,
            height: 16 / 13,
            letterSpacing: 0,
          ),
        ),
      ],
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                AppBackButton(
                  onPressed: () => leavePostScreen(context),
                  icon: DzIcon(
                    Directionality.of(context) == TextDirection.ltr
                        ? DzIcons.back
                        : DzIcons.chevronRight,
                    size: 22,
                    color: ink,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(child: Semantics(header: true, child: heading)),
                if (rootId != null && rootId.isNotEmpty)
                  _backToPostButton(context, rootId),
              ],
            ),
          ),
        ),
        Divider(height: 1, thickness: 1, color: AppPostDetail.rule(context)),
      ],
    );
  }
}

class ThreadScreen extends StatelessWidget {
  const ThreadScreen({
    super.key,
    required this.postId,
    required this.fallbackBuilder,
  });

  final String postId;

  /// The pre-replies post screen, used when replies are unavailable.
  final WidgetBuilder fallbackBuilder;

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      key: ValueKey('thread-$postId'),
      providers: [
        BlocProvider<ThreadCubit>(
          create: (context) {
            GraphRepository? graphRepo;
            try {
              graphRepo = context.read<GraphRepository>();
            } on ProviderNotFoundException {
              graphRepo = null;
            }
            EngagementCubit? engagementCubit;
            try {
              engagementCubit = context.read<EngagementCubit>();
            } on ProviderNotFoundException {
              engagementCubit = null;
            }
            return ThreadCubit(
              postsRepository: context.read<PostsRepository>(),
              postId: postId,
              engagement: engagementCubit,
              relationshipChanges: graphRepo == null
                  ? null
                  : relationshipChangesOf(graphRepo),
              onOpened: postOpenRecorder(context),
            )..load();
          },
        ),
        BlocProvider<ThreadModerationCubit>(
          create: (context) => ThreadModerationCubit(
            communities: _communitiesRepositoryIfOn(context),
          ),
        ),
        BlocProvider<ComposerCubit>(
          create: (context) => ComposerCubit.reply(
            postTextLimit: () => subscriptionPostLimit(context),
            postPolicyChanges: subscriptionPostChanges(context),
            postsRepository: context.read<PostsRepository>(),
            replyToPostId: postId,
            usage: UsageScope.of(context),
            // Bound to the session the thread was opened in: after a
            // sign-out or an account switch the reply bar empties and sends
            // nothing (the thread page itself stays).
            sessionEpoch: context.read<AppDatabase?>()?.sessionEpoch,
          ),
        ),
      ],
      child: _ThreadView(fallbackBuilder: fallbackBuilder),
    );
  }
}
