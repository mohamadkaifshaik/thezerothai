// This is a generated file - do not edit.
//
// Generated from dzeroth/posts/v1/posts.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:protobuf/protobuf.dart' as $pb;

class PostKind extends $pb.ProtobufEnum {
  static const PostKind POST_KIND_UNSPECIFIED =
      PostKind._(0, _omitEnumNames ? '' : 'POST_KIND_UNSPECIFIED');
  static const PostKind POST_KIND_POST =
      PostKind._(1, _omitEnumNames ? '' : 'POST_KIND_POST');
  static const PostKind POST_KIND_REPLY =
      PostKind._(2, _omitEnumNames ? '' : 'POST_KIND_REPLY');
  static const PostKind POST_KIND_QUOTE =
      PostKind._(3, _omitEnumNames ? '' : 'POST_KIND_QUOTE');

  /// Created by EngagementService.RepostPost; stored as a post doc authored by the reposter, with an
  /// embedded snapshot of the original, so pull timelines include it with no extra query. Its own counters stay 0:
  /// like, repost and quote actions apply to embedded.post_id, the original.
  static const PostKind POST_KIND_REPOST =
      PostKind._(4, _omitEnumNames ? '' : 'POST_KIND_REPOST');

  static const $core.List<PostKind> values = <PostKind>[
    POST_KIND_UNSPECIFIED,
    POST_KIND_POST,
    POST_KIND_REPLY,
    POST_KIND_QUOTE,
    POST_KIND_REPOST,
  ];

  static final $core.List<PostKind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 4);
  static PostKind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const PostKind._(super.value, super.name);
}

class Visibility extends $pb.ProtobufEnum {
  static const Visibility VISIBILITY_UNSPECIFIED =
      Visibility._(0, _omitEnumNames ? '' : 'VISIBILITY_UNSPECIFIED');
  static const Visibility VISIBILITY_PUBLIC =
      Visibility._(1, _omitEnumNames ? '' : 'VISIBILITY_PUBLIC');

  /// The author is protected: only the author and approved followers see the post. Computed at read time
  /// from the author's current setting (within 60 s); the stored post keeps PUBLIC, so the value follows the account
  /// when it protects or unprotects.
  static const Visibility VISIBILITY_FOLLOWERS =
      Visibility._(2, _omitEnumNames ? '' : 'VISIBILITY_FOLLOWERS');

  static const $core.List<Visibility> values = <Visibility>[
    VISIBILITY_UNSPECIFIED,
    VISIBILITY_PUBLIC,
    VISIBILITY_FOLLOWERS,
  ];

  static final $core.List<Visibility?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static Visibility? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const Visibility._(super.value, super.name);
}

/// Who may reply in a conversation. Set on the first post of a conversation (a root post or a quote);
/// replies carry the effective policy inherited from their parent. The conversation root's author may always reply.
class ReplyPolicy extends $pb.ProtobufEnum {
  /// Same as EVERYONE. Every post written before reply policies existed has it.
  static const ReplyPolicy REPLY_POLICY_UNSPECIFIED =
      ReplyPolicy._(0, _omitEnumNames ? '' : 'REPLY_POLICY_UNSPECIFIED');
  static const ReplyPolicy REPLY_POLICY_EVERYONE =
      ReplyPolicy._(1, _omitEnumNames ? '' : 'REPLY_POLICY_EVERYONE');

  /// Accounts the conversation root's author follows.
  static const ReplyPolicy REPLY_POLICY_FOLLOWING =
      ReplyPolicy._(2, _omitEnumNames ? '' : 'REPLY_POLICY_FOLLOWING');

  /// Accounts mentioned in the conversation root.
  static const ReplyPolicy REPLY_POLICY_MENTIONED_ONLY =
      ReplyPolicy._(3, _omitEnumNames ? '' : 'REPLY_POLICY_MENTIONED_ONLY');

  /// Not available yet: rejected with VALIDATION field "reply_policy". Declared (not reserved) so a later ADR can
  /// enable it without a new value.
  static const ReplyPolicy REPLY_POLICY_FOLLOWING_OF_FOLLOWING = ReplyPolicy._(
      4, _omitEnumNames ? '' : 'REPLY_POLICY_FOLLOWING_OF_FOLLOWING');

