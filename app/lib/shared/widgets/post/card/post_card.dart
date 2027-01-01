import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import '../../../../core/icons/dz_icon_data.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../format/view_count.dart';
import '../../primitives/buttons/app_icon_button.dart';
import '../../primitives/buttons/app_ink_well.dart';
import '../../primitives/feedback/app_snack.dart';
import '../link_preview/open_link.dart';
import 'article_preview_card.dart';
import '../media/double_tap_like_overlay.dart';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/feature_flags/feature_flags.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/session/user_ids.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/states/app_tap_area.dart';
import '../../../../features/beacons/presentation/widgets/cards/post_beacon_embed.dart';
import '../../../../features/communities/domain/communities_feature_flag.dart';
import '../../../../features/communities/presentation/communities_error_messages.dart';
import '../../../../features/posts/domain/reply_audience.dart'
    show heldByCommunity;
import '../../../../features/profile/presentation/bloc/profile_cubit.dart';
import '../../../../features/profile/presentation/bloc/user_summary_cubit.dart';
import '../../../../features/engagement/domain/engagement_entry.dart';
import '../../../../features/engagement/domain/impression_target.dart';
import '../../../../features/engagement/presentation/widgets/impression_detector.dart';
import '../../../../features/engagement/presentation/bloc/engagement_cubit.dart';
import '../../../../features/engagement/presentation/widgets/post_engagement_bar.dart';
import '../../../../features/engagement/presentation/widgets/post_poll.dart';
import '../../../../features/graph/data/graph_repository.dart';
import '../../../../features/graph/presentation/bloc/relationship_cubit.dart';
import '../../../../features/graph/presentation/graph_error_messages.dart';
import '../../../../features/moderation/domain/content_challenges_feature_flag.dart';
import '../../../../features/moderation/presentation/post_mod_log_sheet.dart';
import '../../../../features/moderation/presentation/report_sheet.dart';
import '../../../../features/posts/domain/post_text_parser.dart';
import '../../../../features/profile/presentation/pin_error_messages.dart';
import '../../../../features/profile/presentation/widgets/block_confirmation_dialog.dart';
import '../../../../features/search/domain/search_feature_flags.dart';
import '../../../../features/search/domain/search_query.dart';
import '../../../../features/search/domain/search_routes.dart';
import '../../../../features/search/domain/search_results_tab.dart';
import '../../../../features/onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../../../features/posts/presentation/quote_gate.dart';
import '../../../../features/stories/data/stories_repository.dart';
import '../../../../features/stories/domain/stories_feature_flag.dart';
import '../../../../features/stories/domain/story_labels.dart';
import '../../../../features/stories/presentation/story_rater.dart';
import '../../../../features/stories/presentation/widgets/full_story_pill.dart';
import '../../../../features/stories/presentation/widgets/full_story_sheet.dart';
import '../../../../features/stories/presentation/widgets/post_context.dart';
import '../../../../features/stories/presentation/widgets/quick_full_story_sheet.dart';
import '../../../../features/stories/presentation/widgets/story_guards.dart';
import '../../../../gen/dzeroth/common/v1/common.pb.dart' as common;
import '../../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../../../../gen/dzeroth/moderation/v1/moderation.pbenum.dart'
    show ReportTargetType;
import '../../../../gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import '../../../../gen/dzeroth/stories/v1/stories.pb.dart' as st;
import '../../../../gen/dzeroth/posts/v1/posts.pbenum.dart'
    show ContentLabel, PostKind;
import '../../../../gen/dzeroth/posts/v1/posts.pbenum.dart'
    as pbenum
    show Visibility;
import '../../../format/relative_time.dart';
import '../../primitives/display/app_avatar.dart';
import '../../primitives/display/app_badge.dart';
import '../../primitives/overlays/app_alert_confirm.dart';
import '../../primitives/layout/app_menu_item_row.dart';
import '../../primitives/layout/fair_row.dart';
import '../../primitives/display/app_status_pill.dart';
import 'embedded_post_card.dart';
import 'post_action_bar.dart';
import 'post_card_link_preview.dart';
import 'post_content_label_badge.dart';
import 'post_trust_widgets.dart';
import '../media/post_media.dart';
import '../menus/poll_card.dart';
import 'post_context_label.dart';
import '../menus/moderation_reason_dialog.dart';
import '../menus/post_moderation_control.dart';
import '../menus/post_pin_control.dart';
import 'post_views_stat.dart';
import '../../user/protected_badge.dart';
import '../../user/centred_on_text_line.dart';
import '../../user/verified_badge.dart';
import '../../user/follow_button.dart';
import '../gates/protected_post_box.dart';
import '../gates/unavailable_post_box.dart';

export 'post_card_link_preview.dart' show PostLinkPreview;

