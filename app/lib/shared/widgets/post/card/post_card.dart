import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show RenderProxyBox;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import 'article_preview_card.dart';
import '../media/double_tap_like_overlay.dart';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' hide TextDirection;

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
import '../../../../features/moderation/presentation/report_sheet.dart';
import '../../../../features/posts/domain/post_text_parser.dart';
import '../../../../features/profile/presentation/pin_error_messages.dart';
import '../../../../features/profile/presentation/widgets/block_confirmation_dialog.dart';
import '../../../../features/search/domain/search_feature_flags.dart';
import '../../../../features/search/domain/search_query.dart';
import '../../../../features/search/domain/search_routes.dart';
import '../../../../features/search/domain/search_results_tab.dart';
import '../../../../features/stories/data/stories_repository.dart';
import '../../../../features/stories/domain/stories_feature_flag.dart';
import '../../../../features/stories/domain/story_labels.dart';
import '../../../../features/stories/presentation/widgets/add_context_sheet.dart';
import '../../../../features/stories/presentation/widgets/full_story_pill.dart';
import '../../../../features/stories/presentation/widgets/full_story_sheet.dart';
import '../../../../features/stories/presentation/widgets/story_guards.dart';
import '../../../../gen/dzeroth/common/v1/common.pb.dart' as common;
import '../../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../../../../gen/dzeroth/moderation/v1/moderation.pbenum.dart'
    show ReportTargetType;
import '../../../../gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import '../../../../gen/dzeroth/stories/v1/stories.pb.dart' as st;
import '../../../../gen/dzeroth/posts/v1/posts.pbenum.dart' show PostKind;
import '../../../format/relative_time.dart';
import '../../primitives/display/app_avatar.dart';
import '../../primitives/overlays/app_alert_confirm.dart';
import '../../primitives/layout/app_menu_item_row.dart';
import '../../primitives/display/app_status_pill.dart';
import 'embedded_post_card.dart';
import 'post_action_bar.dart';
import 'post_card_link_preview.dart';
import 'post_content_label_badge.dart';
import 'post_trust_widgets.dart';
import '../media/post_media.dart';
import '../menus/poll_card.dart';
import 'post_context_label.dart';
import '../menus/post_moderation_control.dart';
import '../menus/post_pin_control.dart';
import 'post_views_stat.dart';
import '../../user/protected_badge.dart';
import '../../user/verified_badge.dart';
import '../../user/follow_button.dart';
import '../gates/protected_post_box.dart';
import '../gates/unavailable_post_box.dart';

export 'post_card_link_preview.dart' show PostLinkPreview, launchPostLink;

