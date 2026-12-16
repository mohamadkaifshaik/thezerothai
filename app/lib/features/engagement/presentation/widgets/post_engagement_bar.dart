import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/feature_flags/feature_flags.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/share/share_links.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/engagement/v1/engagement.pbenum.dart'
    show ShareChannel;
import '../../../../gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import '../../../../gen/dzeroth/posts/v1/posts.pbenum.dart'
    as pbenum
    show Visibility;
import '../../../../gen/dzeroth/posts/v1/posts.pbenum.dart' show PostKind;
import '../../../../shared/widgets/post/card/post_action_bar.dart';
import '../../../../shared/widgets/post/menus/post_share_menu.dart';
import '../../../../shared/widgets/post/card/post_views_stat.dart';
import '../../../messages/domain/share_post_target.dart';
import '../../../messages/presentation/share_post_picker.dart';
import '../../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../../posts/domain/posts_feature_flag.dart';
import '../../../posts/domain/reply_audience.dart';
import '../../../posts/presentation/quote_gate.dart';
import '../../domain/bookmarks_feature_flag.dart';
import '../../domain/engagement_entry.dart';
import '../../domain/share_count_feature_flag.dart';
import '../bloc/bookmarks_cubit.dart';
import '../bloc/bookmarks_state.dart';
import '../bloc/engagement_cubit.dart';
import '../bloc/engagement_state.dart';
import '../engagement_error_messages.dart';
import 'repost_sheet.dart';
import '../../../../core/session/user_ids.dart';

/// The frozen snapshot a quote of [view] previews: the original for a REPOST
/// row (quoting a repost quotes its original), else the post. An article
/// post keeps its article, so the preview is its card and not a bare cover
/// (the server's snapshot carries it too).
pb.EmbeddedPost quotePreviewOf(pb.PostView view) {
  final post = view.post;
  if (post.kind == PostKind.POST_KIND_REPOST && post.hasEmbedded()) {
    return post.embedded;
  }
  return pb.EmbeddedPost(
    postId: post.postId,
    author: post.author,
    text: post.text,
    media: post.media,
    article: post.hasArticle() ? post.article : null,
    createdAt: post.hasCreatedAt() ? post.createdAt : null,
  );
}

/// The reply / repost / like row of one post, driven by the session's
/// [EngagementCubit]. Nothing is held here: taps call the
/// cubit, which applies the change at once and rolls it back on failure.
///
/// - Acts on [engagementTargetId]: the original for a REPOST row.
/// - Rebuilds only when the entry of that one target changes, so a like
///   rebuilds one card, not the list. A cubit entry older than the row (the
///   feed refreshed since) is ignored: the newer server data wins.
/// - Reply opens the post (its thread has the composer) and is offered only
///   with the `replies` sub-feature and [showReply]; Share opens the
///   share menu for the target's link and needs a `ShareLinksScope` above (no
///   scope, no Share; no RPC either way); Quote is in the repost sheet when
///   [quoteCreationAllowed] (`engagement` + `quotes` in the flag set, and no
///   remembered server FEATURE_DISABLED for `quotes`).
/// - A failed action shows one snackbar (from the card of that target),
///   with typed wording; it never auto-retries.
class PostEngagementBar extends StatelessWidget {
  const PostEngagementBar({
    super.key,
    required this.view,
    this.showReply = true,
    this.onQuote,
    this.bookmarkEnabled,
    this.onReply,
    this.focal = false,
    this.iconSize = AppIconSize.postAction,
    this.style = PostActionBarStyle.feed,
    this.layout = PostActionBarLayout.compact,
    this.showCounts = true,
    this.showFocalSummary = false,
    this.postDetailReferenceStyle = false,
    this.shareUrl,
    this.onBeforeShare,
  });

  /// Runs when Share or Repost is tapped, before its menu opens. The post
  /// card passes the Full Story nudge here; it never stops the share.
  final VoidCallback? onBeforeShare;