part 'post_card_actions.dart';
part 'post_card_author.dart';
part 'post_card_layout.dart';
part 'post_card_menu.dart';
part 'post_card_repost.dart';
part 'post_card_story.dart';
part 'post_rich_text.dart';
part 'post_impression.dart';

/// One post in any list (Home, profile tabs, detail): author row, relative
/// time, rich text and an overflow menu.
///
/// - Text is rendered as spans only; HTML is never interpreted. Links are
///   `http(s)` only and open externally. Mention spans match
///   `mentions[].handle` case-insensitively and open the profile **by
///   user_id** (`/u/:userId`), never by handle: handles can be changed and
///   re-claimed, and `mentions[].handle` is frozen at write time.
///   Hashtags are tappable placeholders until Phase 2.
/// - The overflow menu shows Delete on the viewer's own posts (after a
///   confirmation, via [onDelete]) and Block/Mute (or Unblock/Unmute, from
///   the relationship cache) on others' (reusing [RelationshipCubit] and
///   [showBlockConfirmationDialog]); it is absent when nothing applies.
/// - Engagement: with [engagementEnabled] (the `engagement`
///   flag; screens pass `isFeatureEnabled(context, kFeatureEngagement)`) the
///   card shows the reply / repost / like row ([PostEngagementBar]); off, no
///   row and no engagement code runs. A REPOST item renders as the original
///   (from its frozen `embedded` snapshot) under a "X reposted" line, and a
///   QUOTE renders its text followed by a compact embed of the quoted post.
///   An embed that is deleted/hidden (`unavailable`), or whose author the
///   viewer blocks or mutes (local relationship cache), is replaced by a
///   placeholder that shows nothing of the snapshot (D12/D13).
///
/// Link previews and the inline follow control load their details
/// independently. Navigation can be injected for tests without platform
/// channels.
class PostCard extends StatelessWidget {
  const PostCard({
    super.key,
    required this.view,
    this.viewerUserId,
    this.now,
    this.graphActionsEnabled = true,
    this.reportsEnabled = false,
    this.onDelete,
    this.onOpenProfile,
    this.onOpenLink,
    this.onHashtagTap,
    this.onRelationshipChanged,
    this.actions,
    this.showFullImages = false,
    this.engagementEnabled = false,
    this.showReply = true,
    this.onOpenPost,
    this.bookmarkEnabled,
    this.pinControl,
    this.moderationControl,
    this.focal = false,
    this.onReply,
    this.onShowReplies,
    this.inConversation = false,
    this.threadAuthor = false,
    this.threadPosition,
    this.communityReferenceStyle = false,
    this.listReferenceStyle = false,
    this.replyLead,
    this.replyStatus,
    this.compactMedia = false,
    this.showMedia = true,
  });

  final pb.PostView view;

  /// A reply in the thread: its photos and videos are held to
  /// [AppSize.postMediaReplyMaxHeight] (rows to
  /// [AppSize.postMediaReplyRowHeight]) at their own ratio, so a tall picture
  /// does not take over the conversation.
  final bool compactMedia;

  /// False where the photo or video itself is already on screen (the post
  /// beside it in the viewer).
  final bool showMedia;

  /// Under the author line, above the text ("Replying to", "On: ...").
  /// Only with [inConversation].
  final Widget? replyLead;

  /// Between the text and the actions (the "Sending..." / "Sent" line). Only
  /// with [inConversation].
  final Widget? replyStatus;

  final bool communityReferenceStyle;
  final bool listReferenceStyle;

  /// The reply was written by the author of the conversation root: "Author"
  /// at the end of its name line.
  final bool threadAuthor;

  /// The place in a fully loaded self-thread ("2/4").
  final String? threadPosition;

  /// A row of a conversation (a reply, the post it answers, the author's own
  /// thread): the body (text, media, embeds, actions) is a column beside the
  /// avatar, so the rail of [ConversationRow] can run down the avatar column.
  /// Every other list card puts the body under the avatar, on the card's full
  /// width.
  final bool inConversation;

  /// The opened post of a thread, laid out like X's post page (captured
  /// 2026-11-02): name over handle beside the avatar (no relative time), text
  /// and media across the full width in the larger focal type, the full time
  /// below, then a divided action row spaced evenly. Implies full text and
  /// full-size images. A REPOST row keeps the list layout.
  final bool focal;

  /// What Reply in the engagement row does; null opens the post. The opened
  /// post passes one that focuses the thread's reply composer.
  final VoidCallback? onReply;

  /// What a tap on the opened post's "8 replies" does; null leaves it text.
  final VoidCallback? onShowReplies;

  /// Overrides whether the engagement row shows the bookmark icon: null
  /// follows the `bookmarks` flag; the Bookmarks screen passes true (a caller
  /// dropped from the allowlist can still remove what they saved).
  final bool? bookmarkEnabled;

