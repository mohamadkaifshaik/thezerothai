// This is a generated file - do not edit.
//
// Generated from dzeroth/communities/v1/communities.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:protobuf/protobuf.dart' as $pb;

/// The caller's role in a community. Returned as viewer_role and CommunityMember.role; the client never
/// infers one. A new value is additive: a client that does not know a value treats it as NONE.
class CommunityRole extends $pb.ProtobufEnum {
  /// Not computed (an older server): treat as NONE.
  static const CommunityRole COMMUNITY_ROLE_UNSPECIFIED =
      CommunityRole._(0, _omitEnumNames ? '' : 'COMMUNITY_ROLE_UNSPECIFIED');

  /// The community's owner (always a JOINED member).
  static const CommunityRole COMMUNITY_ROLE_OWNER =
      CommunityRole._(1, _omitEnumNames ? '' : 'COMMUNITY_ROLE_OWNER');

  /// An appointed moderator (always a JOINED member, never the owner).
  static const CommunityRole COMMUNITY_ROLE_MODERATOR =
      CommunityRole._(2, _omitEnumNames ? '' : 'COMMUNITY_ROLE_MODERATOR');

  /// A JOINED member who holds no role.
  static const CommunityRole COMMUNITY_ROLE_MEMBER =
      CommunityRole._(3, _omitEnumNames ? '' : 'COMMUNITY_ROLE_MEMBER');

  /// Banned from this community: may read it, may not join, post or reply.
  static const CommunityRole COMMUNITY_ROLE_BANNED =
      CommunityRole._(4, _omitEnumNames ? '' : 'COMMUNITY_ROLE_BANNED');

  /// Anyone else (not a member, not banned).
  static const CommunityRole COMMUNITY_ROLE_NONE =
      CommunityRole._(5, _omitEnumNames ? '' : 'COMMUNITY_ROLE_NONE');

  /// Asked to join a PRIVATE community and not answered yet (JoinCommunity). Reads like NONE; Leave withdraws the request.
  static const CommunityRole COMMUNITY_ROLE_REQUESTED =
      CommunityRole._(6, _omitEnumNames ? '' : 'COMMUNITY_ROLE_REQUESTED');

  static const $core.List<CommunityRole> values = <CommunityRole>[
    COMMUNITY_ROLE_UNSPECIFIED,
    COMMUNITY_ROLE_OWNER,
    COMMUNITY_ROLE_MODERATOR,
    COMMUNITY_ROLE_MEMBER,
    COMMUNITY_ROLE_BANNED,
    COMMUNITY_ROLE_NONE,
    COMMUNITY_ROLE_REQUESTED,
  ];

  static final $core.List<CommunityRole?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 6);
  static CommunityRole? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const CommunityRole._(super.value, super.name);
}

class CommunityStatus extends $pb.ProtobufEnum {
  static const CommunityStatus COMMUNITY_STATUS_UNSPECIFIED = CommunityStatus._(
      0, _omitEnumNames ? '' : 'COMMUNITY_STATUS_UNSPECIFIED');
  static const CommunityStatus COMMUNITY_STATUS_ACTIVE =
      CommunityStatus._(1, _omitEnumNames ? '' : 'COMMUNITY_STATUS_ACTIVE');

  /// Read-only, out of the directory, still readable (header comment).
  static const CommunityStatus COMMUNITY_STATUS_ARCHIVED =
      CommunityStatus._(2, _omitEnumNames ? '' : 'COMMUNITY_STATUS_ARCHIVED');

  /// Taken offline by the platform. Only its owner ever receives it (GetCommunity, ListMyCommunities).
  static const CommunityStatus COMMUNITY_STATUS_SUSPENDED =
      CommunityStatus._(3, _omitEnumNames ? '' : 'COMMUNITY_STATUS_SUSPENDED');

  static const $core.List<CommunityStatus> values = <CommunityStatus>[
    COMMUNITY_STATUS_UNSPECIFIED,
    COMMUNITY_STATUS_ACTIVE,
    COMMUNITY_STATUS_ARCHIVED,
    COMMUNITY_STATUS_SUSPENDED,
  ];