  /// Not available yet: rejected with VALIDATION field "reply_policy".
  static const ReplyPolicy REPLY_POLICY_VERIFIED =
      ReplyPolicy._(5, _omitEnumNames ? '' : 'REPLY_POLICY_VERIFIED');

  static const $core.List<ReplyPolicy> values = <ReplyPolicy>[
    REPLY_POLICY_UNSPECIFIED,
    REPLY_POLICY_EVERYONE,
    REPLY_POLICY_FOLLOWING,
    REPLY_POLICY_MENTIONED_ONLY,
    REPLY_POLICY_FOLLOWING_OF_FOLLOWING,
    REPLY_POLICY_VERIFIED,
  ];

  static final $core.List<ReplyPolicy?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 5);
  static ReplyPolicy? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ReplyPolicy._(super.value, super.name);
}

/// Whether the viewer may reply, as far as the server can tell without extra lookups. Advisory only:
/// CreatePost decides.
class ReplyPermission extends $pb.ProtobufEnum {
  /// An older server that does not compute it: treat as allowed.
  static const ReplyPermission REPLY_PERMISSION_UNSPECIFIED = ReplyPermission._(
      0, _omitEnumNames ? '' : 'REPLY_PERMISSION_UNSPECIFIED');
  static const ReplyPermission REPLY_PERMISSION_ALLOWED =
      ReplyPermission._(1, _omitEnumNames ? '' : 'REPLY_PERMISSION_ALLOWED');

  /// The viewer may not reply. On a post that carries `community` it means members only: the
  /// conversation belongs to that community and the viewer is not a JOINED member (or is banned); show "Only members of
  /// <community.name> can reply". A community conversation takes no reply_policy, so this is unambiguous, and there is no
  /// separate value: a client that predates communities already hides the reply box for it. On a post without the label
  /// (a hidden community root, or a reply in a community conversation) show "You can't reply to this conversation".
  static const ReplyPermission REPLY_PERMISSION_NOT_ALLOWED = ReplyPermission._(
      2, _omitEnumNames ? '' : 'REPLY_PERMISSION_NOT_ALLOWED');

  /// Not decided (e.g. a reply row in a restricted conversation, a FOLLOWING root in a timeline): show the policy
  /// label and let CreatePost decide.
  static const ReplyPermission REPLY_PERMISSION_UNKNOWN =
      ReplyPermission._(3, _omitEnumNames ? '' : 'REPLY_PERMISSION_UNKNOWN');

  static const $core.List<ReplyPermission> values = <ReplyPermission>[
    REPLY_PERMISSION_UNSPECIFIED,
    REPLY_PERMISSION_ALLOWED,
    REPLY_PERMISSION_NOT_ALLOWED,
    REPLY_PERMISSION_UNKNOWN,
  ];

  static final $core.List<ReplyPermission?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static ReplyPermission? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ReplyPermission._(super.value, super.name);
}

/// Why the viewer should not see a REPOST or QUOTE's embedded original (issue #152). Decided by the server from the
/// viewer's OWN block and mute lists (BLOCKED, MUTED) and, since private accounts, from whether the viewer may see a protected
/// embedded author (PROTECTED); an author who blocks the viewer is never reported here (GetPost answers NOT_FOUND for
/// that).
class EmbedViewerState extends $pb.ProtobufEnum {
  /// The embed may be shown, or the server did not compute it (older server, or the row has no embed): fall back to
  /// the client's local relationship cache.
  static const EmbedViewerState EMBED_VIEWER_STATE_UNSPECIFIED =
      EmbedViewerState._(
          0, _omitEnumNames ? '' : 'EMBED_VIEWER_STATE_UNSPECIFIED');

  /// The viewer blocks the embedded author.
  static const EmbedViewerState EMBED_VIEWER_STATE_BLOCKED =
      EmbedViewerState._(1, _omitEnumNames ? '' : 'EMBED_VIEWER_STATE_BLOCKED');

  /// The viewer mutes the embedded author.
  static const EmbedViewerState EMBED_VIEWER_STATE_MUTED =
      EmbedViewerState._(2, _omitEnumNames ? '' : 'EMBED_VIEWER_STATE_MUTED');