  /// Show full-size images instead of thumbnails: the detail view only. Every
  /// list keeps the default (thumbnails, review #110 M2).
  final bool showFullImages;

  /// Low-level action callbacks (the bar dispatches them as events; the card
  /// holds no state). Null (the default) leaves the bar to
  /// [engagementEnabled].
  final PostActions? actions;

  /// Whether the `engagement` flag is on: shows the like / repost / reply
  /// row driven by the session's `EngagementCubit` (which must be provided
  /// above). Off by default: a screen opts in.
  final bool engagementEnabled;

  /// Offer Reply in the engagement row (false on the open post of a thread
  /// that has no reply composer).
  final bool showReply;

  /// Opens a post by id (a quoted post). Defaults to pushing `/post/<id>`.
  final void Function(String postId)? onOpenPost;

  /// The signed-in user's id; decides own-post vs other-post menu.
  final String? viewerUserId;

  /// Reference time for the relative timestamp; defaults to `DateTime.now()`
  /// at build time. Tests pass a fixed value. The card does not tick: a
  /// screen that wants live "5m" labels rebuilds its list periodically.
  final DateTime? now;

  /// Whether the `graph` flag is on, i.e. Block/Mute may be offered.
  final bool graphActionsEnabled;

  /// Whether the `reports` flag is on, i.e. "Report post" may be offered on
  /// other people's posts. Off by default: a screen opts in.
  final bool reportsEnabled;

  /// Deletes a post after the user confirmed. Null hides Delete. A thrown
  /// error is reported with a snackbar.
  final Future<void> Function(String postId)? onDelete;

  /// Pin / Unpin rows for the viewer's own POST, QUOTE or REPLY.
  /// Null (the default) offers none: a screen that can pin passes one.
  final PostPinControl? pinControl;

  /// "Remove from Community" on a community post for a moderator.
  /// Null (the default) offers none.
  final PostModerationControl? moderationControl;

  /// Opens a profile by user_id. Defaults to pushing `/u/<userId>`.
  final void Function(String userId)? onOpenProfile;

  /// Opens an `http(s)` link. Defaults to [openExternalLink], with its
  /// "Couldn't open link" snackbar on failure.
  final void Function(Uri uri)? onOpenLink;

  /// Called with the tag body (no `#`) when a hashtag is tapped. Defaults to
  /// opening `/search?q=%23tag`. Hashtags are tappable only with the `search`
  /// flag on; without it they are plain text.
  final void Function(String tag)? onHashtagTap;

  /// Called with the author's new relationship after Block/Unblock/Mute/
  /// Unmute succeeded (the timeline hides blocked/muted authors, D6).
  final ValueChanged<graph.Relationship>? onRelationshipChanged;