  static final $core.List<CommunityStatus?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static CommunityStatus? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const CommunityStatus._(super.value, super.name);
}

/// Who may read a community's posts and members (F6). Fixed at creation (CreateCommunityRequest.visibility).
class CommunityVisibility extends $pb.ProtobufEnum {
  static const CommunityVisibility COMMUNITY_VISIBILITY_UNSPECIFIED =
      CommunityVisibility._(
          0, _omitEnumNames ? '' : 'COMMUNITY_VISIBILITY_UNSPECIFIED');

  /// Anyone signed in reads the feed, the posts and the member list.
  static const CommunityVisibility COMMUNITY_VISIBILITY_PUBLIC =
      CommunityVisibility._(
          1, _omitEnumNames ? '' : 'COMMUNITY_VISIBILITY_PUBLIC');

  /// The community itself (name, description, avatar, rules, member count, role holders) is listed and readable by
  /// everyone, but its posts, their replies and its member list are for members only (Visibility above).
  static const CommunityVisibility COMMUNITY_VISIBILITY_PRIVATE =
      CommunityVisibility._(
          2, _omitEnumNames ? '' : 'COMMUNITY_VISIBILITY_PRIVATE');

  static const $core.List<CommunityVisibility> values = <CommunityVisibility>[
    COMMUNITY_VISIBILITY_UNSPECIFIED,
    COMMUNITY_VISIBILITY_PUBLIC,
    COMMUNITY_VISIBILITY_PRIVATE,
  ];

  static final $core.List<CommunityVisibility?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static CommunityVisibility? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const CommunityVisibility._(super.value, super.name);
}

/// Which rows ListCommunityMembers returns. Named after the member doc's state, not a role.
/// A community's topic, picked by the owner from this fixed list.
class CommunityCategory extends $pb.ProtobufEnum {
  /// None picked (a community written before categories).
  static const CommunityCategory COMMUNITY_CATEGORY_UNSPECIFIED =
      CommunityCategory._(
          0, _omitEnumNames ? '' : 'COMMUNITY_CATEGORY_UNSPECIFIED');
  static const CommunityCategory COMMUNITY_CATEGORY_SPORTS =
      CommunityCategory._(1, _omitEnumNames ? '' : 'COMMUNITY_CATEGORY_SPORTS');
  static const CommunityCategory COMMUNITY_CATEGORY_TECH =
      CommunityCategory._(2, _omitEnumNames ? '' : 'COMMUNITY_CATEGORY_TECH');
  static const CommunityCategory COMMUNITY_CATEGORY_FOOD =
      CommunityCategory._(3, _omitEnumNames ? '' : 'COMMUNITY_CATEGORY_FOOD');
  static const CommunityCategory COMMUNITY_CATEGORY_ART =
      CommunityCategory._(4, _omitEnumNames ? '' : 'COMMUNITY_CATEGORY_ART');
  static const CommunityCategory COMMUNITY_CATEGORY_MUSIC =
      CommunityCategory._(5, _omitEnumNames ? '' : 'COMMUNITY_CATEGORY_MUSIC');
  static const CommunityCategory COMMUNITY_CATEGORY_GAMING =
      CommunityCategory._(6, _omitEnumNames ? '' : 'COMMUNITY_CATEGORY_GAMING');
  static const CommunityCategory COMMUNITY_CATEGORY_LEARNING =
      CommunityCategory._(
          7, _omitEnumNames ? '' : 'COMMUNITY_CATEGORY_LEARNING');
  static const CommunityCategory COMMUNITY_CATEGORY_OTHER =
      CommunityCategory._(8, _omitEnumNames ? '' : 'COMMUNITY_CATEGORY_OTHER');

  static const $core.List<CommunityCategory> values = <CommunityCategory>[
    COMMUNITY_CATEGORY_UNSPECIFIED,
    COMMUNITY_CATEGORY_SPORTS,
    COMMUNITY_CATEGORY_TECH,
    COMMUNITY_CATEGORY_FOOD,
    COMMUNITY_CATEGORY_ART,
    COMMUNITY_CATEGORY_MUSIC,
    COMMUNITY_CATEGORY_GAMING,
    COMMUNITY_CATEGORY_LEARNING,
    COMMUNITY_CATEGORY_OTHER,
  ];