  /// The embedded author is protected and the viewer is neither that author nor a follower. The server
  /// stripped the embed's text and media (and its hashtags and mentions), keeping post_id and the author snapshot;
  /// render a protected-post placeholder. A QUOTE row carries it. A REPOST of such a post is dropped from feeds and
  /// lists, except on the caller's own profile, where the caller's REPOST is kept with this state (and
  /// reposted_by_viewer = true) so it can be undone; GetPost answers NOT_FOUND for it.
  static const EmbedViewerState EMBED_VIEWER_STATE_PROTECTED =
      EmbedViewerState._(
          3, _omitEnumNames ? '' : 'EMBED_VIEWER_STATE_PROTECTED');

  static const $core.List<EmbedViewerState> values = <EmbedViewerState>[
    EMBED_VIEWER_STATE_UNSPECIFIED,
    EMBED_VIEWER_STATE_BLOCKED,
    EMBED_VIEWER_STATE_MUTED,
    EMBED_VIEWER_STATE_PROTECTED,
  ];

  static final $core.List<EmbedViewerState?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static EmbedViewerState? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const EmbedViewerState._(super.value, super.name);
}

/// Lifecycle of a scheduled post.
class ScheduledPostStatus extends $pb.ProtobufEnum {
  static const ScheduledPostStatus SCHEDULED_POST_STATUS_UNSPECIFIED =
      ScheduledPostStatus._(
          0, _omitEnumNames ? '' : 'SCHEDULED_POST_STATUS_UNSPECIFIED');

  /// Waiting for publish_at.
  static const ScheduledPostStatus SCHEDULED_POST_STATUS_PENDING =
      ScheduledPostStatus._(
          1, _omitEnumNames ? '' : 'SCHEDULED_POST_STATUS_PENDING');

  /// Published as post_id. Text and media are no longer returned.
  static const ScheduledPostStatus SCHEDULED_POST_STATUS_PUBLISHED =
      ScheduledPostStatus._(
          2, _omitEnumNames ? '' : 'SCHEDULED_POST_STATUS_PUBLISHED');

  /// Cancelled by the user, or the account was being deleted at publish time. Text and media are no longer returned.
  static const ScheduledPostStatus SCHEDULED_POST_STATUS_CANCELLED =
      ScheduledPostStatus._(
          3, _omitEnumNames ? '' : 'SCHEDULED_POST_STATUS_CANCELLED');

  /// Not published; see failure. The draft is cleared (founder decision 2026-10-24), so text and media are not returned and
  /// the item cannot be rescheduled: the user dismisses it (CancelScheduledPost) and re-enters the post. One exception
  /// (founder decision 2026-12-30): NEEDS_PLUS keeps the text, never the media, until the item is dismissed or expires.
  static const ScheduledPostStatus SCHEDULED_POST_STATUS_FAILED =
      ScheduledPostStatus._(
          4, _omitEnumNames ? '' : 'SCHEDULED_POST_STATUS_FAILED');

  static const $core.List<ScheduledPostStatus> values = <ScheduledPostStatus>[
    SCHEDULED_POST_STATUS_UNSPECIFIED,
    SCHEDULED_POST_STATUS_PENDING,
    SCHEDULED_POST_STATUS_PUBLISHED,
    SCHEDULED_POST_STATUS_CANCELLED,
    SCHEDULED_POST_STATUS_FAILED,
  ];

  static final $core.List<ScheduledPostStatus?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 4);
  static ScheduledPostStatus? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ScheduledPostStatus._(super.value, super.name);
}

/// Why a scheduled post was not published (status FAILED).
class ScheduledPostFailure extends $pb.ProtobufEnum {
  static const ScheduledPostFailure SCHEDULED_POST_FAILURE_UNSPECIFIED =
      ScheduledPostFailure._(
          0, _omitEnumNames ? '' : 'SCHEDULED_POST_FAILURE_UNSPECIFIED');

  /// An image was missing, used by another post, or no longer READY at publish time.
  static const ScheduledPostFailure SCHEDULED_POST_FAILURE_MEDIA_UNAVAILABLE =
      ScheduledPostFailure._(
          1, _omitEnumNames ? '' : 'SCHEDULED_POST_FAILURE_MEDIA_UNAVAILABLE');

  /// No longer produced (the daily posts quota was removed); kept for items that failed with it earlier.
  static const ScheduledPostFailure SCHEDULED_POST_FAILURE_QUOTA_EXCEEDED =
      ScheduledPostFailure._(
          2, _omitEnumNames ? '' : 'SCHEDULED_POST_FAILURE_QUOTA_EXCEEDED');