  /// The link Share copies and shares; null is the post's own link. The
  /// article reader passes the article's link. "Send in a message" always
  /// sends the post.
  final String? shareUrl;

  /// How the actions sit in the row (see [PostActionBarLayout]).
  final PostActionBarLayout layout;

  /// Draw the counts beside the glyphs (see [PostActionBar.showCounts]).
  final bool showCounts;

  /// The mobile post detail puts totals above the action icons.
  final bool showFocalSummary;
  final bool postDetailReferenceStyle;

  /// The look of the row (see [PostActionBarStyle]); the feed keeps its own.
  final PostActionBarStyle style;

  /// What Reply does. Null (the default) opens the post; the opened post
  /// passes a callback that focuses its reply composer.
  final VoidCallback? onReply;

  /// The opened post's row: no views stat (they sit beside its timestamp).
  final bool focal;
  final double iconSize;

  final pb.PostView view;

  /// Whether the bookmark icon exists. Null (the default) follows the
  /// `bookmarks` flag of the caller; the Bookmarks screen passes true so a
  /// user dropped from the allowlist can still remove what they saved
  /// (Remove needs the flag only "not globally off").
  final bool? bookmarkEnabled;

  /// Offer Reply (opens the post, or runs [onReply]). The post screen turns
  /// it off for the open post only while it has no reply composer.
  final bool showReply;

  /// Opens the quote composer for [view]. Defaults to `/compose?quote=<id>`
  /// with the preview as `extra`.
  final VoidCallback? onQuote;