  static final $core.List<CommunityCategory?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 8);
  static CommunityCategory? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const CommunityCategory._(super.value, super.name);
}

/// The order of the ListCommunities directory.
class CommunityDirectorySort extends $pb.ProtobufEnum {
  /// TOP.
  static const CommunityDirectorySort COMMUNITY_DIRECTORY_SORT_UNSPECIFIED =
      CommunityDirectorySort._(
          0, _omitEnumNames ? '' : 'COMMUNITY_DIRECTORY_SORT_UNSPECIFIED');

  /// Most members first.
  static const CommunityDirectorySort COMMUNITY_DIRECTORY_SORT_TOP =
      CommunityDirectorySort._(
          1, _omitEnumNames ? '' : 'COMMUNITY_DIRECTORY_SORT_TOP');

  /// Newest first.
  static const CommunityDirectorySort COMMUNITY_DIRECTORY_SORT_NEW =
      CommunityDirectorySort._(
          2, _omitEnumNames ? '' : 'COMMUNITY_DIRECTORY_SORT_NEW');

  static const $core.List<CommunityDirectorySort> values =
      <CommunityDirectorySort>[
    COMMUNITY_DIRECTORY_SORT_UNSPECIFIED,
    COMMUNITY_DIRECTORY_SORT_TOP,
    COMMUNITY_DIRECTORY_SORT_NEW,
  ];

  static final $core.List<CommunityDirectorySort?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static CommunityDirectorySort? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const CommunityDirectorySort._(super.value, super.name);
}

class CommunityMemberFilter extends $pb.ProtobufEnum {
  /// Same as JOINED.
  static const CommunityMemberFilter COMMUNITY_MEMBER_FILTER_UNSPECIFIED =
      CommunityMemberFilter._(
          0, _omitEnumNames ? '' : 'COMMUNITY_MEMBER_FILTER_UNSPECIFIED');

  /// JOINED members, the owner and moderators included.
  static const CommunityMemberFilter COMMUNITY_MEMBER_FILTER_JOINED =
      CommunityMemberFilter._(
          1, _omitEnumNames ? '' : 'COMMUNITY_MEMBER_FILTER_JOINED');

  /// Banned users. Owner and moderators only.
  static const CommunityMemberFilter COMMUNITY_MEMBER_FILTER_BANNED =
      CommunityMemberFilter._(
          2, _omitEnumNames ? '' : 'COMMUNITY_MEMBER_FILTER_BANNED');

  /// The owner and the moderators (roles OWNER and MODERATOR, from the community document), owner first, then the
  /// moderators by user id. Owner and moderators only.
  static const CommunityMemberFilter COMMUNITY_MEMBER_FILTER_MODERATORS =
      CommunityMemberFilter._(
          3, _omitEnumNames ? '' : 'COMMUNITY_MEMBER_FILTER_MODERATORS');

  /// Pending join requests of a PRIVATE community, oldest first (since = requestedAt). Owner and moderators only. Rows have
  /// role REQUESTED; answer each with SetMemberRole APPROVE_REQUEST or DECLINE_REQUEST.
  static const CommunityMemberFilter COMMUNITY_MEMBER_FILTER_REQUESTED =
      CommunityMemberFilter._(
          4, _omitEnumNames ? '' : 'COMMUNITY_MEMBER_FILTER_REQUESTED');

  static const $core.List<CommunityMemberFilter> values =
      <CommunityMemberFilter>[
    COMMUNITY_MEMBER_FILTER_UNSPECIFIED,
    COMMUNITY_MEMBER_FILTER_JOINED,
    COMMUNITY_MEMBER_FILTER_BANNED,
    COMMUNITY_MEMBER_FILTER_MODERATORS,
    COMMUNITY_MEMBER_FILTER_REQUESTED,
  ];

  static final $core.List<CommunityMemberFilter?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 4);
  static CommunityMemberFilter? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const CommunityMemberFilter._(super.value, super.name);
}