  /// The account was suspended at publish time. Unsuspension does not revive the item.
  static const ScheduledPostFailure SCHEDULED_POST_FAILURE_ACCOUNT_RESTRICTED =
      ScheduledPostFailure._(
          3, _omitEnumNames ? '' : 'SCHEDULED_POST_FAILURE_ACCOUNT_RESTRICTED');

  /// The text no longer passes the post rules.
  static const ScheduledPostFailure SCHEDULED_POST_FAILURE_INVALID_CONTENT =
      ScheduledPostFailure._(
          4, _omitEnumNames ? '' : 'SCHEDULED_POST_FAILURE_INVALID_CONTENT');

  /// Not published within 6 h of publish_at (e.g. after an outage).
  static const ScheduledPostFailure SCHEDULED_POST_FAILURE_EXPIRED =
      ScheduledPostFailure._(
          5, _omitEnumNames ? '' : 'SCHEDULED_POST_FAILURE_EXPIRED');

  /// Repeated server errors.
  static const ScheduledPostFailure SCHEDULED_POST_FAILURE_INTERNAL =
      ScheduledPostFailure._(
          6, _omitEnumNames ? '' : 'SCHEDULED_POST_FAILURE_INTERNAL');

  /// Written by a newer server version that this one cannot publish.
  static const ScheduledPostFailure SCHEDULED_POST_FAILURE_UNSUPPORTED =
      ScheduledPostFailure._(
          7, _omitEnumNames ? '' : 'SCHEDULED_POST_FAILURE_UNSUPPORTED');

  /// The text is longer than a Free account may post, and Plus had ended by publish time. The only failure whose text is
  /// still returned (up to 7 days), so the user can keep it as a draft. A client built before this value sees UNSPECIFIED.
  static const ScheduledPostFailure SCHEDULED_POST_FAILURE_NEEDS_PLUS =
      ScheduledPostFailure._(
          8, _omitEnumNames ? '' : 'SCHEDULED_POST_FAILURE_NEEDS_PLUS');

  static const $core.List<ScheduledPostFailure> values = <ScheduledPostFailure>[
    SCHEDULED_POST_FAILURE_UNSPECIFIED,
    SCHEDULED_POST_FAILURE_MEDIA_UNAVAILABLE,
    SCHEDULED_POST_FAILURE_QUOTA_EXCEEDED,
    SCHEDULED_POST_FAILURE_ACCOUNT_RESTRICTED,
    SCHEDULED_POST_FAILURE_INVALID_CONTENT,
    SCHEDULED_POST_FAILURE_EXPIRED,
    SCHEDULED_POST_FAILURE_INTERNAL,
    SCHEDULED_POST_FAILURE_UNSUPPORTED,
    SCHEDULED_POST_FAILURE_NEEDS_PLUS,
  ];

  static final $core.List<ScheduledPostFailure?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 8);
  static ScheduledPostFailure? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ScheduledPostFailure._(super.value, super.name);
}

/// Author-chosen content classification on a post. Setting a non-UNSPECIFIED value on CreatePost or SchedulePost
/// requires FEATURE_CONTENT_LABELS on for the caller; existing labels keep rendering when the flag is off.
class ContentLabel extends $pb.ProtobufEnum {
  static const ContentLabel CONTENT_LABEL_UNSPECIFIED =
      ContentLabel._(0, _omitEnumNames ? '' : 'CONTENT_LABEL_UNSPECIFIED');
  static const ContentLabel CONTENT_LABEL_FACT =
      ContentLabel._(1, _omitEnumNames ? '' : 'CONTENT_LABEL_FACT');
  static const ContentLabel CONTENT_LABEL_OPINION =
      ContentLabel._(2, _omitEnumNames ? '' : 'CONTENT_LABEL_OPINION');
  static const ContentLabel CONTENT_LABEL_RUMOR =
      ContentLabel._(3, _omitEnumNames ? '' : 'CONTENT_LABEL_RUMOR');
  static const ContentLabel CONTENT_LABEL_HUMOR =
      ContentLabel._(4, _omitEnumNames ? '' : 'CONTENT_LABEL_HUMOR');
  static const ContentLabel CONTENT_LABEL_QUESTION =
      ContentLabel._(5, _omitEnumNames ? '' : 'CONTENT_LABEL_QUESTION');