  Widget _listTextRow(
    BuildContext context,
    common.AuthorSnapshot author,
    String displayName,
    String shortTime,
    String spokenTime,
  ) {
    final theme = Theme.of(context);
    final ink = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;
    final style = TextStyle(
      fontFamily: AppFonts.body,
      fontSize: AppFontSize.body,
      fontWeight: AppTypeTokens.weightBody,
      letterSpacing: 0,
      color: ink,
    );
    final handle =
        author.handle.isNotEmpty && displayName != '@${author.handle}'
        ? '@${author.handle}'
        : null;
    final byline = [?handle, if (shortTime.isNotEmpty) shortTime].join(' · ');
    final spokenByline = [
      '',
      ?handle,
      if (spokenTime.isNotEmpty) spokenTime,
    ].join(' ');
    final row = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.smd,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppAvatar(
            url: author.avatarUrl,
            name: displayName,
            fallbackFontSize: 14,
          ),
          const SizedBox(width: AppSpacing.smd),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: displayName,
                        style: const TextStyle(
                          fontWeight: AppTypeTokens.weightUi,
                        ),
                      ),
                      if (byline.isNotEmpty)
                        TextSpan(
                          text: ' $byline',
                          style: TextStyle(color: muted),
                          semanticsLabel: spokenByline,
                        ),
                    ],
                  ),
                  style: style.copyWith(height: 19 / 15),
                ),
                const SizedBox(height: AppSpacing.xs),
                PostRichText(
                  text: _post.text,
                  mentions: _post.mentions,
                  style: style.copyWith(height: 21 / 15),
                  onOpenLink: (uri) => _openLink(context, uri),
                  onOpenMention: (userId, handle) =>
                      _openProfile(context, userId),
                  hashtagSearch: _searchOn(context),
                  onHashtagTap:
                      onHashtagTap ?? (tag) => _openHashtag(context, tag),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    return _withImpression(
      _PostLongPressMenu(
        child: Stack(
          children: [
            row,
            PositionedDirectional(
              top: 12,
              end: 16,
              child: _PostMenu(
                post: _post,
                isOwn: _isOwn,
                target: _menuTarget(),
                graphActionsEnabled: graphActionsEnabled,
                reportsEnabled: reportsEnabled,
                onDelete: onDelete,
                onRelationshipChanged: onRelationshipChanged,
                pinControl: pinControl,
                moderationControl: moderationControl,
                onAddContext: _addContextAction(context),
                longPressOnly: true,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isRepost =
        _post.kind == PostKind.POST_KIND_REPOST &&
        _post.hasEmbedded() &&
        _post.embedded.postId.isNotEmpty;
    final embedded = _post.hasEmbedded() ? _post.embedded : null;
    final placeholder = embedded == null
        ? null
        : _placeholderFor(context, embedded);
    if (isRepost && placeholder != null) {
      // The caller's own REPOST of a protected author they can no longer see:
      // the box carries Undo repost, acting on the original's id, and
      // the row has that one action only: Delete is an equivalent server-side
      // undo (DeletePost of a REPOST releases its reposts doc and the count), so
      // the menu is kept only when Undo repost is not offered.
      final undoable =
          placeholder == EmbedPlaceholder.protected &&
          canUndoProtectedRepost(
            view,
            viewerUserId: viewerUserId,
            engagementEnabled: engagementEnabled,
          );
      return _RepostPlaceholder(
        reposter: _post.author,
        isOwn: _isOwn,
        placeholder: placeholder,
        original: embedded!.author,
        onUndo: undoable
            ? () => unawaited(
                context.read<EngagementCubit>().setReposted(
                  embedded.postId,
                  reposted: false,
                  shown: EngagementEntry.fromView(view),
                ),
              )
            : null,
        menu: undoable
            ? const SizedBox.shrink()
            : _PostMenu(
                post: _post,
                isOwn: _isOwn,
                target: _menuTarget(),
                graphActionsEnabled: graphActionsEnabled,
                reportsEnabled: reportsEnabled,
                onDelete: onDelete,
                pinControl: pinControl,
                moderationControl: moderationControl,
                onRelationshipChanged: onRelationshipChanged,
                onAddContext: _addContextAction(context),
              ),
      );
    }
    // A REPOST shows the original it points to (its frozen snapshot), overlaid
    // with any fresher profile summary seen this session (e.g. avatar edits).
    final rawAuthor = isRepost ? embedded!.author : _post.author;
    final author = applyUserSummaryOverlay(
      rawAuthor,
      watchUserSummary(context, rawAuthor.userId),
    );
    final text = isRepost ? embedded!.text : _post.text;
    final media = isRepost ? embedded!.media : _post.media;
    final showsMedia =
        showMedia &&
        media.isNotEmpty &&
        !(isRepost ? embedded!.hasArticle() : _post.hasArticle());
    final mentions = isRepost ? const <pb.Mention>[] : _post.mentions;
    final linkInfo = analyzePostLinks(text);
    final links = linkInfo.links;
    final linkOnly = linkInfo.linkOnly;
    final previewOnly = linkOnly && !showsMedia && communityReferenceStyle;
    // An action row, which holds the Full Story button.
    final hasRow = !previewOnly && (actions != null || engagementEnabled);
    final createdAt = isRepost
        ? (embedded!.hasCreatedAt() ? embedded.createdAt : null)
        : (_post.hasCreatedAt() ? _post.createdAt : null);
    final reference = now ?? DateTime.now();
    final created = createdAt?.toDateTime();
    final shortTime = created == null
        ? ''
        : formatRelativeTime(created, reference);
    final spokenTime = created == null
        ? ''
        : formatRelativeTimeSpoken(created, reference);
    // An author that is gone (the tombstone id) is not openable and, with no
    // name of its own, reads "Deleted account".
    final authorGone = isUnavailableUserId(author.userId);
    final displayName = author.displayName.isNotEmpty
        ? author.displayName
        : (author.handle.isEmpty && authorGone
              ? kUnavailableAccountName
              : '@${author.handle}');
    // Null hides the handle line: only for the unavailable placeholder with no
    // handle. Any other author keeps the old output (`@` + handle, even empty).
    final String? authorHandle = authorGone && author.handle.isEmpty
        ? null
        : author.handle;

    // The viewer may see this post only because the author protects their
    // posts and the viewer is the author or an approved follower.
    final protectedAuthor =
        !isRepost && _post.visibility == pb.Visibility.VISIBILITY_FOLLOWERS;

    // The List's compact rows are for standalone text posts. Rich posts keep
    // their embedded content and any controls that act on it.
    if (listReferenceStyle &&
        !protectedAuthor &&
        !authorGone &&
        (_post.kind == PostKind.POST_KIND_POST ||
            _post.kind == PostKind.POST_KIND_UNSPECIFIED) &&
        _post.replyToPostId.isEmpty &&
        !_post.hasEmbedded() &&
        !_post.hasCommunity() &&
        !_post.hasPoll() &&
        !_post.hasArticle() &&
        !_post.hasBeacon() &&
        media.isEmpty &&
        links.isEmpty &&
        text.isNotEmpty) {
      return _listTextRow(context, author, displayName, shortTime, spokenTime);
    }

    final asFocal = focal && !isRepost;
    // A REPOST given focal keeps the list layout but still shows it all.
    final fullContent = showFullImages || focal;
    final windowWidth = MediaQuery.sizeOf(context).width;
    // A post in any list, a row of a conversation and the opened post: three
    // looks, each the same at every width.
    final inList = !asFocal && !inConversation;
    const gutter = kFeedPostGutter;
    // On a phone a list card's several-images row is laid out across the whole
    // card width (not inside the card's padding), so it scrolls to the
    // screen's edges as on X while its first tile stays on the body text.
    // Taps and drags in the card's padding then reach the row.
    final bleedMedia =
        showsMedia &&
        inList &&
        !communityReferenceStyle &&
        media.length > 1 &&
        windowWidth < AppBreakpoints.mobile;
    Widget mediaRow(double insetStart, double insetEnd) {
      final mediaWidget = PostMedia(
        postId: isRepost ? embedded!.postId : _post.postId,
        media: media,
        postMadeWithAi: isRepost ? embedded!.madeWithAi : _post.madeWithAi,
        useFullImage: fullContent,
        enableHero: !isRepost && !asFocal,
        homeReferenceStyle: inList,
        communityReferenceStyle: communityReferenceStyle,
        showPageIndicator:
            inList ||
            PostMedia.hasNoText(text) ||
            (!isRepost && _post.hasCommunity()),
        insetStart: insetStart,
        insetEnd: insetEnd,
        maxHeight: compactMedia
            ? AppSize.postMediaReplyMaxHeight
            : windowWidth < AppBreakpoints.mobile
            ? AppSize.postMediaPhoneMaxHeight
            : null,
        maxRowHeight: compactMedia ? AppSize.postMediaReplyRowHeight : null,
        onOpenImage: (index) => context.push(
          AppRouter.postPhotoPath(
            isRepost ? embedded!.postId : _post.postId,
            index + 1,
          ),
        ),
      );
      if (!engagementEnabled) return mediaWidget;
      EngagementCubit? engagementCubit;
      try {
        engagementCubit = context.read<EngagementCubit>();
      } on Object {
        engagementCubit = null;
      }
      if (engagementCubit == null) return mediaWidget;
      final cubit = engagementCubit;
      return DoubleTapLikeOverlay(
        onDoubleTapLike: () {
          final target = engagementTargetId(_post);
          final entry = cubit.state.entries[target];
          final shown = EngagementEntry.fromView(view);
          final currentlyLiked = entry != null && entry.matches(view)
              ? entry.liked
              : shown.liked;
          if (!currentlyLiked) {
            unawaited(cubit.setLiked(target, liked: true, shown: shown));
          }
        },
        child: mediaWidget,
      );
    }

    final wideFocal = asFocal && windowWidth >= AppBreakpoints.mobile;
    // The opened post's photo is larger than its replies'. An opened reply
    // keeps theirs, so the rail from its parent runs straight into it.
    final avatarSize = asFocal && _post.replyToPostId.isEmpty
        ? AppFocalPost.avatar
        : kFeedPostAvatar;

    final verifiedKind = verifiedKindOf(
      brand: author.verified,
      subscriber: author.subscriptionVerified,
    );
    final authorLabel = [
      displayName,
      if (protectedAuthor) 'protected account',
      if (verifiedKind != null) verifiedKind.label,
      if (authorHandle != null) '@$authorHandle',
      // The open post reads its full time from the line below instead.
      if (spokenTime.isNotEmpty && !asFocal) spokenTime,
    ].join(', ');

    final openAuthor = authorGone
        ? null
        : () => _openProfile(context, author.userId);
    final avatarControl = Semantics(
      button: !authorGone,
      label: authorGone
          ? 'Deleted account'
          : 'Open profile of @${author.handle}',
      onTap: openAuthor,
      excludeSemantics: true,
      child: AppInkResponse(
        onTap: openAuthor,
        radius: avatarSize / 2,
        child: SizedBox.square(
          dimension: avatarSize,
          child: Center(
            // Initials on a tint while there is no picture (the designs).
            child: AppAvatar(
              radius: avatarSize / 2,
              url: author.avatarUrl,
              name: author.displayName,
              communityPost: communityReferenceStyle,
            ),
          ),
        ),
      ),
    );
    final avatar = AppTapArea(child: avatarControl);
    final authorButton = Semantics(
      button: !authorGone,
      label: authorLabel,
      onTap: openAuthor,
      excludeSemantics: true,
      child: AppInkWell(
        focusOutset: AppFocusEdge.aroundText,
        onTap: openAuthor,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: inConversation && !asFocal ? 0 : kFeedPostAvatar,
          ),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: asFocal
                ? _FocalAuthorLines(
                    displayName: displayName,
                    handle: authorHandle,
                    verified: verifiedKind,
                    protected: protectedAuthor,
                  )
                : _AuthorLine(
                    displayName: displayName,
                    handle: authorHandle,
                    verified: verifiedKind,
                    protected: protectedAuthor,
                    time: shortTime,
                    nameFirst: inConversation,
                  ),
          ),
        ),
      ),
    );
    final menu = _PostMenu(
      post: _post,
      isOwn: _isOwn,
      target: _menuTarget(original: isRepost ? embedded : null),
      compact: true,
      showFollow: asFocal,
      longPressOnly:
          communityReferenceStyle && windowWidth < AppBreakpoints.mobile,
      graphActionsEnabled: graphActionsEnabled,
      reportsEnabled: reportsEnabled,
      onDelete: onDelete,
      pinControl: pinControl,
      moderationControl: moderationControl,
      onRelationshipChanged: onRelationshipChanged,
      onAddContext: _addContextAction(context, hasRow: hasRow),
    );
    final spokenPosition = threadPosition?.replaceFirst('/', ' of ');
    final header = Row(
      children: [
        Expanded(child: AppTapArea(child: authorButton)),
        if (threadAuthor)
          const Align(
            widthFactor: 1,
            heightFactor: 0,
            child: Padding(
              padding: EdgeInsetsDirectional.only(start: AppSpacing.sm),
              child: AppTintBadge(label: 'Author'),
            ),
          ),
        if (threadPosition case final position? when !asFocal)
          Semantics(
            label: 'Post $spokenPosition',
            child: AppStatusPill(label: position),
          ),
        // A conversation's name line is as tall as its text: the mark and the
        // menu's box hang over it.
        inList || asFocal
            ? menu
            : Align(widthFactor: 1, heightFactor: 0, child: menu),
      ],
    );

    final quotedContext = placeholder == null ? _embedContext(context) : null;
    final content = <Widget>[
      if ((isRepost ? embedded!.contentLabel : _post.contentLabel) !=
              pb.ContentLabel.CONTENT_LABEL_UNSPECIFIED ||
          (!showsMedia && (isRepost ? embedded!.madeWithAi : _post.madeWithAi)))
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.xs),
          child: Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              PostContentLabelBadge(
                label: isRepost ? embedded!.contentLabel : _post.contentLabel,
              ),
              if (!showsMedia &&
                  (isRepost ? embedded!.madeWithAi : _post.madeWithAi))
                const AiGeneratedBadge(),
            ],
          ),
        ),
      if (((isRepost ? embedded!.replyPolicy : _post.replyPolicy) ==
              pb.ReplyPolicy.REPLY_POLICY_FOLLOWING) ||
          ((isRepost ? embedded!.replyPolicy : _post.replyPolicy) ==
              pb.ReplyPolicy.REPLY_POLICY_MENTIONED_ONLY))
        const Padding(
          padding: EdgeInsets.only(top: AppSpacing.xs),
          child: ReplyLimitsNotice(compact: true),
        ),
      // An image-only post has empty text: no empty line above the images.
      if (text.isNotEmpty &&
          !linkOnly &&
          !(isRepost
              ? embedded!.hasArticle() &&
                    (text == embedded.article.title ||
                        embedded.article.textIsTitle)
              : _post.hasArticle() &&
                    (text == _post.article.title || _post.article.textIsTitle)))
        Padding(
          padding: EdgeInsets.only(
            top: asFocal
                ? 0
                : inConversation
                ? 3
                : AppSpacing.sm,
          ),
          child: PostRichText(
            homeReferenceStyle: inList,
            // A post with media keeps its text to four lines with the
            // "Show more" inline at the end of the fourth; link, poll, plan and
            // article embeds do not count as media. The test is the one that
            // decides whether the pictures are drawn below.
            maxLines: fullContent
                ? null
                : showsMedia
                ? kPostMediaTextClampLines
                : windowWidth < AppBreakpoints.mobile
                ? kPostPhoneTextClampLines
                : kPostTextClampLines,
            inlineShowMore: showsMedia,
            text: text,
            mentions: mentions,
            style: wideFocal
                ? AppTextStyles.dzBodyDetail(theme).copyWith(
                    fontSize: AppFocalPost.bodySizeWide,
                    height:
                        AppFocalPost.bodyLineHeightWide /
                        AppFocalPost.bodySizeWide,
                  )
                : asFocal
                ? AppTextStyles.dzBodyDetail(theme)
                : AppTextStyles.dzBody(theme),
            onOpenLink: (uri) => _openLink(context, uri),
            onOpenMention: (userId, handle) => _openProfile(context, userId),
            hashtagSearch: _searchOn(context),
            onHashtagTap: onHashtagTap ?? (tag) => _openHashtag(context, tag),
          ),
        ),
      ?_scamPill(context),
      for (final link in links)
        Padding(
          padding: EdgeInsets.only(top: inConversation ? AppSpacing.sm : 10),
          child: PostLinkPreview(
            key: ValueKey(link),
            uri: link,
            compact: inConversation && !asFocal,
            onTap: () => _openLink(context, link),
          ),
        ),
      // The plan this post shares (F5), under its text as in the designs.
      // Only on the post itself: a REPOST or QUOTE row never carries one.
      // An unavailable preview draws nothing: search, bookmarks and likes
      // send that form for every plan (they do not hydrate), so a box saying
      // "unavailable" would often be false.
      if (!isRepost &&
          _post.hasBeacon() &&
          !_post.beacon.unavailable &&
          postBeaconEmbedEnabled(context))
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.sm),
          child: PostBeaconEmbed(beacon: _post.beacon, authorIsViewer: _isOwn),
        ),
      if (isRepost ? embedded!.hasArticle() : _post.hasArticle())
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          child: ArticlePreviewCard(
            article: isRepost ? embedded!.article : _post.article,
          ),
        ),
      if (showsMedia) ...[
        SizedBox(height: inList ? 10 : AppSpacing.sm),
        if (bleedMedia) const _MediaSlot() else mediaRow(0, 0),
      ],
      // A poll on this post (live card) or on the original of a
      // repost (the frozen definition: read-only, opens the original).
      if (isRepost && embedded!.hasPoll())
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.sm),
          child: PollEmbedSummary(
            poll: embedded.poll,
            now: reference,
            showOptions: true,
            onOpen: () => _openPost(context, embedded.postId),
          ),
        )
      else if (!isRepost && _post.hasPoll())
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.sm),
          child: PostPoll(
            view: view,
            targetId: _post.postId,
            isAuthor: _isOwn,
            now: reference,
          ),
        ),
      if (!isRepost &&
          _post.kind == PostKind.POST_KIND_QUOTE &&
          embedded != null &&
          embedded.postId.isNotEmpty) ...[
        const SizedBox(height: AppSpacing.sm),
        EmbeddedPostCard(
          embedded: embedded,
          showLinkPreviews: true,
          placeholder: placeholder,
          now: now,
          onTap: placeholder == null
              ? () => _openPost(context, embedded.postId)
              : null,
          // Full Story: the quoted post's own pill and scam-link warning.
          storyPill: placeholder == null ? _embedScamPill(context) : null,
          contextCard: quotedContext,
          spokenContext: quotedContext == null
              ? null
              : StoryLeadCard.spoken(quotedContext.summary),
          onOpenLink: (uri) => _openEmbedLink(context, uri),
        ),
      ],
      ?_contextBlock(context, full: asFocal),
    ];

    // One order at every width: reply, repost, like, save, share. In a list
    // the first three stand together at the start and the others at the end;
    // an opened post and the rows of its conversation share out the width.
    final barLayout = asFocal
        ? PostActionBarLayout.distributed
        : inConversation
        ? PostActionBarLayout.conversation
        : PostActionBarLayout.compact;
    final Widget? bar = previewOnly
        ? null
        : actions != null
        ? PostActionBar(
            likeCount: _post.likeCount.toInt(),
            repostCount: _post.repostCount.toInt(),
            replyCount: _post.replyCount.toInt(),
            liked: view.likedByViewer,
            reposted: view.repostedByViewer,
            actions: actions!,
            onAddFullStory: _storyAction(context),
            iconSize: asFocal
                ? AppFocalPost.actionIcon
                : AppIconSize.postAction,
            layout: barLayout,
          )
        : engagementEnabled
        ? PostEngagementBar(
            view: view,
            onBeforeShare: _beforeShare(context),
            onAddFullStory: _storyAction(context),
            showReply: showReply,
            bookmarkEnabled: bookmarkEnabled,
            onReply: onReply,
            focal: asFocal,
            countsLine: asFocal,
            onShowReplies: onShowReplies,
            iconSize: asFocal
                ? AppFocalPost.actionIcon
                : AppIconSize.postAction,
            layout: barLayout,
          )
        : null;

    final Widget row;
    if (asFocal) {
      final muted = theme.colorScheme.onSurfaceVariant;
      // The PostDetail board: photo and name, the text 12 dp below, what it
      // carries, the full time, then the counts and the actions between
      // hairlines.
      row = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              avatar,
              const SizedBox(width: kPostAvatarGap),
              Expanded(child: header),
            ],
          ),
          const SizedBox(height: AppSpacing.smd),
          ...content,
          if (created != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.smd),
              child: Builder(
                builder: (context) {
                  // Views beside the time, only when the server set the count
                  // and `post_views` is on.
                  final views = shownViewCount(context, _post);
                  return Text.rich(
                    TextSpan(
                      text: formatPostTimestamp(created, reference),
                      children: [
                        if (spokenPosition != null)
                          TextSpan(text: ' · $spokenPosition'),
                        if (views != null) ...[
                          const TextSpan(text: ' · '),
                          TextSpan(
                            text: formatFullCount(views),
                            style: TextStyle(
                              fontWeight: AppTypeTokens.weightUi,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                          TextSpan(text: views == 1 ? ' view' : ' views'),
                        ],
                      ],
                    ),
                    style: AppTextStyles.dzSubtitle(theme)
                        .copyWith(color: muted),
                  );
                },
              ),
            ),
          if (bar != null) ...[
            const SizedBox(height: AppSpacing.smd),
            Divider(height: 1, color: AppPostDetail.rule(context)),
            bar,
            Divider(height: 1, color: AppPostDetail.rule(context)),
          ],
        ],
      );
    } else {
      // The bar's 48dp boxes already leave 16dp above its glyphs.
      final tail = bar == null
          ? SizedBox(height: links.isEmpty ? AppSpacing.xs : 0)
          : communityReferenceStyle && showsMedia
          ? Padding(padding: const EdgeInsets.only(top: 2), child: bar)
          : bar;
      if (inConversation) {
        row = Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            avatar,
            const SizedBox(width: kPostAvatarGap),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [header, ?replyLead, ...content, ?replyStatus, tail],
              ),
            ),
          ],
        );
      } else {
        // The avatar and the author line (name, handle, time, menu) share the
        // first row, centred on the avatar's 48 dp box (the name line has the
        // same 48 dp tap height, so they line up with no offset). Everything
        // below starts under the avatar circle's left edge and spans the
        // card's full width.
        final head = Row(
          children: [
            avatar,
            const SizedBox(width: kFeedPostNameGap),
            Expanded(child: header),
          ],
        );
        if (bleedMedia) {
          final backEdge =
              !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS
              ? gutter
              : 0.0;
          final slot = content.indexWhere((w) => w is _MediaSlot);
          const body = EdgeInsets.symmetric(horizontal: gutter);
          row = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(padding: body, child: head),
              Padding(
                padding: body,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: content.sublist(0, slot),
                ),
              ),
              // On iOS the gutter stays free for the back swipe: the
              // row bleeds to the right edge only (a touch there would scroll
              // the row instead of going back). Elsewhere it bleeds both ways.
              Padding(
                padding: EdgeInsetsDirectional.only(start: backEdge),
                child: mediaRow(gutter - backEdge, gutter),
              ),
              Padding(
                padding: body,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [...content.sublist(slot + 1), tail],
                ),
              ),
            ],
          );
        } else {
          row = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [head, ...content, tail],
          );
        }
      }
    }

    // One context row: the repost label wins over the community label.
    final Widget? contextLabel = isRepost
        ? PostContextLabel.repost(
            reposter: _post.author,
            isOwn: _isOwn,
            homeReferenceStyle: inList,
          )
        : _post.hasCommunity() &&
              _post.community.name.isNotEmpty &&
              heldByCommunity(_post)
        ? PostContextLabel.communityHeld(
            name: _post.community.name,
            declined:
                _post.communityPostState ==
                pb.CommunityPostState.COMMUNITY_POST_STATE_DECLINED,
          )
        : !communityReferenceStyle &&
              _post.hasCommunity() &&
              _post.community.name.isNotEmpty
        ? PostContextLabel.community(
            name: _post.community.name,
            onTap: _communityTappable(context)
                ? () => _openCommunity(context, _post.community.id)
                : null,
          )
        : null;

    final padded = Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        bleedMedia ? 0 : gutter,
        asFocal ? 14 : AppSpacing.smd,
        bleedMedia ? 0 : gutter,
        // The action row carries whitespace of its own.
        asFocal
            ? 0
            : inConversation
            ? AppSpacing.xs
            : previewOnly
            ? 14
            : 2,
      ),
      child: contextLabel == null
          ? row
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                bleedMedia
                    ? Padding(
                        padding: const EdgeInsets.symmetric(horizontal: gutter),
                        child: contextLabel,
                      )
                    : contextLabel,
                if (inList) const SizedBox(height: AppSpacing.sm),
                row,
              ],
            ),
    );
    // A long press anywhere on the card opens the overflow menu (post text is
    // not selectable, so nothing competes for the gesture).
    // The card's bounds hold the compact action row's bleed into the gutter
    // and its actions' 48 dp rings; the host routes taps there to them.
    final pressable = _PostLongPressMenu(child: AppTapAreaHost(child: padded));
    return _withImpression(pressable, immediate: asFocal);
  }
}

/// Marks where the media row goes while [PostCard] lays the card out around
/// it (never built).
class _MediaSlot extends SizedBox {
  const _MediaSlot();
}