/// What SetMemberRole does to its target.
class MemberRoleAction extends $pb.ProtobufEnum {
  static const MemberRoleAction MEMBER_ROLE_ACTION_UNSPECIFIED =
      MemberRoleAction._(
          0, _omitEnumNames ? '' : 'MEMBER_ROLE_ACTION_UNSPECIFIED');

  /// Owner or moderator; the target is a plain member or a non-member.
  static const MemberRoleAction MEMBER_ROLE_ACTION_BAN =
      MemberRoleAction._(1, _omitEnumNames ? '' : 'MEMBER_ROLE_ACTION_BAN');

  /// Owner or moderator; deletes the ban record.
  static const MemberRoleAction MEMBER_ROLE_ACTION_UNBAN =
      MemberRoleAction._(2, _omitEnumNames ? '' : 'MEMBER_ROLE_ACTION_UNBAN');

  /// Owner only; the target is a JOINED member.
  static const MemberRoleAction MEMBER_ROLE_ACTION_MAKE_MODERATOR =
      MemberRoleAction._(
          3, _omitEnumNames ? '' : 'MEMBER_ROLE_ACTION_MAKE_MODERATOR');

  /// Owner only; the moderator stays a member.
  static const MemberRoleAction MEMBER_ROLE_ACTION_REMOVE_MODERATOR =
      MemberRoleAction._(
          4, _omitEnumNames ? '' : 'MEMBER_ROLE_ACTION_REMOVE_MODERATOR');

  /// Owner or moderator; a JOINED plain member leaves without a ban and may join again.
  static const MemberRoleAction MEMBER_ROLE_ACTION_REMOVE_MEMBER =
      MemberRoleAction._(
          5, _omitEnumNames ? '' : 'MEMBER_ROLE_ACTION_REMOVE_MEMBER');

  /// Owner only; a moderator becomes the owner and the former owner becomes a moderator.
  static const MemberRoleAction MEMBER_ROLE_ACTION_TRANSFER_OWNERSHIP =
      MemberRoleAction._(
          6, _omitEnumNames ? '' : 'MEMBER_ROLE_ACTION_TRANSFER_OWNERSHIP');

  /// Owner or moderator; the target's pending join request becomes a membership (member_count + 1) and they are notified.
  /// At the target's COMMUNITIES_MAX_JOINED => LIMIT_REACHED "communities_joined". No pending request => success, unchanged.
  static const MemberRoleAction MEMBER_ROLE_ACTION_APPROVE_REQUEST =
      MemberRoleAction._(
          7, _omitEnumNames ? '' : 'MEMBER_ROLE_ACTION_APPROVE_REQUEST');

  /// Owner or moderator; the target's pending join request is declined (no notification). They may ask again after
  /// 7 days. No pending request => success, unchanged.
  static const MemberRoleAction MEMBER_ROLE_ACTION_DECLINE_REQUEST =
      MemberRoleAction._(
          8, _omitEnumNames ? '' : 'MEMBER_ROLE_ACTION_DECLINE_REQUEST');

  static const $core.List<MemberRoleAction> values = <MemberRoleAction>[
    MEMBER_ROLE_ACTION_UNSPECIFIED,
    MEMBER_ROLE_ACTION_BAN,
    MEMBER_ROLE_ACTION_UNBAN,
    MEMBER_ROLE_ACTION_MAKE_MODERATOR,
    MEMBER_ROLE_ACTION_REMOVE_MODERATOR,
    MEMBER_ROLE_ACTION_REMOVE_MEMBER,
    MEMBER_ROLE_ACTION_TRANSFER_OWNERSHIP,
    MEMBER_ROLE_ACTION_APPROVE_REQUEST,
    MEMBER_ROLE_ACTION_DECLINE_REQUEST,
  ];

  static final $core.List<MemberRoleAction?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 8);
  static MemberRoleAction? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const MemberRoleAction._(super.value, super.name);
}