  static const $core.List<ContentLabel> values = <ContentLabel>[
    CONTENT_LABEL_UNSPECIFIED,
    CONTENT_LABEL_FACT,
    CONTENT_LABEL_OPINION,
    CONTENT_LABEL_RUMOR,
    CONTENT_LABEL_HUMOR,
    CONTENT_LABEL_QUESTION,
  ];

  static final $core.List<ContentLabel?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 5);
  static ContentLabel? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ContentLabel._(super.value, super.name);
}

/// Why a post appears in a feed (FEATURE_FEED_EXPLAINER).
/// Precedence when multiple reasons apply: FOLLOWED > LIST > COMMUNITY > TRENDING.
/// Self-authored posts on Home leave feed_reason UNSPECIFIED.
class FeedReason extends $pb.ProtobufEnum {
  static const FeedReason FEED_REASON_UNSPECIFIED =
      FeedReason._(0, _omitEnumNames ? '' : 'FEED_REASON_UNSPECIFIED');
  static const FeedReason FEED_REASON_FOLLOWED =
      FeedReason._(1, _omitEnumNames ? '' : 'FEED_REASON_FOLLOWED');
  static const FeedReason FEED_REASON_COMMUNITY =
      FeedReason._(2, _omitEnumNames ? '' : 'FEED_REASON_COMMUNITY');
  static const FeedReason FEED_REASON_TRENDING =
      FeedReason._(3, _omitEnumNames ? '' : 'FEED_REASON_TRENDING');
  static const FeedReason FEED_REASON_LIST =
      FeedReason._(4, _omitEnumNames ? '' : 'FEED_REASON_LIST');

  static const $core.List<FeedReason> values = <FeedReason>[
    FEED_REASON_UNSPECIFIED,
    FEED_REASON_FOLLOWED,
    FEED_REASON_COMMUNITY,
    FEED_REASON_TRENDING,
    FEED_REASON_LIST,
  ];

  static final $core.List<FeedReason?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 4);
  static FeedReason? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const FeedReason._(super.value, super.name);
}

/// Where a community post stands with its community's post approval.
class CommunityPostState extends $pb.ProtobufEnum {
  /// Listed (or not a community post).
  static const CommunityPostState COMMUNITY_POST_STATE_UNSPECIFIED =
      CommunityPostState._(
          0, _omitEnumNames ? '' : 'COMMUNITY_POST_STATE_UNSPECIFIED');

  /// Waiting for a moderator.
  static const CommunityPostState COMMUNITY_POST_STATE_PENDING =
      CommunityPostState._(
          1, _omitEnumNames ? '' : 'COMMUNITY_POST_STATE_PENDING');

  /// A moderator declined it; it stays withheld.
  static const CommunityPostState COMMUNITY_POST_STATE_DECLINED =
      CommunityPostState._(
          2, _omitEnumNames ? '' : 'COMMUNITY_POST_STATE_DECLINED');

  static const $core.List<CommunityPostState> values = <CommunityPostState>[
    COMMUNITY_POST_STATE_UNSPECIFIED,
    COMMUNITY_POST_STATE_PENDING,
    COMMUNITY_POST_STATE_DECLINED,
  ];

  static final $core.List<CommunityPostState?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static CommunityPostState? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const CommunityPostState._(super.value, super.name);
}

class ReplySort extends $pb.ProtobufEnum {
  static const ReplySort REPLY_SORT_UNSPECIFIED =
      ReplySort._(0, _omitEnumNames ? '' : 'REPLY_SORT_UNSPECIFIED');
  static const ReplySort REPLY_SORT_CHRONOLOGICAL =
      ReplySort._(1, _omitEnumNames ? '' : 'REPLY_SORT_CHRONOLOGICAL');
  static const ReplySort REPLY_SORT_TOP =
      ReplySort._(2, _omitEnumNames ? '' : 'REPLY_SORT_TOP');
  static const ReplySort REPLY_SORT_NEWEST =
      ReplySort._(3, _omitEnumNames ? '' : 'REPLY_SORT_NEWEST');

  static const $core.List<ReplySort> values = <ReplySort>[
    REPLY_SORT_UNSPECIFIED,
    REPLY_SORT_CHRONOLOGICAL,
    REPLY_SORT_TOP,
    REPLY_SORT_NEWEST,
  ];

  static final $core.List<ReplySort?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static ReplySort? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ReplySort._(super.value, super.name);
}

const $core.bool _omitEnumNames =
    $core.bool.fromEnvironment('protobuf.omit_enum_names');