  @override
  Widget build(BuildContext context) {
    final target = engagementTargetId(view.post);
    if (target.isEmpty) return const SizedBox.shrink();
    final cubit = context.read<EngagementCubit>();
    final shown = EngagementEntry.fromView(view);
    final replies =
        showReply && isFeatureEnabled(context, kPostsSubFeatureReplies);
    // The server says this viewer may not reply: the button stays,
    // disabled, with a why-less hint. Advisory only (I-4): UNSPECIFIED and
    // UNKNOWN stay enabled, and a server refusal still shows its own message.
    final replyBlocked = replies && replyKnownNotAllowed(view);
    final flagOn = isFeatureEnabled(context, kFeatureBookmarks);
    final bookmarksOn = bookmarkEnabled ?? flagOn;
    // A private community's post stays in the community: the server refuses
    // a repost, a quote and a share in a message, and its link opens for
    // members only, so neither Repost nor Share is offered.
    // A post waiting for approval (its author's own view) likewise.
    final membersOnly =
        view.post.communityMembersOnly || heldByCommunity(view.post);
    final shareLinks = membersOnly ? null : ShareLinksScope.maybeOf(context);
    final canSendInMessage = _canSendInMessage(context);
    // The share count is drawn, and outside shares are reported, only with
    // `share_count` on for the caller.
    final shareCountOn = isFeatureEnabled(context, kFeatureShareCount);
    // Views: in the row of a list card only; the opened post shows them
    // beside its timestamp (PostCard).
    final views = focal ? null : shownViewCount(context, view.post);

    return BlocConsumer<EngagementCubit, EngagementState>(
      listenWhen: (before, after) =>
          after.failure != null &&
          after.failure!.postId == target &&
          before.failure?.serial != after.failure!.serial,
      listener: (context, state) {
        final failure = state.failure!;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                engagementErrorMessage(failure.error, action: failure.action),
              ),
            ),
          );
        cubit.failureShown();
      },
      buildWhen: (before, after) =>
          before.entries[target] != after.entries[target] ||
          before.replyDeltas[target] != after.replyDeltas[target] ||
          before.liveCounters[target] != after.liveCounters[target],
      builder: (context, state) {
        final entry = state.entries[target];
        final hasActiveEntry = entry != null && entry.matches(view);
        final current = hasActiveEntry ? entry : shown;
        // Just after the viewer's action the entry's flags win over any row
        // (a row's flags can come from a cache older than the action), but
        // a row with other counts than the entry started from is newer for
        // the counts: other people's likes still show.
        final entryCounts = hasActiveEntry && !entry.rowIsNewer(view);
        final live = state.liveCounters[target];
        final baseReplyCount = live != null
            ? live.replyCount.toInt()
            : view.post.replyCount.toInt();
        final rawReplies = baseReplyCount + (state.replyDeltas[target] ?? 0);
        final effectiveReplyCount = rawReplies < 0 ? 0 : rawReplies;
        // An active entry's counts win (the cubit moves an idle entry's
        // counts to live counters itself); a count the entry does not know
        // yet (a REPOST row) falls back to the live one.
        final effectiveLikeCount = entryCounts
            ? (current.likeCount ?? live?.likeCount.toInt() ?? 0)
            : (live != null
                  ? live.likeCount.toInt()
                  : (shown.likeCount ?? 0));
        final effectiveRepostCount = entryCounts
            ? (current.repostCount ?? live?.repostCount.toInt() ?? 0)
            : (live != null
                  ? live.repostCount.toInt()
                  : (shown.repostCount ?? 0));
        final effectiveShareCount = entryCounts
            ? (current.shareCount ?? live?.shareCount.toInt() ?? 0)
            : (live != null
                  ? live.shareCount.toInt()
                  : (shown.shareCount ?? 0));
        final effectiveViews = views == null
            ? null
            : (live != null && live.viewCount.toInt() > views
                  ? live.viewCount.toInt()
                  : views);
        Widget bar({
          bool bookmarked = false,
          VoidCallback? onBookmark,
        }) => PostActionBar(
          showDisabled: false,
          style: style,
          postDetailReferenceStyle: postDetailReferenceStyle,
          layout: layout,
          showCounts: showCounts && !showFocalSummary,
          iconSize: iconSize,
          replyDisabledHint: replyBlocked ? replyNotAllowedHint(view) : null,
          replyCount: effectiveReplyCount,
          repostCount: effectiveRepostCount,
          likeCount: effectiveLikeCount,
          shareCount: shareCountOn ? effectiveShareCount : 0,
          viewCount: effectiveViews,
          liked: current.liked,
          reposted: current.reposted,
          bookmarked: bookmarked,
          actions: PostActions(
            onReply: replies && !replyBlocked
                ? onReply ??
                      () => context.push(AppRouter.composeReplyPath(target))
                : null,
            onLike: () =>
                cubit.setLiked(target, liked: !current.liked, shown: shown),
            onRepostFrom: membersOnly
                ? null
                : (anchor) {
                    onBeforeShare?.call();
                    unawaited(
                      _repost(context, cubit, target, current, shown, anchor),
                    );
                  },
            onBookmark: onBookmark,
            onShareAt: shareLinks == null
                ? null
                : (anchor) {
                    onBeforeShare?.call();
                    unawaited(
                      showPostShareMenu(
                        context,
                        url: shareUrl ?? shareLinks.postUrl(target),
                        nativeShare: shareLinks.nativeShare,
                        anchor: anchor,
                        // Called only after the link was copied or the
                        // share sheet reported a completed share.
                        onShared: shareCountOn
                            ? (choice) => unawaited(
                                cubit.recordShare(
                                  target,
                                  choice == PostShareChoice.copyLink
                                      ? ShareChannel.SHARE_CHANNEL_COPY_LINK
                                      : ShareChannel.SHARE_CHANNEL_SHARE_SHEET,
                                  shown: current,
                                ),
                              )
                            : null,
                        onSendInMessage: canSendInMessage
                            ? () {
                                if (!context.mounted) return;
                                unawaited(
                                  showSharePostPicker(
                                    context,
                                    target: SharePostTarget(
                                      postId: target,
                                      url: shareLinks.postUrl(target),
                                    ),
                                  ),
                                );
                              }
                            : null,
                      ),
                    );
                  },
          ),
        );
        // Bookmarks: the icon exists only with the `bookmarks`
        // flag, and only here, where the action row is (so `engagement` too).
        // Flag off: no BookmarksCubit is read at all.
        final actionRow =
            bookmarksOn &&
                layout != PostActionBarLayout.reply &&
                layout != PostActionBarLayout.threadReply
            ? PostBookmarkBinding(
                view: view,
                target: target,
                builder: (saved, toggle) =>
                    bar(bookmarked: saved, onBookmark: toggle),
              )
            : bar();
        if (!showFocalSummary) return actionRow;
        final replyCount = effectiveReplyCount;
        final repostCount = effectiveRepostCount;
        final likeCount = effectiveLikeCount;
        final shareCount = effectiveShareCount;
        final theme = Theme.of(context);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.symmetric(
                vertical: postDetailReferenceStyle
                    ? AppSpacing.smd
                    : AppSpacing.sm,
              ),
              child: Wrap(
                spacing: AppSpacing.md,
                runSpacing: AppSpacing.xs,
                children: [
                  for (final (count, label) in [
                    (replyCount, replyCount == 1 ? 'Reply' : 'Replies'),
                    (repostCount, repostCount == 1 ? 'Repost' : 'Reposts'),
                    (likeCount, likeCount == 1 ? 'Like' : 'Likes'),
                    if (shareCountOn && shareCount > 0)
                      (shareCount, shareCount == 1 ? 'Share' : 'Shares'),
                  ])
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '$count',
                            style: postDetailReferenceStyle
                                ? TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: theme.colorScheme.onSurface,
                                  )
                                : null,
                          ),
                          TextSpan(
                            text:
                                ' ${postDetailReferenceStyle ? label : label.toLowerCase()}',
                          ),
                        ],
                      ),
                      style:
                          (postDetailReferenceStyle
                                  ? theme.textTheme.bodyMedium
                                  : theme.textTheme.bodySmall)
                              ?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                    ),
                ],
              ),
            ),
            Divider(
              height: 1,
              color: postDetailReferenceStyle
                  ? AppPostDetail.rule(context)
                  : null,
            ),
            actionRow,
          ],
        );
      },
    );
  }

  /// Whether the share menu offers "Send in a message": `messaging` and
  /// `dm_post_share` are on for the caller, and the post is not another
  /// user's followers-only (protected) post, which only its author may send
  /// (the server refuses anyone else with PROTECTED_ACCOUNT, as for Repost).
  /// A REPOST row's original is not known to be protected here; the server
  /// decides and the picker shows its answer.
  bool _canSendInMessage(BuildContext context) {
    if (!sharePostInMessageAllowed(context)) return false;
    final viewerId = context.read<OnboardingBloc>().state.myUserId;
    final protectedByOther =
        view.post.kind != PostKind.POST_KIND_REPOST &&
        view.post.visibility == pbenum.Visibility.VISIBILITY_FOLLOWERS &&
        view.post.author.userId != viewerId;
    return !protectedByOther;
  }

  Future<void> _repost(
    BuildContext context,
    EngagementCubit cubit,
    String target,
    EngagementEntry current,
    EngagementEntry shown,
    BuildContext anchor,
  ) async {
    // Quote needs `engagement` + `quotes` in GetMe.enabled_features and no
    // remembered server FEATURE_DISABLED for it.
    final canQuote = quoteCreationAllowed(context);
    // Another user's followers-only post (a protected account's):
    // the server refuses Repost and Quote with PROTECTED_ACCOUNT, so the sheet
    // shows them disabled. Advisory; the server stays authoritative.
    final viewerId = context.read<OnboardingBloc>().state.myUserId;
    final restricted =
        view.post.kind != PostKind.POST_KIND_REPOST &&
        view.post.visibility == pbenum.Visibility.VISIBILITY_FOLLOWERS &&
        view.post.author.userId != viewerId;
    final choice = await showRepostSheet(
      context,
      reposted: current.reposted,
      canQuote: canQuote,
      restricted: restricted,
      anchor: anchor,
    );
    if (choice == null) return;
    switch (choice) {
      case RepostChoice.repost:
        unawaited(cubit.setReposted(target, reposted: true, shown: shown));
      case RepostChoice.undoRepost:
        unawaited(cubit.setReposted(target, reposted: false, shown: shown));
      case RepostChoice.quote:
        if (!context.mounted) return;
        final custom = onQuote;
        if (custom != null) {
          custom();
        } else {
          unawaited(
            context.push(
              AppRouter.composeQuotePath(target),
              extra: quotePreviewOf(view),
            ),
          );
        }
    }
  }
}