/// One moderation-log action. A new value is additive: a client that does not know one shows a generic
/// "Moderation action".
class ModerationLogAction extends $pb.ProtobufEnum {
  static const ModerationLogAction MODERATION_LOG_ACTION_UNSPECIFIED =
      ModerationLogAction._(
          0, _omitEnumNames ? '' : 'MODERATION_LOG_ACTION_UNSPECIFIED');

  /// A post or a reply was hidden from the community view (post_id set).
  static const ModerationLogAction MODERATION_LOG_ACTION_HIDE =
      ModerationLogAction._(
          1, _omitEnumNames ? '' : 'MODERATION_LOG_ACTION_HIDE');

  /// A hidden post or reply was restored (post_id set). With the platform as actor (ModerationLogEntry.actor) and
  /// post_id "": one bulk restore by `opsctl community restore-hidden`, one entry per run however many posts it
  /// restored.
  static const ModerationLogAction MODERATION_LOG_ACTION_RESTORE =
      ModerationLogAction._(
          2, _omitEnumNames ? '' : 'MODERATION_LOG_ACTION_RESTORE');

  /// target was banned.
  static const ModerationLogAction MODERATION_LOG_ACTION_BAN =
      ModerationLogAction._(
          3, _omitEnumNames ? '' : 'MODERATION_LOG_ACTION_BAN');

  /// target was unbanned.
  static const ModerationLogAction MODERATION_LOG_ACTION_UNBAN =
      ModerationLogAction._(
          4, _omitEnumNames ? '' : 'MODERATION_LOG_ACTION_UNBAN');

  /// target was made a moderator.
  static const ModerationLogAction MODERATION_LOG_ACTION_MAKE_MODERATOR =
      ModerationLogAction._(
          5, _omitEnumNames ? '' : 'MODERATION_LOG_ACTION_MAKE_MODERATOR');

  /// target's moderator role was removed.
  static const ModerationLogAction MODERATION_LOG_ACTION_REMOVE_MODERATOR =
      ModerationLogAction._(
          6, _omitEnumNames ? '' : 'MODERATION_LOG_ACTION_REMOVE_MODERATOR');

  /// The owner edited the name, description or rules.
  static const ModerationLogAction MODERATION_LOG_ACTION_EDIT =
      ModerationLogAction._(
          7, _omitEnumNames ? '' : 'MODERATION_LOG_ACTION_EDIT');

  /// The actor, a moderator, left the community.
  static const ModerationLogAction MODERATION_LOG_ACTION_MODERATOR_LEFT =
      ModerationLogAction._(
          8, _omitEnumNames ? '' : 'MODERATION_LOG_ACTION_MODERATOR_LEFT');

  /// Ownership moved to target: the owner (actor) transferred it, or the owner deleted the account (actor_deleted); or
  /// the community was archived on the owner's request with no new owner (target unset, target_deleted false).
  static const ModerationLogAction MODERATION_LOG_ACTION_OWNER_HANDOVER =
      ModerationLogAction._(
          9, _omitEnumNames ? '' : 'MODERATION_LOG_ACTION_OWNER_HANDOVER');

  /// target was removed from the community without a ban (they may join again).
  static const ModerationLogAction MODERATION_LOG_ACTION_REMOVE_MEMBER =
      ModerationLogAction._(
          10, _omitEnumNames ? '' : 'MODERATION_LOG_ACTION_REMOVE_MEMBER');

  /// A post was pinned to the top of the feed (post_id set).
  static const ModerationLogAction MODERATION_LOG_ACTION_PIN =
      ModerationLogAction._(
          11, _omitEnumNames ? '' : 'MODERATION_LOG_ACTION_PIN');

  /// A post was unpinned (post_id set). A hide that unpins writes its HIDE entry only.
  static const ModerationLogAction MODERATION_LOG_ACTION_UNPIN =
      ModerationLogAction._(
          12, _omitEnumNames ? '' : 'MODERATION_LOG_ACTION_UNPIN');

  /// target's join request was approved.
  static const ModerationLogAction MODERATION_LOG_ACTION_APPROVE_REQUEST =
      ModerationLogAction._(
          13, _omitEnumNames ? '' : 'MODERATION_LOG_ACTION_APPROVE_REQUEST');