part 'post_card_actions.dart';
part 'post_card_author.dart';
part 'post_card_layout.dart';
part 'post_card_menu.dart';
part 'post_card_repost.dart';
part 'post_card_story.dart';
part 'post_rich_text.dart';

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
    this.indentBody = false,
    this.threadAuthor = false,
    this.threadPosition,
    this.homeReferenceStyle = false,
    this.communityReferenceStyle = false,
    this.listReferenceStyle = false,
    this.postDetailReferenceStyle = false,
    this.replyReferenceStyle = false,
    this.threadReferenceStyle = false,
    this.threadReplyStyle = false,
    this.nestedReply = false,
    this.replyLead,
    this.replyStatus,
    this.compactMedia = false,
  });

  final pb.PostView view;

  /// A reply in the thread: its photos and videos are held to
  /// [AppSize.postMediaReplyMaxHeight] (rows to
  /// [AppSize.postMediaReplyRowHeight]) at their own ratio, so a tall picture
  /// does not take over the conversation.
  final bool compactMedia;

  /// A reply in the phone thread (screen 41), used with
  /// [replyReferenceStyle] and [indentBody]: reply and like with counts, the
  /// design's "Author" tag. Phones only; wider windows ignore it.
  final bool threadReplyStyle;

  /// A reply to a reply: the 32 dp avatar of the indented rows.
  final bool nestedReply;

  /// Under the author line, above the text ("Replying to", "On: ...").
  /// Only with [indentBody].
  final Widget? replyLead;

  /// Between the text and the actions (the "Sending..." / "Sent" line). Only
  /// with [indentBody].
  final Widget? replyStatus;

  final bool homeReferenceStyle;
  final bool communityReferenceStyle;
  final bool listReferenceStyle;
  final bool postDetailReferenceStyle;
  final bool replyReferenceStyle;
  final bool threadReferenceStyle;

  /// The reply was written by the author of the conversation root.
  final bool threadAuthor;

  /// The ordinal in a fully loaded self-thread on a phone.
  final String? threadPosition;

  /// Keep the body (text, media, embeds, actions) in a column to the right of
  /// the avatar, so a thread rail can run down the avatar column. Only rows
  /// that draw one ([ConversationRow] with a connector) pass true; every other
  /// list card puts the body under the avatar, on the card's full width.
  final bool indentBody;

  /// The opened post of a thread, laid out like X's post page (captured
  /// 2026-11-02): name over handle beside the avatar (no relative time), text
  /// and media across the full width in the larger focal type, the full time
  /// below, then a divided action row spaced evenly. Implies full text and
  /// full-size images. A REPOST row keeps the list layout.
  final bool focal;

  /// What Reply in the engagement row does; null opens the post. The opened
  /// post passes one that focuses the thread's reply composer.
  final VoidCallback? onReply;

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

  /// Opens an `http(s)` link. Defaults to [launchPostLink] plus a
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
    final light = theme.brightness == Brightness.light;
    final ink = light ? AppPalette.navy : theme.colorScheme.onSurface;
    final muted = light
        ? AppPalette.mutedOnLight
        : theme.colorScheme.onSurfaceVariant;
    final style = TextStyle(
      fontFamily: AppFonts.body,
      fontSize: 15,
      fontWeight: FontWeight.w400,
      letterSpacing: 0,
      color: ink,
    );
    const tints = [
      AppPalette.amberOnLight,
      AppPalette.navy,
      AppPalette.avatarViolet,
      AppPalette.communityAvatarBlue,
      AppPalette.avatarGreen,
      AppPalette.avatarMagenta,
      AppPalette.avatarTeal,
    ];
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
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppAvatar(
            url: author.avatarUrl,
            name: displayName,
            fallbackTint:
                tints[avatarTintIndex(displayName, tintCount: tints.length)],
            fallbackFontSize: 14,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: displayName,
                        style: const TextStyle(fontWeight: FontWeight.w700),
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
                const SizedBox(height: 4),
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
        media.isNotEmpty &&
        !(isRepost ? embedded!.hasArticle() : _post.hasArticle());
    final mentions = isRepost ? const <pb.Mention>[] : _post.mentions;
    final linkInfo = analyzePostLinks(text);
    final links = linkInfo.links;
    final linkOnly = linkInfo.linkOnly;
    final previewOnly =
        linkOnly &&
        !showsMedia &&
        (communityReferenceStyle || replyReferenceStyle);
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
    final referenceLayout =
        postDetailReferenceStyle || replyReferenceStyle || threadReferenceStyle;
    final lightThread =
        threadReferenceStyle && theme.brightness == Brightness.light;
    final gutter = homeReferenceStyle || referenceLayout
        ? AppSpacing.md
        : postCardGutter(windowWidth);
    final avatarInset = homeReferenceStyle || referenceLayout
        ? 0.0
        : kPostAvatarInset;
    // On a phone a list card's several-images row is laid out across the whole
    // card width (not inside the card's padding), so it scrolls to the
    // screen's edges as on X while its first tile stays on the body text.
    // Taps and drags in the card's padding then reach the row.
    final bleedMedia =
        showsMedia &&
        !communityReferenceStyle &&
        media.length > 1 &&
        !asFocal &&
        !indentBody &&
        windowWidth < AppBreakpoints.mobile;
    Widget mediaRow(double insetStart, double insetEnd) {
      final mediaWidget = PostMedia(
        postId: isRepost ? embedded!.postId : _post.postId,
        media: media,
        postMadeWithAi: isRepost ? embedded!.madeWithAi : _post.madeWithAi,
        useFullImage: fullContent,
        enableHero: !isRepost && !asFocal,
        homeReferenceStyle: homeReferenceStyle,
        communityReferenceStyle: communityReferenceStyle,
        showPageIndicator:
            homeReferenceStyle ||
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

    // The opened post's tablet and desktop header: the 56 dp avatar and
    // 21 sp text (the PostDetail designs). An
    // opened reply keeps the 42 dp avatar, so the thread rail from its parent
    // runs straight into the middle of it.
    final wideFocal = asFocal && windowWidth >= AppBreakpoints.mobile;
    final largeAvatar = wideFocal && _post.replyToPostId.isEmpty;
    // Below 600 the opened post's avatar is the design's 48 dp (an opened
    // reply keeps 42 for its rail).
    final phoneFocalAvatar =
        asFocal &&
        !wideFocal &&
        (postDetailReferenceStyle || _post.replyToPostId.isEmpty);
    final avatarSize = largeAvatar ? AppAvatarSize.lg : AppAvatarSize.post;
    final avatarBox = threadReferenceStyle
        ? AppThread.avatar
        : nestedReply && replyReferenceStyle
        ? AppThread.nestedAvatar
        : homeReferenceStyle || replyReferenceStyle
        ? 40.0
        : largeAvatar
        ? AppSize.avatarLg
        : AppSpacing.minTapTarget;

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

    final avatarControl = Semantics(
      button: !authorGone,
      label: authorGone
          ? 'Deleted account'
          : 'Open profile of @${author.handle}',
      excludeSemantics: true,
      child: InkResponse(
        onTap: authorGone ? null : () => _openProfile(context, author.userId),
        radius: avatarBox / 2,
        child: SizedBox(
          width: avatarBox,
          height: avatarBox,
          child: Center(
            // Initials on a tint while there is no picture (the designs).
            child: phoneFocalAvatar
                ? AppAvatar(
                    url: author.avatarUrl,
                    radius: AppFocalPost.phoneAvatar / 2,
                    name: author.displayName,
                  )
                : homeReferenceStyle ||
                      replyReferenceStyle ||
                      threadReferenceStyle
                ? AppAvatar(
                    radius: avatarBox / 2,
                    threadPost: threadReferenceStyle,
                    url: author.avatarUrl,
                    name: author.displayName,
                    communityPost: communityReferenceStyle,
                  )
                : AppAvatar.sized(
                    url: author.avatarUrl,
                    size: avatarSize,
                    name: author.displayName,
                  ),
          ),
        ),
      ),
    );
    final avatar = homeReferenceStyle || threadReferenceStyle
        ? AppTapArea(child: avatarControl)
        : avatarControl;
    final authorButton = Semantics(
      button: !authorGone,
      label: authorLabel,
      excludeSemantics: true,
      child: InkWell(
        onTap: authorGone ? null : () => _openProfile(context, author.userId),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: replyReferenceStyle || threadReferenceStyle
                ? 0
                : homeReferenceStyle
                ? 40
                : AppSpacing.minTapTarget,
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
                    homeReferenceStyle: homeReferenceStyle,
                    replyReferenceStyle: replyReferenceStyle,
                    threadAuthor: replyReferenceStyle && threadAuthor,
                    threadReply: threadReplyStyle,
                    threadReferenceStyle: threadReferenceStyle,
                  ),
          ),
        ),
      ),
    );
    final header = Row(
      children: [
        Expanded(child: authorButton),
        if (threadPosition case final position?)
          Semantics(
            label: 'Post ${position.replaceFirst('/', ' of ')}',
            child: threadReferenceStyle
                ? Container(
                    margin: const EdgeInsetsDirectional.only(start: 6),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: lightThread
                          ? AppPostDetail.disabledLight
                          : theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: ExcludeSemantics(
                      child: Text(
                        position,
                        style: AppTextStyles.dzFootnote(theme).copyWith(
                          color: lightThread
                              ? AppThread.positionInk
                              : theme.colorScheme.onSurface,
                          fontWeight: FontWeight.w700,
                          height: 1.25,
                          letterSpacing: 0,
                        ),
                      ),
                    ),
                  )
                : AppStatusPill(label: position),
          ),
        _PostMenu(
          post: _post,
          isOwn: _isOwn,
          target: _menuTarget(original: isRepost ? embedded : null),
          compact: homeReferenceStyle || referenceLayout,
          showFollow: postDetailReferenceStyle,
          longPressOnly:
              (replyReferenceStyle ||
                  threadReferenceStyle ||
                  communityReferenceStyle) &&
              windowWidth < AppBreakpoints.mobile,
          graphActionsEnabled: graphActionsEnabled,
          reportsEnabled: reportsEnabled,
          onDelete: onDelete,
          pinControl: pinControl,
          moderationControl: moderationControl,
          onRelationshipChanged: onRelationshipChanged,
          onAddContext: _addContextAction(context),
        ),
      ],
    );

    final content = <Widget>[
      if (threadAuthor && !replyReferenceStyle)
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.xs),
          child: Semantics(
            label: 'Thread author',
            child: const AppStatusPill(
              label: 'Author',
              tone: AppStatusTone.info,
            ),
          ),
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
        if ((isRepost ? embedded!.contentLabel : _post.contentLabel) !=
                pb.ContentLabel.CONTENT_LABEL_UNSPECIFIED ||
            (!showsMedia &&
                (isRepost ? embedded!.madeWithAi : _post.madeWithAi)))
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                PostContentLabelBadge(
                  label: isRepost
                      ? embedded!.contentLabel
                      : _post.contentLabel,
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
        Padding(
          padding: EdgeInsets.only(
            top: threadReferenceStyle
                ? 4
                : replyReferenceStyle
                ? 3
                : homeReferenceStyle
                ? 8
                : 0,
          ),
          child: PostRichText(
            homeReferenceStyle: homeReferenceStyle,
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
                : postDetailReferenceStyle && asFocal
                ? AppTextStyles.dzBodyDetail(theme)
                : asFocal
                ? AppTextStyles.dzBodyDetail(theme).copyWith(
                    fontSize: AppFocalPost.bodySize,
                    height: AppFocalPost.bodyLineHeight / AppFocalPost.bodySize,
                  )
                : threadReferenceStyle
                ? AppTextStyles.dzBody(theme).copyWith(
                    color: lightThread ? AppPostDetail.inkLight : null,
                    letterSpacing: 0,
                  )
                : replyReferenceStyle
                ? AppTextStyles.dzBodyReply(theme)
                : homeReferenceStyle
                ? AppTextStyles.dzBody(theme)
                : theme.textTheme.bodyLarge,
            onOpenLink: (uri) => _openLink(context, uri),
            onOpenMention: (userId, handle) => _openProfile(context, userId),
            hashtagSearch: _searchOn(context),
            onHashtagTap: onHashtagTap ?? (tag) => _openHashtag(context, tag),
          ),
        ),
      ?_storyPill(context),
      for (final link in links)
        Padding(
          padding: EdgeInsets.only(top: replyReferenceStyle ? 8 : 10),
          child: PostLinkPreview(
            key: ValueKey(link),
            uri: link,
            compact: replyReferenceStyle,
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
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: ArticlePreviewCard(
            article: isRepost ? embedded!.article : _post.article,
          ),
        ),
      if (showsMedia) ...[
        SizedBox(height: homeReferenceStyle ? 10 : AppSpacing.sm),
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
          storyPill: placeholder == null ? _embedStoryPill(context) : null,
          onOpenLink: (uri) => _openEmbedLink(context, uri),
        ),
      ],
    ];

    // One order on every width (the artboards': ..., Save, Share). Phones
    // follow the canvas (the compact feed row, the spread opened post);
    // tablet and desktop keep their earlier distributed, edge-aligned
    // spacing.
    final barLayout = threadReferenceStyle
        ? PostActionBarLayout.thread
        : windowWidth >= AppBreakpoints.mobile
        ? PostActionBarLayout.distributed
        : replyReferenceStyle && threadReplyStyle
        ? PostActionBarLayout.threadReply
        : replyReferenceStyle
        ? PostActionBarLayout.reply
        : asFocal
        ? PostActionBarLayout.spread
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
            postDetailReferenceStyle: postDetailReferenceStyle,
            iconSize: asFocal
                ? (wideFocal
                      ? AppFocalPost.actionIcon
                      : AppFocalPost.actionIconPhone)
                : replyReferenceStyle
                ? 17
                : threadReferenceStyle
                ? AppIconSize.action
                : AppIconSize.postAction,
            layout: barLayout,
          )
        : engagementEnabled
        ? PostEngagementBar(
            view: view,
            onBeforeShare: _beforeShare(context),
            showReply: showReply,
            bookmarkEnabled: bookmarkEnabled,
            onReply: onReply,
            focal: asFocal,
            showFocalSummary: asFocal && !wideFocal,
            postDetailReferenceStyle: postDetailReferenceStyle,
            iconSize: asFocal
                ? (wideFocal
                      ? AppFocalPost.actionIcon
                      : AppFocalPost.actionIconPhone)
                : replyReferenceStyle
                ? 17
                : threadReferenceStyle
                ? AppIconSize.action
                : AppIconSize.postAction,
            layout: barLayout,
          )
        : null;

    final Widget row;
    if (asFocal) {
      final muted = theme.colorScheme.onSurfaceVariant;
      // The PostDetail designs: avatar and name, the text 12 dp below (16 dp
      // from the tablet width up), the full time (13 sp on phones, 15 sp
      // wider), then the actions between two hairlines (the lower one is the
      // list's divider or the inline reply entry's rule).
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
          SizedBox(
            height: postDetailReferenceStyle
                ? 14
                : wideFocal
                ? AppSpacing.md
                : AppSpacing.smd,
          ),
          ...content,
          if (created != null)
            Padding(
              padding: EdgeInsets.only(
                top: postDetailReferenceStyle ? 12 : AppSpacing.md,
              ),
              child: Builder(
                builder: (context) {
                  final time = Text(
                    formatPostTimestamp(created),
                    // Read as "9:11 PM, Nov 1, 2026", not with the dot.
                    semanticsLabel: formatPostTimestamp(created)
                        .replaceAll(' · ', ', '),
                    style:
                        (wideFocal || postDetailReferenceStyle
                                ? (postDetailReferenceStyle
                                      ? AppTextStyles.dzSubtitle(theme)
                                      : theme.textTheme.bodyLarge)
                                : theme.textTheme.bodySmall)
                            ?.copyWith(color: muted),
                  );
                  // Views beside the time, only when the server set the count
                  // and `post_views` is on.
                  final views = shownViewCount(context, _post);
                  if (views == null) return time;
                  if (postDetailReferenceStyle) {
                    return Text.rich(
                      TextSpan(
                        text: '${formatPostTimestamp(created)} · ',
                        children: [
                          TextSpan(
                            text: NumberFormat.decimalPattern().format(views),
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                          TextSpan(text: views == 1 ? ' view' : ' views'),
                        ],
                      ),
                      style: time.style,
                    );
                  }
                  return Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: AppSpacing.md,
                    runSpacing: AppSpacing.xs,
                    children: [
                      time,
                      PostViewsStat(
                        count: views,
                        iconSize: wideFocal ? AppIconSize.action : 16,
                      ),
                    ],
                  );
                },
              ),
            ),
          if (bar != null) ...[
            const SizedBox(height: AppSpacing.smd),
            Divider(
              height: 1,
              color: postDetailReferenceStyle
                  ? AppPostDetail.rule(context)
                  : null,
            ),
            bar,
            if (postDetailReferenceStyle)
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
      if (indentBody) {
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
            SizedBox(width: homeReferenceStyle ? 10 : kPostAvatarGap),
            Expanded(child: header),
          ],
        );
        if (bleedMedia) {
          final backEdge =
              !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS
              ? AppSize.iosBackSwipeEdge
              : 0.0;
          final slot = content.indexWhere((w) => w is _MediaSlot);
          final body = EdgeInsetsDirectional.only(
            start: gutter + avatarInset,
            end: gutter,
          );
          row = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.symmetric(horizontal: gutter),
                child: head,
              ),
              Padding(
                padding: body,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: content.sublist(0, slot),
                ),
              ),
              // On iOS the leftmost edge stays free for the back swipe: the
              // row bleeds to the right edge only (a touch there would scroll
              // the row instead of going back). Elsewhere it bleeds both ways.
              Padding(
                padding: EdgeInsetsDirectional.only(start: backEdge),
                child: mediaRow(gutter + avatarInset - backEdge, gutter),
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
            children: [
              head,
              Padding(
                padding: EdgeInsetsDirectional.only(start: avatarInset),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [...content, tail],
                ),
              ),
            ],
          );
        }
      }
    }

    // One context row: the repost label wins over the community label.
    final Widget? contextLabel = isRepost
        ? PostContextLabel.repost(
            reposter: _post.author,
            isOwn: _isOwn,
            homeReferenceStyle: homeReferenceStyle,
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

    // List rows (`.post`, 14 dp top and bottom): the 48dp boxes around the
    // avatar and the actions already carry whitespace, so the card adds less
    // of its own. The avatar's 42dp circle starts 14dp down, and the 48 dp
    // action boxes plus 8 dp end where the design's 36 dp row plus 14 dp
    // does. Tap targets stay 48dp. A context label (repost / community) on
    // top has no such box, so it keeps the full 12dp above it.
    final dense = !asFocal;
    final padded = Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        bleedMedia ? 0 : gutter,
        threadReferenceStyle
            ? AppThread.rowTop
            : postDetailReferenceStyle
            ? 14
            : nestedReply && replyReferenceStyle
            ? 6
            : replyReferenceStyle || homeReferenceStyle
            ? AppSpacing.smd
            : dense && contextLabel == null
            ? kPostListTop
            // A tappable label's 24 dp target carries a little whitespace.
            : contextLabel is PostContextLabel && contextLabel.onTap != null
            ? AppSpacing.sm
            : AppSpacing.smd,
        bleedMedia ? 0 : gutter,
        threadReferenceStyle
            ? AppSpacing.xs
            : postDetailReferenceStyle
            ? 0
            : replyReferenceStyle
            ? (previewOnly ? AppSpacing.smd : AppSpacing.xs)
            : previewOnly
            ? 14
            : homeReferenceStyle
            ? 2
            : dense && bar != null
            ? AppSpacing.sm
            : AppSpacing.smd,
      ),
      child: contextLabel == null
          ? row
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                bleedMedia
                    ? Padding(
                        padding: EdgeInsets.symmetric(horizontal: gutter),
                        child: contextLabel,
                      )
                    : contextLabel,
                if (homeReferenceStyle) const SizedBox(height: 8),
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

  Widget _withImpression(Widget child, {bool immediate = false}) {
    final countedId = impressionTargetId(view);
    if (countedId == null) return child;
    return ImpressionDetector(
      postId: countedId,
      immediate: immediate,
      child: child,
    );
  }
}

/// Marks where the media row goes while [PostCard] lays the card out around
/// it (never built).
class _MediaSlot extends SizedBox {
  const _MediaSlot();
}