/// Whether the page of [context] is the one the user sees. All pages of a
/// navigator share one `ScaffoldMessenger`, so a card kept alive under
/// another page must not replace that page's snackbar.
bool _onTopRoute(BuildContext context) =>
    ModalRoute.of(context)?.isCurrent ?? true;

/// The bookmark icon of one target: reads its state from the session's
/// [BookmarksCubit], toggles through it, and shows its one snackbar (the
/// "Added to Bookmarks" / "Removed from Bookmarks" toast, or the typed error
/// after a rollback) from the card of that target.
///
/// Rebuilds only when the entry of that one target changes. The toast's
/// "View" action exists only when [BookmarksCubit.viewRoute] is set.
class PostBookmarkBinding extends StatelessWidget {
  const PostBookmarkBinding({
    super.key,
    required this.view,
    required this.target,
    required this.builder,
  });

  final pb.PostView view;
  final String target;
  final Widget Function(bool saved, VoidCallback toggle) builder;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<BookmarksCubit>();
    return BlocListener<BookmarksCubit, BookmarksState>(
      listenWhen: (before, after) =>
          after.failure != null &&
          after.failure!.postId == target &&
          before.failure?.serial != after.failure!.serial,
      listener: (context, state) {
        // A card under another page (Home below the Bookmarks screen) stays
        // quiet: the page on top shows its own snackbar.
        if (!_onTopRoute(context)) return;
        final failure = state.failure!;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                engagementErrorMessage(
                  failure.error,
                  action: failure.saving
                      ? EngagementAction.bookmark
                      : EngagementAction.unbookmark,
                ),
              ),
            ),
          );
        cubit.failureShown();
      },
      child: BlocListener<BookmarksCubit, BookmarksState>(
        listenWhen: (before, after) =>
            after.notice != null &&
            after.notice!.postId == target &&
            before.notice?.serial != after.notice!.serial,
        listener: (context, state) {
          if (!_onTopRoute(context)) return;
          final route = cubit.viewRoute;
          // Captured now: the card may be gone when "View" is tapped.
          final router = GoRouter.maybeOf(context);
          // No "View" on the list it points to (it would stack a second one).
          final viewing =
              router?.routeInformationProvider.value.uri.path == route;
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text(
                  state.notice!.saved
                      ? 'Added to Bookmarks'
                      : 'Removed from Bookmarks',
                ),
                action:
                    state.notice!.saved &&
                        router != null &&
                        route != null &&
                        !viewing
                    ? SnackBarAction(
                        label: 'View',
                        onPressed: () => unawaited(router.push(route)),
                      )
                    : null,
              ),
            );
          cubit.noticeShown();
        },
        child: BlocBuilder<BookmarksCubit, BookmarksState>(
          buildWhen: (before, after) =>
              before.entries[target] != after.entries[target],
          builder: (context, state) {
            final saved = cubit.isBookmarked(target, view);
            return builder(
              saved,
              () => unawaited(cubit.setBookmarked(target, view, saved: !saved)),
            );
          },
        ),
      ),
    );
  }
}