  /// target's join request was declined.
  static const ModerationLogAction MODERATION_LOG_ACTION_DECLINE_REQUEST =
      ModerationLogAction._(
          14, _omitEnumNames ? '' : 'MODERATION_LOG_ACTION_DECLINE_REQUEST');

  /// A waiting post was approved (post_id set).
  static const ModerationLogAction MODERATION_LOG_ACTION_APPROVE_POST =
      ModerationLogAction._(
          15, _omitEnumNames ? '' : 'MODERATION_LOG_ACTION_APPROVE_POST');

  /// A waiting post was declined (post_id set).
  static const ModerationLogAction MODERATION_LOG_ACTION_DECLINE_POST =
      ModerationLogAction._(
          16, _omitEnumNames ? '' : 'MODERATION_LOG_ACTION_DECLINE_POST');

  static const $core.List<ModerationLogAction> values = <ModerationLogAction>[
    MODERATION_LOG_ACTION_UNSPECIFIED,
    MODERATION_LOG_ACTION_HIDE,
    MODERATION_LOG_ACTION_RESTORE,
    MODERATION_LOG_ACTION_BAN,
    MODERATION_LOG_ACTION_UNBAN,
    MODERATION_LOG_ACTION_MAKE_MODERATOR,
    MODERATION_LOG_ACTION_REMOVE_MODERATOR,
    MODERATION_LOG_ACTION_EDIT,
    MODERATION_LOG_ACTION_MODERATOR_LEFT,
    MODERATION_LOG_ACTION_OWNER_HANDOVER,
    MODERATION_LOG_ACTION_REMOVE_MEMBER,
    MODERATION_LOG_ACTION_PIN,
    MODERATION_LOG_ACTION_UNPIN,
    MODERATION_LOG_ACTION_APPROVE_REQUEST,
    MODERATION_LOG_ACTION_DECLINE_REQUEST,
    MODERATION_LOG_ACTION_APPROVE_POST,
    MODERATION_LOG_ACTION_DECLINE_POST,
  ];

  static final $core.List<ModerationLogAction?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 16);
  static ModerationLogAction? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ModerationLogAction._(super.value, super.name);
}

/// Which new root posts and quotes wait for a moderator before the community lists them (Post approval). Replies are
/// never held. The owner and moderators are never held.
class CommunityPostApproval extends $pb.ProtobufEnum {
  /// Unset: OFF on read; on UpdateCommunity, unchanged.
  static const CommunityPostApproval COMMUNITY_POST_APPROVAL_UNSPECIFIED =
      CommunityPostApproval._(
          0, _omitEnumNames ? '' : 'COMMUNITY_POST_APPROVAL_UNSPECIFIED');

  /// Every member's post is listed at once (the default).
  static const CommunityPostApproval COMMUNITY_POST_APPROVAL_OFF =
      CommunityPostApproval._(
          1, _omitEnumNames ? '' : 'COMMUNITY_POST_APPROVAL_OFF');

  /// Posts by members who joined less than 7 days ago wait for approval.
  static const CommunityPostApproval COMMUNITY_POST_APPROVAL_NEW_MEMBERS =
      CommunityPostApproval._(
          2, _omitEnumNames ? '' : 'COMMUNITY_POST_APPROVAL_NEW_MEMBERS');

  /// Every member's post waits for approval.
  static const CommunityPostApproval COMMUNITY_POST_APPROVAL_ALL =
      CommunityPostApproval._(
          3, _omitEnumNames ? '' : 'COMMUNITY_POST_APPROVAL_ALL');

  static const $core.List<CommunityPostApproval> values =
      <CommunityPostApproval>[
    COMMUNITY_POST_APPROVAL_UNSPECIFIED,
    COMMUNITY_POST_APPROVAL_OFF,
    COMMUNITY_POST_APPROVAL_NEW_MEMBERS,
    COMMUNITY_POST_APPROVAL_ALL,
  ];

  static final $core.List<CommunityPostApproval?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static CommunityPostApproval? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const CommunityPostApproval._(super.value, super.name);
}

const $core.bool _omitEnumNames =
    $core.bool.fromEnvironment('protobuf.omit_enum_names');
