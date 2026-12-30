// This is a generated file - do not edit.
//
// Generated from dzeroth/identity/v1/identity.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:async' as $async;
import 'dart:core' as $core;

import 'package:fixnum/fixnum.dart' as $fixnum;
import 'package:protobuf/protobuf.dart' as $pb;
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as $0;

import '../../common/v1/common.pb.dart' as $1;
import 'identity.pbenum.dart';

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

export 'identity.pbenum.dart';

class Profile extends $pb.GeneratedMessage {
  factory Profile({
    $core.String? userId,
    $core.String? handle,
    $core.String? displayName,
    $core.String? bio,
    $core.String? avatarUrl,
    $core.String? avatarThumbUrl,
    $core.bool? isPrivate,
    $core.bool? verified,
    $fixnum.Int64? followersCount,
    $fixnum.Int64? followingCount,
    $fixnum.Int64? postsCount,
    $0.Timestamp? createdAt,
    $core.String? location,
    $core.String? website,
    $core.String? pinnedPostId,
    $core.bool? subscriptionVerified,
    DmPolicy? dmPolicy,
    $core.bool? readReceipts,
    $core.String? publicId,
    $core.String? profileStatus,
    $core.bool? limitsReplies,
    DefaultReplyPolicy? defaultReplyPolicy,
    $1.VerificationTier? verificationTier,
    $core.Iterable<SocialLink>? socialLinks,
    $core.String? locationCityId,
    $core.bool? groupAddsOff,
  }) {
    final result = Profile._();
    if (userId != null) result.userId = userId;
    if (handle != null) result.handle = handle;
    if (displayName != null) result.displayName = displayName;
    if (bio != null) result.bio = bio;
    if (avatarUrl != null) result.avatarUrl = avatarUrl;
    if (avatarThumbUrl != null) result.avatarThumbUrl = avatarThumbUrl;
    if (isPrivate != null) result.isPrivate = isPrivate;
    if (verified != null) result.verified = verified;
    if (followersCount != null) result.followersCount = followersCount;
    if (followingCount != null) result.followingCount = followingCount;
    if (postsCount != null) result.postsCount = postsCount;
    if (createdAt != null) result.createdAt = createdAt;
    if (location != null) result.location = location;
    if (website != null) result.website = website;
    if (pinnedPostId != null) result.pinnedPostId = pinnedPostId;
    if (subscriptionVerified != null)
      result.subscriptionVerified = subscriptionVerified;
    if (dmPolicy != null) result.dmPolicy = dmPolicy;
    if (readReceipts != null) result.readReceipts = readReceipts;
    if (publicId != null) result.publicId = publicId;
    if (profileStatus != null) result.profileStatus = profileStatus;
    if (limitsReplies != null) result.limitsReplies = limitsReplies;
    if (defaultReplyPolicy != null)
      result.defaultReplyPolicy = defaultReplyPolicy;
    if (verificationTier != null) result.verificationTier = verificationTier;
    if (socialLinks != null) result.socialLinks.addAll(socialLinks);
    if (locationCityId != null) result.locationCityId = locationCityId;
    if (groupAddsOff != null) result.groupAddsOff = groupAddsOff;
    return result;
  }

  Profile._();

  factory Profile.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Profile()..mergeFromBuffer(data, registry);
  factory Profile.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Profile()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Profile',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.identity.v1'),
      createEmptyInstance: Profile.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'userId')
    ..aOS(2, _omitFieldNames ? '' : 'handle')
    ..aOS(3, _omitFieldNames ? '' : 'displayName')
    ..aOS(4, _omitFieldNames ? '' : 'bio')
    ..aOS(5, _omitFieldNames ? '' : 'avatarUrl')
    ..aOS(6, _omitFieldNames ? '' : 'avatarThumbUrl')
    ..aOB(7, _omitFieldNames ? '' : 'isPrivate')
    ..aOB(8, _omitFieldNames ? '' : 'verified')
    ..aInt64(9, _omitFieldNames ? '' : 'followersCount')
    ..aInt64(10, _omitFieldNames ? '' : 'followingCount')
    ..aInt64(11, _omitFieldNames ? '' : 'postsCount')
    ..aOM<$0.Timestamp>(12, _omitFieldNames ? '' : 'createdAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..aOS(15, _omitFieldNames ? '' : 'location')
    ..aOS(16, _omitFieldNames ? '' : 'website')
    ..aOS(17, _omitFieldNames ? '' : 'pinnedPostId')
    ..aOB(18, _omitFieldNames ? '' : 'subscriptionVerified')
    ..aE<DmPolicy>(19, _omitFieldNames ? '' : 'dmPolicy',
        enumValues: DmPolicy.values)
    ..aOB(20, _omitFieldNames ? '' : 'readReceipts')
    ..aOS(21, _omitFieldNames ? '' : 'publicId')
    ..aOS(22, _omitFieldNames ? '' : 'profileStatus')
    ..aOB(23, _omitFieldNames ? '' : 'limitsReplies')
    ..aE<DefaultReplyPolicy>(24, _omitFieldNames ? '' : 'defaultReplyPolicy',
        enumValues: DefaultReplyPolicy.values)
    ..aE<$1.VerificationTier>(25, _omitFieldNames ? '' : 'verificationTier',
        enumValues: $1.VerificationTier.values)
    ..pPM<SocialLink>(26, _omitFieldNames ? '' : 'socialLinks',
        subBuilder: SocialLink.$_createMessage)
    ..aOS(27, _omitFieldNames ? '' : 'locationCityId')
    ..aOB(28, _omitFieldNames ? '' : 'groupAddsOff')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Profile clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Profile copyWith(void Function(Profile) updates) =>
      super.copyWith((message) => updates(message as Profile)) as Profile;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Profile() / Profile.new instead')
  static Profile create() => Profile._();
  static $pb.GeneratedMessage $_createMessage() => Profile._();
  @$core.override
  Profile createEmptyInstance() => Profile._();
  @$core.pragma('dart2js:noInline')
  static Profile getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Profile>(Profile.$_createMessage);
  static Profile? _defaultInstance;

  /// Deprecated for display and links (FEATURE_PUBLIC_IDS): use public_id. Always set. With FEATURE_PUBLIC_IDS off for the
  /// caller it holds the Firebase uid; with it on, the edge translates it to the public id (common/v1/options.proto,
  /// user_ref).
  @$pb.TagNumber(1)
  $core.String get userId => $_getSZ(0);
  @$pb.TagNumber(1)
  set userId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasUserId() => $_has(0);
  @$pb.TagNumber(1)
  void clearUserId() => $_clearField(1);

  /// Display form; uniqueness is on the lower-cased form. 3-15 chars, [A-Za-z0-9_].
  @$pb.TagNumber(2)
  $core.String get handle => $_getSZ(1);
  @$pb.TagNumber(2)
  set handle($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasHandle() => $_has(1);
  @$pb.TagNumber(2)
  void clearHandle() => $_clearField(2);

  /// 1-50 chars after NFC normalization.
  @$pb.TagNumber(3)
  $core.String get displayName => $_getSZ(2);
  @$pb.TagNumber(3)
  set displayName($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasDisplayName() => $_has(2);
  @$pb.TagNumber(3)
  void clearDisplayName() => $_clearField(3);

  /// <= 160 chars.
  @$pb.TagNumber(4)
  $core.String get bio => $_getSZ(3);
  @$pb.TagNumber(4)
  set bio($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasBio() => $_has(3);
  @$pb.TagNumber(4)
  void clearBio() => $_clearField(4);

  /// 400 px avatar; empty if none.
  @$pb.TagNumber(5)
  $core.String get avatarUrl => $_getSZ(4);
  @$pb.TagNumber(5)
  set avatarUrl($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasAvatarUrl() => $_has(4);
  @$pb.TagNumber(5)
  void clearAvatarUrl() => $_clearField(5);

  /// 96 px avatar for lists; empty if none.
  @$pb.TagNumber(6)
  $core.String get avatarThumbUrl => $_getSZ(5);
  @$pb.TagNumber(6)
  set avatarThumbUrl($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasAvatarThumbUrl() => $_has(5);
  @$pb.TagNumber(6)
  void clearAvatarThumbUrl() => $_clearField(6);

  /// True when the account is protected: its posts, its followers and following lists and its pinned post
  /// are shown only to the account and its approved followers. The profile itself (this message, counts included)
  /// stays public. Set with UpdateProfile.is_private.
  @$pb.TagNumber(7)
  $core.bool get isPrivate => $_getBF(6);
  @$pb.TagNumber(7)
  set isPrivate($core.bool value) => $_setBool(6, value);
  @$pb.TagNumber(7)
  $core.bool hasIsPrivate() => $_has(6);
  @$pb.TagNumber(7)
  void clearIsPrivate() => $_clearField(7);

  /// Gold tick: a brand verified by the team. It wins over subscription_verified.
  @$pb.TagNumber(8)
  $core.bool get verified => $_getBF(7);
  @$pb.TagNumber(8)
  set verified($core.bool value) => $_setBool(7, value);
  @$pb.TagNumber(8)
  $core.bool hasVerified() => $_has(7);
  @$pb.TagNumber(8)
  void clearVerified() => $_clearField(8);

  @$pb.TagNumber(9)
  $fixnum.Int64 get followersCount => $_getI64(8);
  @$pb.TagNumber(9)
  set followersCount($fixnum.Int64 value) => $_setInt64(8, value);
  @$pb.TagNumber(9)
  $core.bool hasFollowersCount() => $_has(8);
  @$pb.TagNumber(9)
  void clearFollowersCount() => $_clearField(9);

  @$pb.TagNumber(10)
  $fixnum.Int64 get followingCount => $_getI64(9);
  @$pb.TagNumber(10)
  set followingCount($fixnum.Int64 value) => $_setInt64(9, value);
  @$pb.TagNumber(10)
  $core.bool hasFollowingCount() => $_has(9);
  @$pb.TagNumber(10)
  void clearFollowingCount() => $_clearField(10);

  @$pb.TagNumber(11)
  $fixnum.Int64 get postsCount => $_getI64(10);
  @$pb.TagNumber(11)
  set postsCount($fixnum.Int64 value) => $_setInt64(10, value);
  @$pb.TagNumber(11)
  $core.bool hasPostsCount() => $_has(10);
  @$pb.TagNumber(11)
  void clearPostsCount() => $_clearField(11);

  /// Clients render "Joined Month YYYY" from this (no extra field).
  @$pb.TagNumber(12)
  $0.Timestamp get createdAt => $_getN(11);
  @$pb.TagNumber(12)
  set createdAt($0.Timestamp value) => $_setField(12, value);
  @$pb.TagNumber(12)
  $core.bool hasCreatedAt() => $_has(11);
  @$pb.TagNumber(12)
  void clearCreatedAt() => $_clearField(12);
  @$pb.TagNumber(12)
  $0.Timestamp ensureCreatedAt() => $_ensure(11);

  /// Free-text location, <= 30 code points, single line; empty if none.
  @$pb.TagNumber(15)
  $core.String get location => $_getSZ(12);
  @$pb.TagNumber(15)
  set location($core.String value) => $_setString(12, value);
  @$pb.TagNumber(15)
  $core.bool hasLocation() => $_has(12);
  @$pb.TagNumber(15)
  void clearLocation() => $_clearField(15);

  /// An absolute http(s) URL, <= 100 characters, as typed except the lower-cased scheme; empty if none.
  /// Show the host only (punycode for a non-ASCII host) and open it outside the app. The server never fetches it.
  /// Always empty while FEATURE_PROFILE_EXTRAS is globally off (Amendment 1 A1), the owner's view included, so an owner
  /// cannot offer Remove for it then; the stored value returns when the flag is back on.
  @$pb.TagNumber(16)
  $core.String get website => $_getSZ(13);
  @$pb.TagNumber(16)
  set website($core.String value) => $_setString(13, value);
  @$pb.TagNumber(16)
  $core.bool hasWebsite() => $_has(13);
  @$pb.TagNumber(16)
  void clearWebsite() => $_clearField(16);

  /// The owner's one pinned post; empty if none, and always empty while FEATURE_PROFILE_EXTRAS is
  /// globally off. Render it with PostsService.GetPost; NOT_FOUND (deleted or taken down) => hide the pinned row.
  /// Cleared by the server when the post is deleted; a takedown keeps it, so a restore brings the pin back.
  /// Also empty for a caller who may not see a protected account's posts: neither the account nor a
  /// follower of it.
  @$pb.TagNumber(17)
  $core.String get pinnedPostId => $_getSZ(14);
  @$pb.TagNumber(17)
  set pinnedPostId($core.String value) => $_setString(14, value);
  @$pb.TagNumber(17)
  $core.bool hasPinnedPostId() => $_has(14);
  @$pb.TagNumber(17)
  void clearPinnedPostId() => $_clearField(17);

  /// Teal tick: an active Plus subscription. Set only by trusted subscription administration after confirming
  /// an active paid subscription; unrelated to verified identity or email status.
  @$pb.TagNumber(18)
  $core.bool get subscriptionVerified => $_getBF(15);
  @$pb.TagNumber(18)
  set subscriptionVerified($core.bool value) => $_setBool(15, value);
  @$pb.TagNumber(18)
  $core.bool hasSubscriptionVerified() => $_has(15);
  @$pb.TagNumber(18)
  void clearSubscriptionVerified() => $_clearField(18);

  /// Who can start a direct message with this account (F9). UNSPECIFIED means EVERYONE_REQUESTS (today's behaviour).
  /// Always UNSPECIFIED while FEATURE_DM_POLICY is globally off, in every Profile including the owner's own; the stored
  /// value returns when the flag is back on. Clients grey out a recipient whose policy is FOLLOWING_ONLY unless that
  /// account follows the caller (the server decides: SendMessage answers CANNOT_MESSAGE).
  @$pb.TagNumber(19)
  DmPolicy get dmPolicy => $_getN(16);
  @$pb.TagNumber(19)
  set dmPolicy(DmPolicy value) => $_setField(19, value);
  @$pb.TagNumber(19)
  $core.bool hasDmPolicy() => $_has(16);
  @$pb.TagNumber(19)
  void clearDmPolicy() => $_clearField(19);

  /// The caller's own "Read receipts" setting (F3), owner only: false in every Profile of another user, and always false
  /// while FEATURE_READ_RECEIPTS is globally off. Default false (off, opt-in). It is reciprocal: with it off the caller
  /// neither sends receipts (MarkConversationRead stores no read time for the peer) nor sees any (Conversation.peer_read_at
  /// is never set). The stored value returns when the flag is back on.
  @$pb.TagNumber(20)
  $core.bool get readReceipts => $_getBF(17);
  @$pb.TagNumber(20)
  set readReceipts($core.bool value) => $_setBool(17, value);
  @$pb.TagNumber(20)
  $core.bool hasReadReceipts() => $_has(17);
  @$pb.TagNumber(20)
  void clearReadReceipts() => $_clearField(20);

  /// The user's public id (FEATURE_PUBLIC_IDS): "u" + 26 lower-case base32 characters, random and immutable, never
  /// derived from the uid or a time. With FEATURE_PUBLIC_IDS on for the caller, user_id and public_id both hold the
  /// public id; an account that has none is sent as the placeholder id "uzzzzzzzzzzzzzzzzzzzzzzzzzz" in both. With the
  /// flag off for the caller it is "" and clients use user_id. "Is this me" compares it with GetMe's profile.public_id.
  @$pb.TagNumber(21)
  $core.String get publicId => $_getSZ(18);
  @$pb.TagNumber(21)
  set publicId($core.String value) => $_setString(18, value);
  @$pb.TagNumber(21)
  $core.bool hasPublicId() => $_has(18);
  @$pb.TagNumber(21)
  void clearPublicId() => $_clearField(21);

  /// Optional public status shown under the display name. Empty when unset.
  @$pb.TagNumber(22)
  $core.String get profileStatus => $_getSZ(19);
  @$pb.TagNumber(22)
  set profileStatus($core.String value) => $_setString(19, value);
  @$pb.TagNumber(22)
  $core.bool hasProfileStatus() => $_has(19);
  @$pb.TagNumber(22)
  void clearProfileStatus() => $_clearField(22);

  /// True when default_reply_policy restricts replies (FOLLOWING or MENTIONED_ONLY). Derived on read from
  /// users/{uid}.defaultReplyPolicy with 0 extra reads. Omitted (false) while FEATURE_TRANSPARENT_REPLIES is globally off.
  @$pb.TagNumber(23)
  $core.bool get limitsReplies => $_getBF(20);
  @$pb.TagNumber(23)
  set limitsReplies($core.bool value) => $_setBool(20, value);
  @$pb.TagNumber(23)
  $core.bool hasLimitsReplies() => $_has(20);
  @$pb.TagNumber(23)
  void clearLimitsReplies() => $_clearField(23);

  /// Account's default reply policy for new posts. UNSPECIFIED == EVERYONE. Omitted while FEATURE_TRANSPARENT_REPLIES is globally off.
  @$pb.TagNumber(24)
  DefaultReplyPolicy get defaultReplyPolicy => $_getN(21);
  @$pb.TagNumber(24)
  set defaultReplyPolicy(DefaultReplyPolicy value) => $_setField(24, value);
  @$pb.TagNumber(24)
  $core.bool hasDefaultReplyPolicy() => $_has(21);
  @$pb.TagNumber(24)
  void clearDefaultReplyPolicy() => $_clearField(24);

  /// Account verification tier (FEATURE_ACCOUNT_RISK): unverified -> email_verified -> phone_verified.
  /// Omitted (UNSPECIFIED) while FEATURE_ACCOUNT_RISK is globally off.
  @$pb.TagNumber(25)
  $1.VerificationTier get verificationTier => $_getN(22);
  @$pb.TagNumber(25)
  set verificationTier($1.VerificationTier value) => $_setField(25, value);
  @$pb.TagNumber(25)
  $core.bool hasVerificationTier() => $_has(22);
  @$pb.TagNumber(25)
  void clearVerificationTier() => $_clearField(25);

  /// Structured social profile links (X, Instagram, Facebook, YouTube, LinkedIn): at most 5 entries,
  /// at most 1 per platform. Always empty while FEATURE_PROFILE_EXTRAS is globally off.
  @$pb.TagNumber(26)
  $pb.PbList<SocialLink> get socialLinks => $_getList(23);

  @$pb.TagNumber(27)
  $core.String get locationCityId => $_getSZ(24);
  @$pb.TagNumber(27)
  set locationCityId($core.String value) => $_setString(24, value);
  @$pb.TagNumber(27)
  $core.bool hasLocationCityId() => $_has(24);
  @$pb.TagNumber(27)
  void clearLocationCityId() => $_clearField(27);

  /// Nobody can add the account to a group chat. Owner only: false in every Profile of another user. Default false: the
  /// people who can message the account (dm_policy, blocks) can also add it.
  @$pb.TagNumber(28)
  $core.bool get groupAddsOff => $_getBF(25);
  @$pb.TagNumber(28)
  set groupAddsOff($core.bool value) => $_setBool(25, value);
  @$pb.TagNumber(28)
  $core.bool hasGroupAddsOff() => $_has(25);
  @$pb.TagNumber(28)
  void clearGroupAddsOff() => $_clearField(28);
}

/// A single structured social profile link on a user's profile.
class SocialLink extends $pb.GeneratedMessage {
  factory SocialLink({
    SocialPlatform? platform,
    $core.String? url,
  }) {
    final result = SocialLink._();
    if (platform != null) result.platform = platform;
    if (url != null) result.url = url;
    return result;
  }

  SocialLink._();

  factory SocialLink.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SocialLink()..mergeFromBuffer(data, registry);
  factory SocialLink.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SocialLink()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SocialLink',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.identity.v1'),
      createEmptyInstance: SocialLink.$_createMessage)
    ..aE<SocialPlatform>(1, _omitFieldNames ? '' : 'platform',
        enumValues: SocialPlatform.values)
    ..aOS(2, _omitFieldNames ? '' : 'url')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SocialLink clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SocialLink copyWith(void Function(SocialLink) updates) =>
      super.copyWith((message) => updates(message as SocialLink)) as SocialLink;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use SocialLink() / SocialLink.new instead')
  static SocialLink create() => SocialLink._();
  static $pb.GeneratedMessage $_createMessage() => SocialLink._();
  @$core.override
  SocialLink createEmptyInstance() => SocialLink._();
  @$core.pragma('dart2js:noInline')
  static SocialLink getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SocialLink>(SocialLink.$_createMessage);
  static SocialLink? _defaultInstance;

  @$pb.TagNumber(1)
  SocialPlatform get platform => $_getN(0);
  @$pb.TagNumber(1)
  set platform(SocialPlatform value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasPlatform() => $_has(0);
  @$pb.TagNumber(1)
  void clearPlatform() => $_clearField(1);

  /// Canonical HTTPS URL, e.g. "https://x.com/handle". Max 200 characters.
  @$pb.TagNumber(2)
  $core.String get url => $_getSZ(1);
  @$pb.TagNumber(2)
  set url($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasUrl() => $_has(1);
  @$pb.TagNumber(2)
  void clearUrl() => $_clearField(2);
}

class CreateProfileRequest extends $pb.GeneratedMessage {
  factory CreateProfileRequest({
    $core.String? idempotencyKey,
    $core.String? handle,
    $core.String? displayName,
  }) {
    final result = CreateProfileRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (handle != null) result.handle = handle;
    if (displayName != null) result.displayName = displayName;
    return result;
  }

  CreateProfileRequest._();

  factory CreateProfileRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CreateProfileRequest()..mergeFromBuffer(data, registry);
  factory CreateProfileRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CreateProfileRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CreateProfileRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.identity.v1'),
      createEmptyInstance: CreateProfileRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'handle')
    ..aOS(3, _omitFieldNames ? '' : 'displayName')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreateProfileRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreateProfileRequest copyWith(void Function(CreateProfileRequest) updates) =>
      super.copyWith((message) => updates(message as CreateProfileRequest))
          as CreateProfileRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use CreateProfileRequest() / CreateProfileRequest.new instead')
  static CreateProfileRequest create() => CreateProfileRequest._();
  static $pb.GeneratedMessage $_createMessage() => CreateProfileRequest._();
  @$core.override
  CreateProfileRequest createEmptyInstance() => CreateProfileRequest._();
  @$core.pragma('dart2js:noInline')
  static CreateProfileRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CreateProfileRequest>(
          CreateProfileRequest.$_createMessage);
  static CreateProfileRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get handle => $_getSZ(1);
  @$pb.TagNumber(2)
  set handle($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasHandle() => $_has(1);
  @$pb.TagNumber(2)
  void clearHandle() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get displayName => $_getSZ(2);
  @$pb.TagNumber(3)
  set displayName($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasDisplayName() => $_has(2);
  @$pb.TagNumber(3)
  void clearDisplayName() => $_clearField(3);
}

class CreateProfileResponse extends $pb.GeneratedMessage {
  factory CreateProfileResponse({
    Profile? profile,
  }) {
    final result = CreateProfileResponse._();
    if (profile != null) result.profile = profile;
    return result;
  }

  CreateProfileResponse._();

  factory CreateProfileResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CreateProfileResponse()..mergeFromBuffer(data, registry);
  factory CreateProfileResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CreateProfileResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CreateProfileResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.identity.v1'),
      createEmptyInstance: CreateProfileResponse.$_createMessage)
    ..aOM<Profile>(1, _omitFieldNames ? '' : 'profile',
        subBuilder: Profile.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreateProfileResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreateProfileResponse copyWith(
          void Function(CreateProfileResponse) updates) =>
      super.copyWith((message) => updates(message as CreateProfileResponse))
          as CreateProfileResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use CreateProfileResponse() / CreateProfileResponse.new instead')
  static CreateProfileResponse create() => CreateProfileResponse._();
  static $pb.GeneratedMessage $_createMessage() => CreateProfileResponse._();
  @$core.override
  CreateProfileResponse createEmptyInstance() => CreateProfileResponse._();
  @$core.pragma('dart2js:noInline')
  static CreateProfileResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CreateProfileResponse>(
          CreateProfileResponse.$_createMessage);
  static CreateProfileResponse? _defaultInstance;

  @$pb.TagNumber(1)
  Profile get profile => $_getN(0);
  @$pb.TagNumber(1)
  set profile(Profile value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasProfile() => $_has(0);
  @$pb.TagNumber(1)
  void clearProfile() => $_clearField(1);
  @$pb.TagNumber(1)
  Profile ensureProfile() => $_ensure(0);
}

class CheckHandleAvailabilityRequest extends $pb.GeneratedMessage {
  factory CheckHandleAvailabilityRequest({
    $core.String? handle,
  }) {
    final result = CheckHandleAvailabilityRequest._();
    if (handle != null) result.handle = handle;
    return result;
  }

  CheckHandleAvailabilityRequest._();

  factory CheckHandleAvailabilityRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CheckHandleAvailabilityRequest()..mergeFromBuffer(data, registry);
  factory CheckHandleAvailabilityRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CheckHandleAvailabilityRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CheckHandleAvailabilityRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.identity.v1'),
      createEmptyInstance: CheckHandleAvailabilityRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'handle')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CheckHandleAvailabilityRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CheckHandleAvailabilityRequest copyWith(
          void Function(CheckHandleAvailabilityRequest) updates) =>
      super.copyWith(
              (message) => updates(message as CheckHandleAvailabilityRequest))
          as CheckHandleAvailabilityRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use CheckHandleAvailabilityRequest() / CheckHandleAvailabilityRequest.new instead')
  static CheckHandleAvailabilityRequest create() =>
      CheckHandleAvailabilityRequest._();
  static $pb.GeneratedMessage $_createMessage() =>
      CheckHandleAvailabilityRequest._();
  @$core.override
  CheckHandleAvailabilityRequest createEmptyInstance() =>
      CheckHandleAvailabilityRequest._();
  @$core.pragma('dart2js:noInline')
  static CheckHandleAvailabilityRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CheckHandleAvailabilityRequest>(
          CheckHandleAvailabilityRequest.$_createMessage);
  static CheckHandleAvailabilityRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get handle => $_getSZ(0);
  @$pb.TagNumber(1)
  set handle($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasHandle() => $_has(0);
  @$pb.TagNumber(1)
  void clearHandle() => $_clearField(1);
}

class CheckHandleAvailabilityResponse extends $pb.GeneratedMessage {
  factory CheckHandleAvailabilityResponse({
    $core.bool? available,
    $core.String? reason,
  }) {
    final result = CheckHandleAvailabilityResponse._();
    if (available != null) result.available = available;
    if (reason != null) result.reason = reason;
    return result;
  }

  CheckHandleAvailabilityResponse._();

  factory CheckHandleAvailabilityResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CheckHandleAvailabilityResponse()..mergeFromBuffer(data, registry);
  factory CheckHandleAvailabilityResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CheckHandleAvailabilityResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CheckHandleAvailabilityResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.identity.v1'),
      createEmptyInstance: CheckHandleAvailabilityResponse.$_createMessage)
    ..aOB(1, _omitFieldNames ? '' : 'available')
    ..aOS(2, _omitFieldNames ? '' : 'reason')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CheckHandleAvailabilityResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CheckHandleAvailabilityResponse copyWith(
          void Function(CheckHandleAvailabilityResponse) updates) =>
      super.copyWith(
              (message) => updates(message as CheckHandleAvailabilityResponse))
          as CheckHandleAvailabilityResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use CheckHandleAvailabilityResponse() / CheckHandleAvailabilityResponse.new instead')
  static CheckHandleAvailabilityResponse create() =>
      CheckHandleAvailabilityResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      CheckHandleAvailabilityResponse._();
  @$core.override
  CheckHandleAvailabilityResponse createEmptyInstance() =>
      CheckHandleAvailabilityResponse._();
  @$core.pragma('dart2js:noInline')
  static CheckHandleAvailabilityResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CheckHandleAvailabilityResponse>(
          CheckHandleAvailabilityResponse.$_createMessage);
  static CheckHandleAvailabilityResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $core.bool get available => $_getBF(0);
  @$pb.TagNumber(1)
  set available($core.bool value) => $_setBool(0, value);
  @$pb.TagNumber(1)
  $core.bool hasAvailable() => $_has(0);
  @$pb.TagNumber(1)
  void clearAvailable() => $_clearField(1);

  /// Set when the handle is syntactically invalid or reserved; empty otherwise.
  @$pb.TagNumber(2)
  $core.String get reason => $_getSZ(1);
  @$pb.TagNumber(2)
  set reason($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasReason() => $_has(1);
  @$pb.TagNumber(2)
  void clearReason() => $_clearField(2);
}

class SuggestHandlesRequest extends $pb.GeneratedMessage {
  factory SuggestHandlesRequest({
    $core.String? handle,
  }) {
    final result = SuggestHandlesRequest._();
    if (handle != null) result.handle = handle;
    return result;
  }

  SuggestHandlesRequest._();

  factory SuggestHandlesRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SuggestHandlesRequest()..mergeFromBuffer(data, registry);
  factory SuggestHandlesRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SuggestHandlesRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SuggestHandlesRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.identity.v1'),
      createEmptyInstance: SuggestHandlesRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'handle')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SuggestHandlesRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SuggestHandlesRequest copyWith(
          void Function(SuggestHandlesRequest) updates) =>
      super.copyWith((message) => updates(message as SuggestHandlesRequest))
          as SuggestHandlesRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use SuggestHandlesRequest() / SuggestHandlesRequest.new instead')
  static SuggestHandlesRequest create() => SuggestHandlesRequest._();
  static $pb.GeneratedMessage $_createMessage() => SuggestHandlesRequest._();
  @$core.override
  SuggestHandlesRequest createEmptyInstance() => SuggestHandlesRequest._();
  @$core.pragma('dart2js:noInline')
  static SuggestHandlesRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SuggestHandlesRequest>(
          SuggestHandlesRequest.$_createMessage);
  static SuggestHandlesRequest? _defaultInstance;

  /// The handle the caller tried (taken or not). Invalid input answers an empty list.
  @$pb.TagNumber(1)
  $core.String get handle => $_getSZ(0);
  @$pb.TagNumber(1)
  set handle($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasHandle() => $_has(0);
  @$pb.TagNumber(1)
  void clearHandle() => $_clearField(1);
}

class SuggestHandlesResponse extends $pb.GeneratedMessage {
  factory SuggestHandlesResponse({
    $core.Iterable<$core.String>? handles,
  }) {
    final result = SuggestHandlesResponse._();
    if (handles != null) result.handles.addAll(handles);
    return result;
  }

  SuggestHandlesResponse._();

  factory SuggestHandlesResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SuggestHandlesResponse()..mergeFromBuffer(data, registry);
  factory SuggestHandlesResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SuggestHandlesResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SuggestHandlesResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.identity.v1'),
      createEmptyInstance: SuggestHandlesResponse.$_createMessage)
    ..pPS(1, _omitFieldNames ? '' : 'handles')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SuggestHandlesResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SuggestHandlesResponse copyWith(
          void Function(SuggestHandlesResponse) updates) =>
      super.copyWith((message) => updates(message as SuggestHandlesResponse))
          as SuggestHandlesResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use SuggestHandlesResponse() / SuggestHandlesResponse.new instead')
  static SuggestHandlesResponse create() => SuggestHandlesResponse._();
  static $pb.GeneratedMessage $_createMessage() => SuggestHandlesResponse._();
  @$core.override
  SuggestHandlesResponse createEmptyInstance() => SuggestHandlesResponse._();
  @$core.pragma('dart2js:noInline')
  static SuggestHandlesResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SuggestHandlesResponse>(
          SuggestHandlesResponse.$_createMessage);
  static SuggestHandlesResponse? _defaultInstance;

  /// 0 to 5 free handles, in the order they were found. Never reserved, invalid or taken.
  @$pb.TagNumber(1)
  $pb.PbList<$core.String> get handles => $_getList(0);
}

class GetMeRequest extends $pb.GeneratedMessage {
  factory GetMeRequest() => GetMeRequest._();

  GetMeRequest._();

  factory GetMeRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetMeRequest()..mergeFromBuffer(data, registry);
  factory GetMeRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetMeRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetMeRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.identity.v1'),
      createEmptyInstance: GetMeRequest.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetMeRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetMeRequest copyWith(void Function(GetMeRequest) updates) =>
      super.copyWith((message) => updates(message as GetMeRequest))
          as GetMeRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use GetMeRequest() / GetMeRequest.new instead')
  static GetMeRequest create() => GetMeRequest._();
  static $pb.GeneratedMessage $_createMessage() => GetMeRequest._();
  @$core.override
  GetMeRequest createEmptyInstance() => GetMeRequest._();
  @$core.pragma('dart2js:noInline')
  static GetMeRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<GetMeRequest>(
          GetMeRequest.$_createMessage);
  static GetMeRequest? _defaultInstance;
}

class GetMeResponse extends $pb.GeneratedMessage {
  factory GetMeResponse({
    Profile? profile,
    AccountStatus? status,
    $core.bool? emailVerified,
    $fixnum.Int64? unreadNotificationCount,
    $core.Iterable<$core.String>? enabledFeatures,
    $fixnum.Int64? pendingFollowRequestCount,
    $fixnum.Int64? unreadConversationCount,
    $core.Iterable<$1.HomeTab>? homeTabs,
    $core.Iterable<$core.String>? featuresNeedingUpdate,
    $core.bool? signInMethodsNeedReview,
  }) {
    final result = GetMeResponse._();
    if (profile != null) result.profile = profile;
    if (status != null) result.status = status;
    if (emailVerified != null) result.emailVerified = emailVerified;
    if (unreadNotificationCount != null)
      result.unreadNotificationCount = unreadNotificationCount;
    if (enabledFeatures != null) result.enabledFeatures.addAll(enabledFeatures);
    if (pendingFollowRequestCount != null)
      result.pendingFollowRequestCount = pendingFollowRequestCount;
    if (unreadConversationCount != null)
      result.unreadConversationCount = unreadConversationCount;
    if (homeTabs != null) result.homeTabs.addAll(homeTabs);
    if (featuresNeedingUpdate != null)
      result.featuresNeedingUpdate.addAll(featuresNeedingUpdate);
    if (signInMethodsNeedReview != null)
      result.signInMethodsNeedReview = signInMethodsNeedReview;
    return result;
  }

  GetMeResponse._();

  factory GetMeResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetMeResponse()..mergeFromBuffer(data, registry);
  factory GetMeResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetMeResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetMeResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.identity.v1'),
      createEmptyInstance: GetMeResponse.$_createMessage)
    ..aOM<Profile>(1, _omitFieldNames ? '' : 'profile',
        subBuilder: Profile.$_createMessage)
    ..aE<AccountStatus>(2, _omitFieldNames ? '' : 'status',
        enumValues: AccountStatus.values)
    ..aOB(3, _omitFieldNames ? '' : 'emailVerified')
    ..aInt64(4, _omitFieldNames ? '' : 'unreadNotificationCount')
    ..pPS(5, _omitFieldNames ? '' : 'enabledFeatures')
    ..aInt64(6, _omitFieldNames ? '' : 'pendingFollowRequestCount')
    ..aInt64(7, _omitFieldNames ? '' : 'unreadConversationCount')
    ..pPM<$1.HomeTab>(8, _omitFieldNames ? '' : 'homeTabs',
        subBuilder: $1.HomeTab.$_createMessage)
    ..pPS(9, _omitFieldNames ? '' : 'featuresNeedingUpdate')
    ..aOB(10, _omitFieldNames ? '' : 'signInMethodsNeedReview')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetMeResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetMeResponse copyWith(void Function(GetMeResponse) updates) =>
      super.copyWith((message) => updates(message as GetMeResponse))
          as GetMeResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use GetMeResponse() / GetMeResponse.new instead')
  static GetMeResponse create() => GetMeResponse._();
  static $pb.GeneratedMessage $_createMessage() => GetMeResponse._();
  @$core.override
  GetMeResponse createEmptyInstance() => GetMeResponse._();
  @$core.pragma('dart2js:noInline')
  static GetMeResponse getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<GetMeResponse>(
          GetMeResponse.$_createMessage);
  static GetMeResponse? _defaultInstance;

  @$pb.TagNumber(1)
  Profile get profile => $_getN(0);
  @$pb.TagNumber(1)
  set profile(Profile value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasProfile() => $_has(0);
  @$pb.TagNumber(1)
  void clearProfile() => $_clearField(1);
  @$pb.TagNumber(1)
  Profile ensureProfile() => $_ensure(0);

  @$pb.TagNumber(2)
  AccountStatus get status => $_getN(1);
  @$pb.TagNumber(2)
  set status(AccountStatus value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasStatus() => $_has(1);
  @$pb.TagNumber(2)
  void clearStatus() => $_clearField(2);

  /// From the ID token claim (no Firestore read). Posting requires true or a Google/Apple provider.
  @$pb.TagNumber(3)
  $core.bool get emailVerified => $_getBF(2);
  @$pb.TagNumber(3)
  set emailVerified($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasEmailVerified() => $_has(2);
  @$pb.TagNumber(3)
  void clearEmailVerified() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get unreadNotificationCount => $_getI64(3);
  @$pb.TagNumber(4)
  set unreadNotificationCount($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasUnreadNotificationCount() => $_has(3);
  @$pb.TagNumber(4)
  void clearUnreadNotificationCount() => $_clearField(4);

  /// Server feature flags enabled for this caller, lower snake case, e.g. "graph". A missing name means
  /// off; clients ignore names they don't know. The server stays authoritative: a disabled feature's RPCs return
  /// FAILED_PRECONDITION + ERROR_REASON_FEATURE_DISABLED.
  @$pb.TagNumber(5)
  $pb.PbList<$core.String> get enabledFeatures => $_getList(4);

  /// Pending incoming follow requests: set for a protected caller only, else 0. A count cached 30 s, so
  /// it may lag a new request or a response by up to 30 s. Drives the Follow requests entry and its badge.
  @$pb.TagNumber(6)
  $fixnum.Int64 get pendingFollowRequestCount => $_getI64(5);
  @$pb.TagNumber(6)
  set pendingFollowRequestCount($fixnum.Int64 value) => $_setInt64(5, value);
  @$pb.TagNumber(6)
  $core.bool hasPendingFollowRequestCount() => $_has(5);
  @$pb.TagNumber(6)
  void clearPendingFollowRequestCount() => $_clearField(6);

  /// Inbox conversations with unread messages: set only when FEATURE_MESSAGING is on for the caller,
  /// else 0. Capped at 100 (show "99+"); message requests do not count (ListConversations.request_count shows them). A
  /// count cached 30 s, evicted on the serving instance by a send to or a mark-read by the caller, so it may lag by up
  /// to 30 s. Drives the Messages badge.
  @$pb.TagNumber(7)
  $fixnum.Int64 get unreadConversationCount => $_getI64(6);
  @$pb.TagNumber(7)
  set unreadConversationCount($fixnum.Int64 value) => $_setInt64(6, value);
  @$pb.TagNumber(7)
  $core.bool hasUnreadConversationCount() => $_has(6);
  @$pb.TagNumber(7)
  void clearUnreadConversationCount() => $_clearField(7);

  /// The caller's pinned Home tabs in order, after the fixed Following tab (founder decision F5): at most
  /// HOME_TABS_MAX_PINNED (5). Read from users/{uid}.homeTabs, the document this RPC already reads.
  /// Tabs of a kind whose flag is off for the caller (LIST: FEATURE_LISTS; COMMUNITY: FEATURE_COMMUNITIES)
  /// are omitted here but kept in storage, so they come back with the flag. A tab may name a list that was deleted or
  /// made private since, or a community that was suspended: the client learns it from GetListTimeline's or
  /// GetCommunityTimeline's NOT_FOUND, shows the tab as unavailable and offers Unpin. Written by
  /// TimelineService.SetHomeTabs; up to 60 s stale on another instance (the profile cache).
  @$pb.TagNumber(8)
  $pb.PbList<$1.HomeTab> get homeTabs => $_getList(7);

  /// Features this app build may not use because it is older than the server's floor for its platform (the request's
  /// x-dz-client header: "<android|web|ios>/<level>"; no header = level 0, and a missing or unknown platform is held to
  /// the highest floor). Each name here is also missing from enabled_features. Today only "messaging" (direct messages
  /// and the key directory), and only for a caller who would otherwise have messaging on. Show an update prompt in that
  /// feature's place: on Android "Update the app to keep messaging", on the web a reload, on iOS "Messages aren't
  /// available on iPhone yet". Empty when the build meets every floor (every floor is 0 unless an operator raised one).
  /// Builds before this field ignore it and simply see the feature off. The header is not a security control.
  @$pb.TagNumber(9)
  $pb.PbList<$core.String> get featuresNeedingUpdate => $_getList(8);

  /// True when this session's token shows a Google or Apple identity, or a password sign-in, that the account has not
  /// confirmed. The app then suggests Settings > Sign-in methods. Computed from the token and the cached profile, with
  /// no extra read. Always false with FEATURE_SIGN_IN_METHODS off. A password provider is visible only when this
  /// session signed in with it.
  @$pb.TagNumber(10)
  $core.bool get signInMethodsNeedReview => $_getBF(9);
  @$pb.TagNumber(10)
  set signInMethodsNeedReview($core.bool value) => $_setBool(9, value);
  @$pb.TagNumber(10)
  $core.bool hasSignInMethodsNeedReview() => $_has(9);
  @$pb.TagNumber(10)
  void clearSignInMethodsNeedReview() => $_clearField(10);
}

enum GetProfileRequest_Target { userId, handle, publicId, notSet }

class GetProfileRequest extends $pb.GeneratedMessage {
  factory GetProfileRequest({
    $core.String? userId,
    $core.String? handle,
    $core.String? publicId,
  }) {
    final result = GetProfileRequest._();
    if (userId != null) result.userId = userId;
    if (handle != null) result.handle = handle;
    if (publicId != null) result.publicId = publicId;
    return result;
  }

  GetProfileRequest._();

  factory GetProfileRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetProfileRequest()..mergeFromBuffer(data, registry);
  factory GetProfileRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetProfileRequest()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, GetProfileRequest_Target>
      _GetProfileRequest_TargetByTag = {
    1: GetProfileRequest_Target.userId,
    2: GetProfileRequest_Target.handle,
    3: GetProfileRequest_Target.publicId,
    0: GetProfileRequest_Target.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetProfileRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.identity.v1'),
      createEmptyInstance: GetProfileRequest.$_createMessage)
    ..oo(0, [1, 2, 3])
    ..aOS(1, _omitFieldNames ? '' : 'userId')
    ..aOS(2, _omitFieldNames ? '' : 'handle')
    ..aOS(3, _omitFieldNames ? '' : 'publicId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetProfileRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetProfileRequest copyWith(void Function(GetProfileRequest) updates) =>
      super.copyWith((message) => updates(message as GetProfileRequest))
          as GetProfileRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use GetProfileRequest() / GetProfileRequest.new instead')
  static GetProfileRequest create() => GetProfileRequest._();
  static $pb.GeneratedMessage $_createMessage() => GetProfileRequest._();
  @$core.override
  GetProfileRequest createEmptyInstance() => GetProfileRequest._();
  @$core.pragma('dart2js:noInline')
  static GetProfileRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<GetProfileRequest>(
          GetProfileRequest.$_createMessage);
  static GetProfileRequest? _defaultInstance;

  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  GetProfileRequest_Target whichTarget() =>
      _GetProfileRequest_TargetByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  void clearTarget() => $_clearField($_whichOneof(0));

  @$pb.TagNumber(1)
  $core.String get userId => $_getSZ(0);
  @$pb.TagNumber(1)
  set userId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasUserId() => $_has(0);
  @$pb.TagNumber(1)
  void clearUserId() => $_clearField(1);

  /// Case-insensitive.
  @$pb.TagNumber(2)
  $core.String get handle => $_getSZ(1);
  @$pb.TagNumber(2)
  set handle($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasHandle() => $_has(1);
  @$pb.TagNumber(2)
  void clearHandle() => $_clearField(2);

  /// A public id (FEATURE_PUBLIC_IDS, see Profile.public_id). Served for a caller with the flag on: an unknown or
  /// erased id answers the same NOT_FOUND as an unknown handle, a malformed one VALIDATION "public_id". For a caller
  /// with the flag off it answers INVALID_ARGUMENT + VALIDATION "target", exactly like an empty target.
  @$pb.TagNumber(3)
  $core.String get publicId => $_getSZ(2);
  @$pb.TagNumber(3)
  set publicId($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasPublicId() => $_has(2);
  @$pb.TagNumber(3)
  void clearPublicId() => $_clearField(3);
}

class GetProfileResponse extends $pb.GeneratedMessage {
  factory GetProfileResponse({
    Profile? profile,
  }) {
    final result = GetProfileResponse._();
    if (profile != null) result.profile = profile;
    return result;
  }

  GetProfileResponse._();

  factory GetProfileResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetProfileResponse()..mergeFromBuffer(data, registry);
  factory GetProfileResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetProfileResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetProfileResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.identity.v1'),
      createEmptyInstance: GetProfileResponse.$_createMessage)
    ..aOM<Profile>(1, _omitFieldNames ? '' : 'profile',
        subBuilder: Profile.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetProfileResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetProfileResponse copyWith(void Function(GetProfileResponse) updates) =>
      super.copyWith((message) => updates(message as GetProfileResponse))
          as GetProfileResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use GetProfileResponse() / GetProfileResponse.new instead')
  static GetProfileResponse create() => GetProfileResponse._();
  static $pb.GeneratedMessage $_createMessage() => GetProfileResponse._();
  @$core.override
  GetProfileResponse createEmptyInstance() => GetProfileResponse._();
  @$core.pragma('dart2js:noInline')
  static GetProfileResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetProfileResponse>(
          GetProfileResponse.$_createMessage);
  static GetProfileResponse? _defaultInstance;

  @$pb.TagNumber(1)
  Profile get profile => $_getN(0);
  @$pb.TagNumber(1)
  set profile(Profile value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasProfile() => $_has(0);
  @$pb.TagNumber(1)
  void clearProfile() => $_clearField(1);
  @$pb.TagNumber(1)
  Profile ensureProfile() => $_ensure(0);
}

class UpdateProfileRequest extends $pb.GeneratedMessage {
  factory UpdateProfileRequest({
    $core.String? idempotencyKey,
    $core.String? displayName,
    $core.String? bio,
    $core.String? avatarMediaId,
    $core.bool? isPrivate,
    $core.String? location,
    $core.String? website,
    $core.String? pinnedPostId,
    DmPolicy? dmPolicy,
    $core.bool? readReceipts,
    $core.String? profileStatus,
    DefaultReplyPolicy? defaultReplyPolicy,
    $core.Iterable<SocialLink>? socialLinks,
    $core.bool? updateSocialLinks,
    $core.String? locationCityId,
    $core.bool? groupAddsOff,
  }) {
    final result = UpdateProfileRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (displayName != null) result.displayName = displayName;
    if (bio != null) result.bio = bio;
    if (avatarMediaId != null) result.avatarMediaId = avatarMediaId;
    if (isPrivate != null) result.isPrivate = isPrivate;
    if (location != null) result.location = location;
    if (website != null) result.website = website;
    if (pinnedPostId != null) result.pinnedPostId = pinnedPostId;
    if (dmPolicy != null) result.dmPolicy = dmPolicy;
    if (readReceipts != null) result.readReceipts = readReceipts;
    if (profileStatus != null) result.profileStatus = profileStatus;
    if (defaultReplyPolicy != null)
      result.defaultReplyPolicy = defaultReplyPolicy;
    if (socialLinks != null) result.socialLinks.addAll(socialLinks);
    if (updateSocialLinks != null) result.updateSocialLinks = updateSocialLinks;
    if (locationCityId != null) result.locationCityId = locationCityId;
    if (groupAddsOff != null) result.groupAddsOff = groupAddsOff;
    return result;
  }

  UpdateProfileRequest._();

  factory UpdateProfileRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UpdateProfileRequest()..mergeFromBuffer(data, registry);
  factory UpdateProfileRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UpdateProfileRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'UpdateProfileRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.identity.v1'),
      createEmptyInstance: UpdateProfileRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'displayName')
    ..aOS(3, _omitFieldNames ? '' : 'bio')
    ..aOS(4, _omitFieldNames ? '' : 'avatarMediaId')
    ..aOB(5, _omitFieldNames ? '' : 'isPrivate')
    ..aOS(7, _omitFieldNames ? '' : 'location')
    ..aOS(8, _omitFieldNames ? '' : 'website')
    ..aOS(9, _omitFieldNames ? '' : 'pinnedPostId')
    ..aE<DmPolicy>(10, _omitFieldNames ? '' : 'dmPolicy',
        enumValues: DmPolicy.values)
    ..aOB(11, _omitFieldNames ? '' : 'readReceipts')
    ..aOS(12, _omitFieldNames ? '' : 'profileStatus')
    ..aE<DefaultReplyPolicy>(13, _omitFieldNames ? '' : 'defaultReplyPolicy',
        enumValues: DefaultReplyPolicy.values)
    ..pPM<SocialLink>(14, _omitFieldNames ? '' : 'socialLinks',
        subBuilder: SocialLink.$_createMessage)
    ..aOB(15, _omitFieldNames ? '' : 'updateSocialLinks')
    ..aOS(16, _omitFieldNames ? '' : 'locationCityId')
    ..aOB(17, _omitFieldNames ? '' : 'groupAddsOff')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UpdateProfileRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UpdateProfileRequest copyWith(void Function(UpdateProfileRequest) updates) =>
      super.copyWith((message) => updates(message as UpdateProfileRequest))
          as UpdateProfileRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use UpdateProfileRequest() / UpdateProfileRequest.new instead')
  static UpdateProfileRequest create() => UpdateProfileRequest._();
  static $pb.GeneratedMessage $_createMessage() => UpdateProfileRequest._();
  @$core.override
  UpdateProfileRequest createEmptyInstance() => UpdateProfileRequest._();
  @$core.pragma('dart2js:noInline')
  static UpdateProfileRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<UpdateProfileRequest>(
          UpdateProfileRequest.$_createMessage);
  static UpdateProfileRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get displayName => $_getSZ(1);
  @$pb.TagNumber(2)
  set displayName($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasDisplayName() => $_has(1);
  @$pb.TagNumber(2)
  void clearDisplayName() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get bio => $_getSZ(2);
  @$pb.TagNumber(3)
  set bio($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasBio() => $_has(2);
  @$pb.TagNumber(3)
  void clearBio() => $_clearField(3);

  /// A READY media id with purpose AVATAR owned by the caller; "" removes the avatar. A replaced or removed avatar's
  /// objects are deleted 24-48 h later when PROFILE_MEDIA_RETIRE=all, otherwise kept until
  /// account deletion; a retired avatar answers MEDIA_NOT_READY if sent again.
  @$pb.TagNumber(4)
  $core.String get avatarMediaId => $_getSZ(3);
  @$pb.TagNumber(4)
  set avatarMediaId($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasAvatarMediaId() => $_has(3);
  @$pb.TagNumber(4)
  void clearAvatarMediaId() => $_clearField(4);

  /// true protects the account (needs FEATURE_PRIVATE_ACCOUNTS on for the caller); false unprotects it, from any
  /// caller. Cap: see UpdateProfile.
  @$pb.TagNumber(5)
  $core.bool get isPrivate => $_getBF(4);
  @$pb.TagNumber(5)
  set isPrivate($core.bool value) => $_setBool(4, value);
  @$pb.TagNumber(5)
  $core.bool hasIsPrivate() => $_has(4);
  @$pb.TagNumber(5)
  void clearIsPrivate() => $_clearField(5);

  /// Profile extras: setting any of the three fields below needs FEATURE_PROFILE_EXTRAS on for the caller; the
  /// exact value "" (a clear) never does (see UpdateProfile).
  /// <= 30 code points after NFC and trim, single line; no control or bidi formatting characters (the bio rules);
  /// else INVALID_ARGUMENT + VALIDATION, metadata["field"] = "location". "" clears it.
  @$pb.TagNumber(7)
  $core.String get location => $_getSZ(5);
  @$pb.TagNumber(7)
  set location($core.String value) => $_setString(5, value);
  @$pb.TagNumber(7)
  $core.bool hasLocation() => $_has(5);
  @$pb.TagNumber(7)
  void clearLocation() => $_clearField(7);

  /// <= 100 characters after trim; an absolute URL with scheme https or http, a non-empty host, no userinfo and no
  /// control, whitespace or bidi characters; else INVALID_ARGUMENT + VALIDATION, metadata["field"] = "website".
  /// Stored as typed with the scheme lower-cased. "" clears it.
  @$pb.TagNumber(8)
  $core.String get website => $_getSZ(6);
  @$pb.TagNumber(8)
  set website($core.String value) => $_setString(6, value);
  @$pb.TagNumber(8)
  $core.bool hasWebsite() => $_has(6);
  @$pb.TagNumber(8)
  void clearWebsite() => $_clearField(8);

  /// The caller's own POST, QUOTE or REPLY that is visible (never a REPOST); "" unpins. Every other
  /// case (missing, deleted, hidden, another user's post, a REPOST) is the same INVALID_ARGUMENT + VALIDATION,
  /// metadata["field"] = "pinned_post_id", so the call is no existence oracle. One pin; a new value replaces it.
  @$pb.TagNumber(9)
  $core.String get pinnedPostId => $_getSZ(7);
  @$pb.TagNumber(9)
  set pinnedPostId($core.String value) => $_setString(7, value);
  @$pb.TagNumber(9)
  $core.bool hasPinnedPostId() => $_has(7);
  @$pb.TagNumber(9)
  void clearPinnedPostId() => $_clearField(9);

  /// Who can message the caller (F9). FOLLOWING_ONLY needs FEATURE_DM_POLICY on for the caller (FAILED_PRECONDITION +
  /// FEATURE_DISABLED, metadata["feature"] = "dm_policy", checked before any read); EVERYONE_REQUESTS is never gated (the
  /// undo rule). UNSPECIFIED is rejected: INVALID_ARGUMENT + VALIDATION, metadata["field"] = "dm_policy". The change
  /// reaches SendMessage on other instances within the profile cache TTL (60 s). Existing accepted conversations keep working.
  @$pb.TagNumber(10)
  DmPolicy get dmPolicy => $_getN(8);
  @$pb.TagNumber(10)
  set dmPolicy(DmPolicy value) => $_setField(10, value);
  @$pb.TagNumber(10)
  $core.bool hasDmPolicy() => $_has(8);
  @$pb.TagNumber(10)
  void clearDmPolicy() => $_clearField(10);

  /// Read receipts on or off (F3). true needs FEATURE_READ_RECEIPTS on for the caller (FAILED_PRECONDITION +
  /// FEATURE_DISABLED, metadata["feature"] = "read_receipts", checked before any read); false is never gated (the undo
  /// rule). Not retroactive: only conversations read while it is on carry a read time for the peer. Turning it off hides
  /// the caller's receipts from the peer and the peer's from the caller at once on the serving instance, and within the
  /// profile cache TTL (60 s) on another one.
  @$pb.TagNumber(11)
  $core.bool get readReceipts => $_getBF(9);
  @$pb.TagNumber(11)
  set readReceipts($core.bool value) => $_setBool(9, value);
  @$pb.TagNumber(11)
  $core.bool hasReadReceipts() => $_has(9);
  @$pb.TagNumber(11)
  void clearReadReceipts() => $_clearField(11);

  /// At most 30 code points after trim and NFC, on one line. "" clears it.
  @$pb.TagNumber(12)
  $core.String get profileStatus => $_getSZ(10);
  @$pb.TagNumber(12)
  set profileStatus($core.String value) => $_setString(10, value);
  @$pb.TagNumber(12)
  $core.bool hasProfileStatus() => $_has(10);
  @$pb.TagNumber(12)
  void clearProfileStatus() => $_clearField(12);

  /// Account's default reply policy. Setting FOLLOWING or MENTIONED_ONLY requires FEATURE_TRANSPARENT_REPLIES on for
  /// the caller; EVERYONE is always accepted (the undo rule). UNSPECIFIED => VALIDATION "default_reply_policy".
  @$pb.TagNumber(13)
  DefaultReplyPolicy get defaultReplyPolicy => $_getN(11);
  @$pb.TagNumber(13)
  set defaultReplyPolicy(DefaultReplyPolicy value) => $_setField(13, value);
  @$pb.TagNumber(13)
  $core.bool hasDefaultReplyPolicy() => $_has(11);
  @$pb.TagNumber(13)
  void clearDefaultReplyPolicy() => $_clearField(13);

  /// Structured social profile links (X, Instagram, Facebook, YouTube, LinkedIn). Applied only when
  /// update_social_links is true so partial updates that do not touch links never wipe stored entries.
  /// At most 5 entries, at most 1 per platform, https:// only, max 200 characters, host must match platform.
  /// Setting a non-empty list needs FEATURE_PROFILE_EXTRAS on; sending an empty list with update_social_links=true clears them.
  @$pb.TagNumber(14)
  $pb.PbList<SocialLink> get socialLinks => $_getList(12);

  /// Explicit partial-update flag for social_links. When false or unset, social_links is ignored and stored links are kept.
  @$pb.TagNumber(15)
  $core.bool get updateSocialLinks => $_getBF(13);
  @$pb.TagNumber(15)
  set updateSocialLinks($core.bool value) => $_setBool(13, value);
  @$pb.TagNumber(15)
  $core.bool hasUpdateSocialLinks() => $_has(13);
  @$pb.TagNumber(15)
  void clearUpdateSocialLinks() => $_clearField(15);

  @$pb.TagNumber(16)
  $core.String get locationCityId => $_getSZ(14);
  @$pb.TagNumber(16)
  set locationCityId($core.String value) => $_setString(14, value);
  @$pb.TagNumber(16)
  $core.bool hasLocationCityId() => $_has(14);
  @$pb.TagNumber(16)
  void clearLocationCityId() => $_clearField(16);

  /// Stops (true) or allows (false) being added to group chats; never gated by a flag. The change reaches the messaging
  /// RPCs on other instances within the profile cache TTL (60 s). Groups the caller is in stay.
  @$pb.TagNumber(17)
  $core.bool get groupAddsOff => $_getBF(15);
  @$pb.TagNumber(17)
  set groupAddsOff($core.bool value) => $_setBool(15, value);
  @$pb.TagNumber(17)
  $core.bool hasGroupAddsOff() => $_has(15);
  @$pb.TagNumber(17)
  void clearGroupAddsOff() => $_clearField(17);
}

class UpdateProfileResponse extends $pb.GeneratedMessage {
  factory UpdateProfileResponse({
    Profile? profile,
  }) {
    final result = UpdateProfileResponse._();
    if (profile != null) result.profile = profile;
    return result;
  }

  UpdateProfileResponse._();

  factory UpdateProfileResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UpdateProfileResponse()..mergeFromBuffer(data, registry);
  factory UpdateProfileResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UpdateProfileResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'UpdateProfileResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.identity.v1'),
      createEmptyInstance: UpdateProfileResponse.$_createMessage)
    ..aOM<Profile>(1, _omitFieldNames ? '' : 'profile',
        subBuilder: Profile.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UpdateProfileResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UpdateProfileResponse copyWith(
          void Function(UpdateProfileResponse) updates) =>
      super.copyWith((message) => updates(message as UpdateProfileResponse))
          as UpdateProfileResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use UpdateProfileResponse() / UpdateProfileResponse.new instead')
  static UpdateProfileResponse create() => UpdateProfileResponse._();
  static $pb.GeneratedMessage $_createMessage() => UpdateProfileResponse._();
  @$core.override
  UpdateProfileResponse createEmptyInstance() => UpdateProfileResponse._();
  @$core.pragma('dart2js:noInline')
  static UpdateProfileResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<UpdateProfileResponse>(
          UpdateProfileResponse.$_createMessage);
  static UpdateProfileResponse? _defaultInstance;

  @$pb.TagNumber(1)
  Profile get profile => $_getN(0);
  @$pb.TagNumber(1)
  set profile(Profile value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasProfile() => $_has(0);
  @$pb.TagNumber(1)
  void clearProfile() => $_clearField(1);
  @$pb.TagNumber(1)
  Profile ensureProfile() => $_ensure(0);
}

class ChangeHandleRequest extends $pb.GeneratedMessage {
  factory ChangeHandleRequest({
    $core.String? idempotencyKey,
    $core.String? newHandle,
  }) {
    final result = ChangeHandleRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (newHandle != null) result.newHandle = newHandle;
    return result;
  }

  ChangeHandleRequest._();

  factory ChangeHandleRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ChangeHandleRequest()..mergeFromBuffer(data, registry);
  factory ChangeHandleRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ChangeHandleRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ChangeHandleRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.identity.v1'),
      createEmptyInstance: ChangeHandleRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'newHandle')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ChangeHandleRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ChangeHandleRequest copyWith(void Function(ChangeHandleRequest) updates) =>
      super.copyWith((message) => updates(message as ChangeHandleRequest))
          as ChangeHandleRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use ChangeHandleRequest() / ChangeHandleRequest.new instead')
  static ChangeHandleRequest create() => ChangeHandleRequest._();
  static $pb.GeneratedMessage $_createMessage() => ChangeHandleRequest._();
  @$core.override
  ChangeHandleRequest createEmptyInstance() => ChangeHandleRequest._();
  @$core.pragma('dart2js:noInline')
  static ChangeHandleRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ChangeHandleRequest>(
          ChangeHandleRequest.$_createMessage);
  static ChangeHandleRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get newHandle => $_getSZ(1);
  @$pb.TagNumber(2)
  set newHandle($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasNewHandle() => $_has(1);
  @$pb.TagNumber(2)
  void clearNewHandle() => $_clearField(2);
}

class ChangeHandleResponse extends $pb.GeneratedMessage {
  factory ChangeHandleResponse({
    Profile? profile,
  }) {
    final result = ChangeHandleResponse._();
    if (profile != null) result.profile = profile;
    return result;
  }

  ChangeHandleResponse._();

  factory ChangeHandleResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ChangeHandleResponse()..mergeFromBuffer(data, registry);
  factory ChangeHandleResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ChangeHandleResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ChangeHandleResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.identity.v1'),
      createEmptyInstance: ChangeHandleResponse.$_createMessage)
    ..aOM<Profile>(1, _omitFieldNames ? '' : 'profile',
        subBuilder: Profile.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ChangeHandleResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ChangeHandleResponse copyWith(void Function(ChangeHandleResponse) updates) =>
      super.copyWith((message) => updates(message as ChangeHandleResponse))
          as ChangeHandleResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ChangeHandleResponse() / ChangeHandleResponse.new instead')
  static ChangeHandleResponse create() => ChangeHandleResponse._();
  static $pb.GeneratedMessage $_createMessage() => ChangeHandleResponse._();
  @$core.override
  ChangeHandleResponse createEmptyInstance() => ChangeHandleResponse._();
  @$core.pragma('dart2js:noInline')
  static ChangeHandleResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ChangeHandleResponse>(
          ChangeHandleResponse.$_createMessage);
  static ChangeHandleResponse? _defaultInstance;

  @$pb.TagNumber(1)
  Profile get profile => $_getN(0);
  @$pb.TagNumber(1)
  set profile(Profile value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasProfile() => $_has(0);
  @$pb.TagNumber(1)
  void clearProfile() => $_clearField(1);
  @$pb.TagNumber(1)
  Profile ensureProfile() => $_ensure(0);
}

class DeleteAccountRequest extends $pb.GeneratedMessage {
  factory DeleteAccountRequest({
    $core.String? idempotencyKey,
  }) {
    final result = DeleteAccountRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    return result;
  }

  DeleteAccountRequest._();

  factory DeleteAccountRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DeleteAccountRequest()..mergeFromBuffer(data, registry);
  factory DeleteAccountRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DeleteAccountRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DeleteAccountRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.identity.v1'),
      createEmptyInstance: DeleteAccountRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeleteAccountRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeleteAccountRequest copyWith(void Function(DeleteAccountRequest) updates) =>
      super.copyWith((message) => updates(message as DeleteAccountRequest))
          as DeleteAccountRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use DeleteAccountRequest() / DeleteAccountRequest.new instead')
  static DeleteAccountRequest create() => DeleteAccountRequest._();
  static $pb.GeneratedMessage $_createMessage() => DeleteAccountRequest._();
  @$core.override
  DeleteAccountRequest createEmptyInstance() => DeleteAccountRequest._();
  @$core.pragma('dart2js:noInline')
  static DeleteAccountRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DeleteAccountRequest>(
          DeleteAccountRequest.$_createMessage);
  static DeleteAccountRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);
}

class DeleteAccountResponse extends $pb.GeneratedMessage {
  factory DeleteAccountResponse({
    $0.Timestamp? deletionRequestedAt,
  }) {
    final result = DeleteAccountResponse._();
    if (deletionRequestedAt != null)
      result.deletionRequestedAt = deletionRequestedAt;
    return result;
  }

  DeleteAccountResponse._();

  factory DeleteAccountResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DeleteAccountResponse()..mergeFromBuffer(data, registry);
  factory DeleteAccountResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DeleteAccountResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DeleteAccountResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.identity.v1'),
      createEmptyInstance: DeleteAccountResponse.$_createMessage)
    ..aOM<$0.Timestamp>(1, _omitFieldNames ? '' : 'deletionRequestedAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeleteAccountResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeleteAccountResponse copyWith(
          void Function(DeleteAccountResponse) updates) =>
      super.copyWith((message) => updates(message as DeleteAccountResponse))
          as DeleteAccountResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use DeleteAccountResponse() / DeleteAccountResponse.new instead')
  static DeleteAccountResponse create() => DeleteAccountResponse._();
  static $pb.GeneratedMessage $_createMessage() => DeleteAccountResponse._();
  @$core.override
  DeleteAccountResponse createEmptyInstance() => DeleteAccountResponse._();
  @$core.pragma('dart2js:noInline')
  static DeleteAccountResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DeleteAccountResponse>(
          DeleteAccountResponse.$_createMessage);
  static DeleteAccountResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $0.Timestamp get deletionRequestedAt => $_getN(0);
  @$pb.TagNumber(1)
  set deletionRequestedAt($0.Timestamp value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasDeletionRequestedAt() => $_has(0);
  @$pb.TagNumber(1)
  void clearDeletionRequestedAt() => $_clearField(1);
  @$pb.TagNumber(1)
  $0.Timestamp ensureDeletionRequestedAt() => $_ensure(0);
}

class RequestAccountExportRequest extends $pb.GeneratedMessage {
  factory RequestAccountExportRequest({
    $core.String? idempotencyKey,
    ExportFormat? format,
  }) {
    final result = RequestAccountExportRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (format != null) result.format = format;
    return result;
  }

  RequestAccountExportRequest._();

  factory RequestAccountExportRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RequestAccountExportRequest()..mergeFromBuffer(data, registry);
  factory RequestAccountExportRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RequestAccountExportRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RequestAccountExportRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.identity.v1'),
      createEmptyInstance: RequestAccountExportRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aE<ExportFormat>(2, _omitFieldNames ? '' : 'format',
        enumValues: ExportFormat.values)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RequestAccountExportRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RequestAccountExportRequest copyWith(
          void Function(RequestAccountExportRequest) updates) =>
      super.copyWith(
              (message) => updates(message as RequestAccountExportRequest))
          as RequestAccountExportRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use RequestAccountExportRequest() / RequestAccountExportRequest.new instead')
  static RequestAccountExportRequest create() =>
      RequestAccountExportRequest._();
  static $pb.GeneratedMessage $_createMessage() =>
      RequestAccountExportRequest._();
  @$core.override
  RequestAccountExportRequest createEmptyInstance() =>
      RequestAccountExportRequest._();
  @$core.pragma('dart2js:noInline')
  static RequestAccountExportRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RequestAccountExportRequest>(
          RequestAccountExportRequest.$_createMessage);
  static RequestAccountExportRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  /// Additive. Left out (UNSPECIFIED) means JSON. A replay or an already PENDING export answers with that export's format.
  @$pb.TagNumber(2)
  ExportFormat get format => $_getN(1);
  @$pb.TagNumber(2)
  set format(ExportFormat value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasFormat() => $_has(1);
  @$pb.TagNumber(2)
  void clearFormat() => $_clearField(2);
}

class RequestAccountExportResponse extends $pb.GeneratedMessage {
  factory RequestAccountExportResponse({
    $core.String? exportId,
    ExportStatus? status,
    ExportFormat? format,
  }) {
    final result = RequestAccountExportResponse._();
    if (exportId != null) result.exportId = exportId;
    if (status != null) result.status = status;
    if (format != null) result.format = format;
    return result;
  }

  RequestAccountExportResponse._();

  factory RequestAccountExportResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RequestAccountExportResponse()..mergeFromBuffer(data, registry);
  factory RequestAccountExportResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RequestAccountExportResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RequestAccountExportResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.identity.v1'),
      createEmptyInstance: RequestAccountExportResponse.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'exportId')
    ..aE<ExportStatus>(2, _omitFieldNames ? '' : 'status',
        enumValues: ExportStatus.values)
    ..aE<ExportFormat>(3, _omitFieldNames ? '' : 'format',
        enumValues: ExportFormat.values)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RequestAccountExportResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RequestAccountExportResponse copyWith(
          void Function(RequestAccountExportResponse) updates) =>
      super.copyWith(
              (message) => updates(message as RequestAccountExportResponse))
          as RequestAccountExportResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use RequestAccountExportResponse() / RequestAccountExportResponse.new instead')
  static RequestAccountExportResponse create() =>
      RequestAccountExportResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      RequestAccountExportResponse._();
  @$core.override
  RequestAccountExportResponse createEmptyInstance() =>
      RequestAccountExportResponse._();
  @$core.pragma('dart2js:noInline')
  static RequestAccountExportResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RequestAccountExportResponse>(
          RequestAccountExportResponse.$_createMessage);
  static RequestAccountExportResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get exportId => $_getSZ(0);
  @$pb.TagNumber(1)
  set exportId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasExportId() => $_has(0);
  @$pb.TagNumber(1)
  void clearExportId() => $_clearField(1);

  @$pb.TagNumber(2)
  ExportStatus get status => $_getN(1);
  @$pb.TagNumber(2)
  set status(ExportStatus value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasStatus() => $_has(1);
  @$pb.TagNumber(2)
  void clearStatus() => $_clearField(2);

  /// The format of the export that was returned (it may be an earlier request's export; see RequestAccountExport).
  @$pb.TagNumber(3)
  ExportFormat get format => $_getN(2);
  @$pb.TagNumber(3)
  set format(ExportFormat value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasFormat() => $_has(2);
  @$pb.TagNumber(3)
  void clearFormat() => $_clearField(3);
}

class GetAccountExportRequest extends $pb.GeneratedMessage {
  factory GetAccountExportRequest({
    $core.String? exportId,
  }) {
    final result = GetAccountExportRequest._();
    if (exportId != null) result.exportId = exportId;
    return result;
  }

  GetAccountExportRequest._();

  factory GetAccountExportRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetAccountExportRequest()..mergeFromBuffer(data, registry);
  factory GetAccountExportRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetAccountExportRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetAccountExportRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.identity.v1'),
      createEmptyInstance: GetAccountExportRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'exportId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetAccountExportRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetAccountExportRequest copyWith(
          void Function(GetAccountExportRequest) updates) =>
      super.copyWith((message) => updates(message as GetAccountExportRequest))
          as GetAccountExportRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GetAccountExportRequest() / GetAccountExportRequest.new instead')
  static GetAccountExportRequest create() => GetAccountExportRequest._();
  static $pb.GeneratedMessage $_createMessage() => GetAccountExportRequest._();
  @$core.override
  GetAccountExportRequest createEmptyInstance() => GetAccountExportRequest._();
  @$core.pragma('dart2js:noInline')
  static GetAccountExportRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetAccountExportRequest>(
          GetAccountExportRequest.$_createMessage);
  static GetAccountExportRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get exportId => $_getSZ(0);
  @$pb.TagNumber(1)
  set exportId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasExportId() => $_has(0);
  @$pb.TagNumber(1)
  void clearExportId() => $_clearField(1);
}

class GetAccountExportResponse extends $pb.GeneratedMessage {
  factory GetAccountExportResponse({
    $core.String? exportId,
    ExportStatus? status,
    $core.String? downloadUrl,
    $0.Timestamp? downloadUrlExpiresAt,
    $0.Timestamp? expiresAt,
    ExportFormat? format,
  }) {
    final result = GetAccountExportResponse._();
    if (exportId != null) result.exportId = exportId;
    if (status != null) result.status = status;
    if (downloadUrl != null) result.downloadUrl = downloadUrl;
    if (downloadUrlExpiresAt != null)
      result.downloadUrlExpiresAt = downloadUrlExpiresAt;
    if (expiresAt != null) result.expiresAt = expiresAt;
    if (format != null) result.format = format;
    return result;
  }

  GetAccountExportResponse._();

  factory GetAccountExportResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetAccountExportResponse()..mergeFromBuffer(data, registry);
  factory GetAccountExportResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetAccountExportResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetAccountExportResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.identity.v1'),
      createEmptyInstance: GetAccountExportResponse.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'exportId')
    ..aE<ExportStatus>(2, _omitFieldNames ? '' : 'status',
        enumValues: ExportStatus.values)
    ..aOS(3, _omitFieldNames ? '' : 'downloadUrl')
    ..aOM<$0.Timestamp>(4, _omitFieldNames ? '' : 'downloadUrlExpiresAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..aOM<$0.Timestamp>(5, _omitFieldNames ? '' : 'expiresAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..aE<ExportFormat>(6, _omitFieldNames ? '' : 'format',
        enumValues: ExportFormat.values)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetAccountExportResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetAccountExportResponse copyWith(
          void Function(GetAccountExportResponse) updates) =>
      super.copyWith((message) => updates(message as GetAccountExportResponse))
          as GetAccountExportResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GetAccountExportResponse() / GetAccountExportResponse.new instead')
  static GetAccountExportResponse create() => GetAccountExportResponse._();
  static $pb.GeneratedMessage $_createMessage() => GetAccountExportResponse._();
  @$core.override
  GetAccountExportResponse createEmptyInstance() =>
      GetAccountExportResponse._();
  @$core.pragma('dart2js:noInline')
  static GetAccountExportResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetAccountExportResponse>(
          GetAccountExportResponse.$_createMessage);
  static GetAccountExportResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get exportId => $_getSZ(0);
  @$pb.TagNumber(1)
  set exportId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasExportId() => $_has(0);
  @$pb.TagNumber(1)
  void clearExportId() => $_clearField(1);

  @$pb.TagNumber(2)
  ExportStatus get status => $_getN(1);
  @$pb.TagNumber(2)
  set status(ExportStatus value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasStatus() => $_has(1);
  @$pb.TagNumber(2)
  void clearStatus() => $_clearField(2);

  /// Only when READY. 15-minute signed GET URL for a private JSON object.
  @$pb.TagNumber(3)
  $core.String get downloadUrl => $_getSZ(2);
  @$pb.TagNumber(3)
  set downloadUrl($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasDownloadUrl() => $_has(2);
  @$pb.TagNumber(3)
  void clearDownloadUrl() => $_clearField(3);

  @$pb.TagNumber(4)
  $0.Timestamp get downloadUrlExpiresAt => $_getN(3);
  @$pb.TagNumber(4)
  set downloadUrlExpiresAt($0.Timestamp value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasDownloadUrlExpiresAt() => $_has(3);
  @$pb.TagNumber(4)
  void clearDownloadUrlExpiresAt() => $_clearField(4);
  @$pb.TagNumber(4)
  $0.Timestamp ensureDownloadUrlExpiresAt() => $_ensure(3);

  /// created_at + 7 days. The JSON object in the private `<project>-exports` bucket (age = 7 lifecycle) and the
  /// exports doc (Firestore TTL) are deleted after it; both delete late, so the server returns NOT_FOUND from this
  /// time on. Deleting the account deletes its exports at once.
  @$pb.TagNumber(5)
  $0.Timestamp get expiresAt => $_getN(4);
  @$pb.TagNumber(5)
  set expiresAt($0.Timestamp value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasExpiresAt() => $_has(4);
  @$pb.TagNumber(5)
  void clearExpiresAt() => $_clearField(5);
  @$pb.TagNumber(5)
  $0.Timestamp ensureExpiresAt() => $_ensure(4);

  /// The format of this export: the download is a ZIP archive or the JSON object.
  @$pb.TagNumber(6)
  ExportFormat get format => $_getN(5);
  @$pb.TagNumber(6)
  set format(ExportFormat value) => $_setField(6, value);
  @$pb.TagNumber(6)
  $core.bool hasFormat() => $_has(5);
  @$pb.TagNumber(6)
  void clearFormat() => $_clearField(6);
}

class GetCreatorInsightsRequest extends $pb.GeneratedMessage {
  factory GetCreatorInsightsRequest({
    $core.int? windowDays,
  }) {
    final result = GetCreatorInsightsRequest._();
    if (windowDays != null) result.windowDays = windowDays;
    return result;
  }

  GetCreatorInsightsRequest._();

  factory GetCreatorInsightsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetCreatorInsightsRequest()..mergeFromBuffer(data, registry);
  factory GetCreatorInsightsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetCreatorInsightsRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetCreatorInsightsRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.identity.v1'),
      createEmptyInstance: GetCreatorInsightsRequest.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'windowDays')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetCreatorInsightsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetCreatorInsightsRequest copyWith(
          void Function(GetCreatorInsightsRequest) updates) =>
      super.copyWith((message) => updates(message as GetCreatorInsightsRequest))
          as GetCreatorInsightsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GetCreatorInsightsRequest() / GetCreatorInsightsRequest.new instead')
  static GetCreatorInsightsRequest create() => GetCreatorInsightsRequest._();
  static $pb.GeneratedMessage $_createMessage() =>
      GetCreatorInsightsRequest._();
  @$core.override
  GetCreatorInsightsRequest createEmptyInstance() =>
      GetCreatorInsightsRequest._();
  @$core.pragma('dart2js:noInline')
  static GetCreatorInsightsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetCreatorInsightsRequest>(
          GetCreatorInsightsRequest.$_createMessage);
  static GetCreatorInsightsRequest? _defaultInstance;

  /// The window in IST days, today included: 0 means 28; 1 to 28 are accepted, anything else is VALIDATION.
  @$pb.TagNumber(1)
  $core.int get windowDays => $_getIZ(0);
  @$pb.TagNumber(1)
  set windowDays($core.int value) => $_setSignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasWindowDays() => $_has(0);
  @$pb.TagNumber(1)
  void clearWindowDays() => $_clearField(1);
}

/// CreatorInsightsTotals are sums over a window. Every value is >= 0: the window's days are summed net of undos, then clamped at 0.
class CreatorInsightsTotals extends $pb.GeneratedMessage {
  factory CreatorInsightsTotals({
    $fixnum.Int64? impressions,
    $fixnum.Int64? engagements,
    $fixnum.Int64? followersGained,
    $fixnum.Int64? followersLost,
  }) {
    final result = CreatorInsightsTotals._();
    if (impressions != null) result.impressions = impressions;
    if (engagements != null) result.engagements = engagements;
    if (followersGained != null) result.followersGained = followersGained;
    if (followersLost != null) result.followersLost = followersLost;
    return result;
  }

  CreatorInsightsTotals._();

  factory CreatorInsightsTotals.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CreatorInsightsTotals()..mergeFromBuffer(data, registry);
  factory CreatorInsightsTotals.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CreatorInsightsTotals()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CreatorInsightsTotals',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.identity.v1'),
      createEmptyInstance: CreatorInsightsTotals.$_createMessage)
    ..aInt64(1, _omitFieldNames ? '' : 'impressions')
    ..aInt64(2, _omitFieldNames ? '' : 'engagements')
    ..aInt64(3, _omitFieldNames ? '' : 'followersGained')
    ..aInt64(4, _omitFieldNames ? '' : 'followersLost')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreatorInsightsTotals clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreatorInsightsTotals copyWith(
          void Function(CreatorInsightsTotals) updates) =>
      super.copyWith((message) => updates(message as CreatorInsightsTotals))
          as CreatorInsightsTotals;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use CreatorInsightsTotals() / CreatorInsightsTotals.new instead')
  static CreatorInsightsTotals create() => CreatorInsightsTotals._();
  static $pb.GeneratedMessage $_createMessage() => CreatorInsightsTotals._();
  @$core.override
  CreatorInsightsTotals createEmptyInstance() => CreatorInsightsTotals._();
  @$core.pragma('dart2js:noInline')
  static CreatorInsightsTotals getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CreatorInsightsTotals>(
          CreatorInsightsTotals.$_createMessage);
  static CreatorInsightsTotals? _defaultInstance;

  /// Views of the caller's posts (the view rollup's per-post delta, at most one per viewer, post and IST day).
  @$pb.TagNumber(1)
  $fixnum.Int64 get impressions => $_getI64(0);
  @$pb.TagNumber(1)
  set impressions($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasImpressions() => $_has(0);
  @$pb.TagNumber(1)
  void clearImpressions() => $_clearField(1);

  /// Likes, reposts, replies and quotes the caller's posts received from other accounts (shares and poll votes do not
  /// count), net of undos.
  @$pb.TagNumber(2)
  $fixnum.Int64 get engagements => $_getI64(1);
  @$pb.TagNumber(2)
  set engagements($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasEngagements() => $_has(1);
  @$pb.TagNumber(2)
  void clearEngagements() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get followersGained => $_getI64(2);
  @$pb.TagNumber(3)
  set followersGained($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasFollowersGained() => $_has(2);
  @$pb.TagNumber(3)
  void clearFollowersGained() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get followersLost => $_getI64(3);
  @$pb.TagNumber(4)
  set followersLost($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasFollowersLost() => $_has(3);
  @$pb.TagNumber(4)
  void clearFollowersLost() => $_clearField(4);
}

/// CreatorInsightsDay is one IST day of the window.
class CreatorInsightsDay extends $pb.GeneratedMessage {
  factory CreatorInsightsDay({
    $core.String? date,
    $fixnum.Int64? impressions,
    $fixnum.Int64? engagements,
    $fixnum.Int64? followersGained,
    $fixnum.Int64? followersLost,
  }) {
    final result = CreatorInsightsDay._();
    if (date != null) result.date = date;
    if (impressions != null) result.impressions = impressions;
    if (engagements != null) result.engagements = engagements;
    if (followersGained != null) result.followersGained = followersGained;
    if (followersLost != null) result.followersLost = followersLost;
    return result;
  }

  CreatorInsightsDay._();

  factory CreatorInsightsDay.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CreatorInsightsDay()..mergeFromBuffer(data, registry);
  factory CreatorInsightsDay.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CreatorInsightsDay()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CreatorInsightsDay',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.identity.v1'),
      createEmptyInstance: CreatorInsightsDay.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'date')
    ..aInt64(2, _omitFieldNames ? '' : 'impressions')
    ..aInt64(3, _omitFieldNames ? '' : 'engagements')
    ..aInt64(4, _omitFieldNames ? '' : 'followersGained')
    ..aInt64(5, _omitFieldNames ? '' : 'followersLost')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreatorInsightsDay clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreatorInsightsDay copyWith(void Function(CreatorInsightsDay) updates) =>
      super.copyWith((message) => updates(message as CreatorInsightsDay))
          as CreatorInsightsDay;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use CreatorInsightsDay() / CreatorInsightsDay.new instead')
  static CreatorInsightsDay create() => CreatorInsightsDay._();
  static $pb.GeneratedMessage $_createMessage() => CreatorInsightsDay._();
  @$core.override
  CreatorInsightsDay createEmptyInstance() => CreatorInsightsDay._();
  @$core.pragma('dart2js:noInline')
  static CreatorInsightsDay getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CreatorInsightsDay>(
          CreatorInsightsDay.$_createMessage);
  static CreatorInsightsDay? _defaultInstance;

  /// yyyymmdd, IST (UTC+05:30); the day rolls over at 18:30 UTC.
  @$pb.TagNumber(1)
  $core.String get date => $_getSZ(0);
  @$pb.TagNumber(1)
  set date($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasDate() => $_has(0);
  @$pb.TagNumber(1)
  void clearDate() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get impressions => $_getI64(1);
  @$pb.TagNumber(2)
  set impressions($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasImpressions() => $_has(1);
  @$pb.TagNumber(2)
  void clearImpressions() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get engagements => $_getI64(2);
  @$pb.TagNumber(3)
  set engagements($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasEngagements() => $_has(2);
  @$pb.TagNumber(3)
  void clearEngagements() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get followersGained => $_getI64(3);
  @$pb.TagNumber(4)
  set followersGained($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasFollowersGained() => $_has(3);
  @$pb.TagNumber(4)
  void clearFollowersGained() => $_clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get followersLost => $_getI64(4);
  @$pb.TagNumber(5)
  set followersLost($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasFollowersLost() => $_has(4);
  @$pb.TagNumber(5)
  void clearFollowersLost() => $_clearField(5);
}

/// CreatorTopPost is one of the caller's posts in the top-posts list.
class CreatorTopPost extends $pb.GeneratedMessage {
  factory CreatorTopPost({
    $core.String? postId,
    $core.String? text,
    $0.Timestamp? createdAt,
    $fixnum.Int64? viewCount,
    $fixnum.Int64? likeCount,
    $fixnum.Int64? repostCount,
    $fixnum.Int64? replyCount,
    $fixnum.Int64? quoteCount,
    $core.String? thumbUrl,
  }) {
    final result = CreatorTopPost._();
    if (postId != null) result.postId = postId;
    if (text != null) result.text = text;
    if (createdAt != null) result.createdAt = createdAt;
    if (viewCount != null) result.viewCount = viewCount;
    if (likeCount != null) result.likeCount = likeCount;
    if (repostCount != null) result.repostCount = repostCount;
    if (replyCount != null) result.replyCount = replyCount;
    if (quoteCount != null) result.quoteCount = quoteCount;
    if (thumbUrl != null) result.thumbUrl = thumbUrl;
    return result;
  }

  CreatorTopPost._();

  factory CreatorTopPost.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CreatorTopPost()..mergeFromBuffer(data, registry);
  factory CreatorTopPost.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CreatorTopPost()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CreatorTopPost',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.identity.v1'),
      createEmptyInstance: CreatorTopPost.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'postId')
    ..aOS(2, _omitFieldNames ? '' : 'text')
    ..aOM<$0.Timestamp>(3, _omitFieldNames ? '' : 'createdAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..aInt64(4, _omitFieldNames ? '' : 'viewCount')
    ..aInt64(5, _omitFieldNames ? '' : 'likeCount')
    ..aInt64(6, _omitFieldNames ? '' : 'repostCount')
    ..aInt64(7, _omitFieldNames ? '' : 'replyCount')
    ..aInt64(8, _omitFieldNames ? '' : 'quoteCount')
    ..aOS(9, _omitFieldNames ? '' : 'thumbUrl')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreatorTopPost clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreatorTopPost copyWith(void Function(CreatorTopPost) updates) =>
      super.copyWith((message) => updates(message as CreatorTopPost))
          as CreatorTopPost;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use CreatorTopPost() / CreatorTopPost.new instead')
  static CreatorTopPost create() => CreatorTopPost._();
  static $pb.GeneratedMessage $_createMessage() => CreatorTopPost._();
  @$core.override
  CreatorTopPost createEmptyInstance() => CreatorTopPost._();
  @$core.pragma('dart2js:noInline')
  static CreatorTopPost getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<CreatorTopPost>(
          CreatorTopPost.$_createMessage);
  static CreatorTopPost? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get postId => $_getSZ(0);
  @$pb.TagNumber(1)
  set postId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPostId() => $_has(0);
  @$pb.TagNumber(1)
  void clearPostId() => $_clearField(1);

  /// The post's text, cut to at most 140 characters (empty for a media-only post).
  @$pb.TagNumber(2)
  $core.String get text => $_getSZ(1);
  @$pb.TagNumber(2)
  set text($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasText() => $_has(1);
  @$pb.TagNumber(2)
  void clearText() => $_clearField(2);

  @$pb.TagNumber(3)
  $0.Timestamp get createdAt => $_getN(2);
  @$pb.TagNumber(3)
  set createdAt($0.Timestamp value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasCreatedAt() => $_has(2);
  @$pb.TagNumber(3)
  void clearCreatedAt() => $_clearField(3);
  @$pb.TagNumber(3)
  $0.Timestamp ensureCreatedAt() => $_ensure(2);

  /// Lifetime views (posts/{id}.viewCount as last rolled up), not views gained in the window.
  @$pb.TagNumber(4)
  $fixnum.Int64 get viewCount => $_getI64(3);
  @$pb.TagNumber(4)
  set viewCount($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasViewCount() => $_has(3);
  @$pb.TagNumber(4)
  void clearViewCount() => $_clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get likeCount => $_getI64(4);
  @$pb.TagNumber(5)
  set likeCount($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasLikeCount() => $_has(4);
  @$pb.TagNumber(5)
  void clearLikeCount() => $_clearField(5);

  @$pb.TagNumber(6)
  $fixnum.Int64 get repostCount => $_getI64(5);
  @$pb.TagNumber(6)
  set repostCount($fixnum.Int64 value) => $_setInt64(5, value);
  @$pb.TagNumber(6)
  $core.bool hasRepostCount() => $_has(5);
  @$pb.TagNumber(6)
  void clearRepostCount() => $_clearField(6);

  @$pb.TagNumber(7)
  $fixnum.Int64 get replyCount => $_getI64(6);
  @$pb.TagNumber(7)
  set replyCount($fixnum.Int64 value) => $_setInt64(6, value);
  @$pb.TagNumber(7)
  $core.bool hasReplyCount() => $_has(6);
  @$pb.TagNumber(7)
  void clearReplyCount() => $_clearField(7);

  @$pb.TagNumber(8)
  $fixnum.Int64 get quoteCount => $_getI64(7);
  @$pb.TagNumber(8)
  set quoteCount($fixnum.Int64 value) => $_setInt64(7, value);
  @$pb.TagNumber(8)
  $core.bool hasQuoteCount() => $_has(7);
  @$pb.TagNumber(8)
  void clearQuoteCount() => $_clearField(8);

  /// The thumbnail of its first photo or video; empty for a post without one.
  @$pb.TagNumber(9)
  $core.String get thumbUrl => $_getSZ(8);
  @$pb.TagNumber(9)
  set thumbUrl($core.String value) => $_setString(8, value);
  @$pb.TagNumber(9)
  $core.bool hasThumbUrl() => $_has(8);
  @$pb.TagNumber(9)
  void clearThumbUrl() => $_clearField(9);
}

class GetCreatorInsightsResponse extends $pb.GeneratedMessage {
  factory GetCreatorInsightsResponse({
    $core.int? windowDays,
    CreatorInsightsTotals? current,
    CreatorInsightsTotals? previous,
    $core.Iterable<CreatorInsightsDay>? days,
    $core.Iterable<CreatorTopPost>? topPosts,
    $core.double? impressionsChangePct,
    $core.double? engagementsChangePct,
  }) {
    final result = GetCreatorInsightsResponse._();
    if (windowDays != null) result.windowDays = windowDays;
    if (current != null) result.current = current;
    if (previous != null) result.previous = previous;
    if (days != null) result.days.addAll(days);
    if (topPosts != null) result.topPosts.addAll(topPosts);
    if (impressionsChangePct != null)
      result.impressionsChangePct = impressionsChangePct;
    if (engagementsChangePct != null)
      result.engagementsChangePct = engagementsChangePct;
    return result;
  }

  GetCreatorInsightsResponse._();

  factory GetCreatorInsightsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetCreatorInsightsResponse()..mergeFromBuffer(data, registry);
  factory GetCreatorInsightsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetCreatorInsightsResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetCreatorInsightsResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.identity.v1'),
      createEmptyInstance: GetCreatorInsightsResponse.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'windowDays')
    ..aOM<CreatorInsightsTotals>(2, _omitFieldNames ? '' : 'current',
        subBuilder: CreatorInsightsTotals.$_createMessage)
    ..aOM<CreatorInsightsTotals>(3, _omitFieldNames ? '' : 'previous',
        subBuilder: CreatorInsightsTotals.$_createMessage)
    ..pPM<CreatorInsightsDay>(4, _omitFieldNames ? '' : 'days',
        subBuilder: CreatorInsightsDay.$_createMessage)
    ..pPM<CreatorTopPost>(5, _omitFieldNames ? '' : 'topPosts',
        subBuilder: CreatorTopPost.$_createMessage)
    ..aD(6, _omitFieldNames ? '' : 'impressionsChangePct')
    ..aD(7, _omitFieldNames ? '' : 'engagementsChangePct')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetCreatorInsightsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetCreatorInsightsResponse copyWith(
          void Function(GetCreatorInsightsResponse) updates) =>
      super.copyWith(
              (message) => updates(message as GetCreatorInsightsResponse))
          as GetCreatorInsightsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GetCreatorInsightsResponse() / GetCreatorInsightsResponse.new instead')
  static GetCreatorInsightsResponse create() => GetCreatorInsightsResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      GetCreatorInsightsResponse._();
  @$core.override
  GetCreatorInsightsResponse createEmptyInstance() =>
      GetCreatorInsightsResponse._();
  @$core.pragma('dart2js:noInline')
  static GetCreatorInsightsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetCreatorInsightsResponse>(
          GetCreatorInsightsResponse.$_createMessage);
  static GetCreatorInsightsResponse? _defaultInstance;

  /// The window used (28 when the request said 0).
  @$pb.TagNumber(1)
  $core.int get windowDays => $_getIZ(0);
  @$pb.TagNumber(1)
  set windowDays($core.int value) => $_setSignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasWindowDays() => $_has(0);
  @$pb.TagNumber(1)
  void clearWindowDays() => $_clearField(1);

  /// Sums over the window and over the window_days days before it.
  @$pb.TagNumber(2)
  CreatorInsightsTotals get current => $_getN(1);
  @$pb.TagNumber(2)
  set current(CreatorInsightsTotals value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasCurrent() => $_has(1);
  @$pb.TagNumber(2)
  void clearCurrent() => $_clearField(2);
  @$pb.TagNumber(2)
  CreatorInsightsTotals ensureCurrent() => $_ensure(1);

  @$pb.TagNumber(3)
  CreatorInsightsTotals get previous => $_getN(2);
  @$pb.TagNumber(3)
  set previous(CreatorInsightsTotals value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasPrevious() => $_has(2);
  @$pb.TagNumber(3)
  void clearPrevious() => $_clearField(3);
  @$pb.TagNumber(3)
  CreatorInsightsTotals ensurePrevious() => $_ensure(2);

  /// Exactly window_days entries, oldest first, ending today (IST); a day with no data is all zeros.
  @$pb.TagNumber(4)
  $pb.PbList<CreatorInsightsDay> get days => $_getList(3);

  /// Up to 5 of the caller's posts, most viewed first (lifetime view count; posts with no views are left out). Empty
  /// when the caller has none or the top-posts index is not deployed yet.
  @$pb.TagNumber(5)
  $pb.PbList<CreatorTopPost> get topPosts => $_getList(4);

  /// Percent change of current against previous, (current - previous) / previous x 100. Absent when previous is 0, or
  /// when the previous window starts before stats collection began (an incomplete baseline).
  @$pb.TagNumber(6)
  $core.double get impressionsChangePct => $_getN(5);
  @$pb.TagNumber(6)
  set impressionsChangePct($core.double value) => $_setDouble(5, value);
  @$pb.TagNumber(6)
  $core.bool hasImpressionsChangePct() => $_has(5);
  @$pb.TagNumber(6)
  void clearImpressionsChangePct() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.double get engagementsChangePct => $_getN(6);
  @$pb.TagNumber(7)
  set engagementsChangePct($core.double value) => $_setDouble(6, value);
  @$pb.TagNumber(7)
  $core.bool hasEngagementsChangePct() => $_has(6);
  @$pb.TagNumber(7)
  void clearEngagementsChangePct() => $_clearField(7);
}

class SignInMethod extends $pb.GeneratedMessage {
  factory SignInMethod({
    $core.String? providerId,
    $core.String? email,
    SignInMethodState? state,
    $core.bool? current,
    $core.String? methodRef,
  }) {
    final result = SignInMethod._();
    if (providerId != null) result.providerId = providerId;
    if (email != null) result.email = email;
    if (state != null) result.state = state;
    if (current != null) result.current = current;
    if (methodRef != null) result.methodRef = methodRef;
    return result;
  }

  SignInMethod._();

  factory SignInMethod.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SignInMethod()..mergeFromBuffer(data, registry);
  factory SignInMethod.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SignInMethod()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SignInMethod',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.identity.v1'),
      createEmptyInstance: SignInMethod.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'providerId')
    ..aOS(2, _omitFieldNames ? '' : 'email')
    ..aE<SignInMethodState>(3, _omitFieldNames ? '' : 'state',
        enumValues: SignInMethodState.values)
    ..aOB(4, _omitFieldNames ? '' : 'current')
    ..aOS(5, _omitFieldNames ? '' : 'methodRef')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SignInMethod clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SignInMethod copyWith(void Function(SignInMethod) updates) =>
      super.copyWith((message) => updates(message as SignInMethod))
          as SignInMethod;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use SignInMethod() / SignInMethod.new instead')
  static SignInMethod create() => SignInMethod._();
  static $pb.GeneratedMessage $_createMessage() => SignInMethod._();
  @$core.override
  SignInMethod createEmptyInstance() => SignInMethod._();
  @$core.pragma('dart2js:noInline')
  static SignInMethod getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<SignInMethod>(
          SignInMethod.$_createMessage);
  static SignInMethod? _defaultInstance;

  /// Firebase provider id: "google.com", "apple.com" or "password".
  @$pb.TagNumber(1)
  $core.String get providerId => $_getSZ(0);
  @$pb.TagNumber(1)
  set providerId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasProviderId() => $_has(0);
  @$pb.TagNumber(1)
  void clearProviderId() => $_clearField(1);

  /// The email this method reports, so the user can tell whether it is theirs. Shown only to the account itself
  /// (in full). May be empty.
  @$pb.TagNumber(2)
  $core.String get email => $_getSZ(1);
  @$pb.TagNumber(2)
  set email($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasEmail() => $_has(1);
  @$pb.TagNumber(2)
  void clearEmail() => $_clearField(2);

  @$pb.TagNumber(3)
  SignInMethodState get state => $_getN(2);
  @$pb.TagNumber(3)
  set state(SignInMethodState value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasState() => $_has(2);
  @$pb.TagNumber(3)
  void clearState() => $_clearField(3);

  /// True for the method this session signed in with. It cannot be removed from this session.
  @$pb.TagNumber(4)
  $core.bool get current => $_getBF(3);
  @$pb.TagNumber(4)
  set current($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasCurrent() => $_has(3);
  @$pb.TagNumber(4)
  void clearCurrent() => $_clearField(4);

  /// Opaque reference to this exact method (provider plus a digest of its subject, or "password"). Confirm and Remove
  /// take it back, so they act only on the method the user saw, never on one linked after the list was fetched.
  @$pb.TagNumber(5)
  $core.String get methodRef => $_getSZ(4);
  @$pb.TagNumber(5)
  set methodRef($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasMethodRef() => $_has(4);
  @$pb.TagNumber(5)
  void clearMethodRef() => $_clearField(5);
}

class ListSignInMethodsRequest extends $pb.GeneratedMessage {
  factory ListSignInMethodsRequest({
    $core.int? limit,
    $core.String? cursor,
  }) {
    final result = ListSignInMethodsRequest._();
    if (limit != null) result.limit = limit;
    if (cursor != null) result.cursor = cursor;
    return result;
  }

  ListSignInMethodsRequest._();

  factory ListSignInMethodsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListSignInMethodsRequest()..mergeFromBuffer(data, registry);
  factory ListSignInMethodsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListSignInMethodsRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListSignInMethodsRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.identity.v1'),
      createEmptyInstance: ListSignInMethodsRequest.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'limit')
    ..aOS(2, _omitFieldNames ? '' : 'cursor')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListSignInMethodsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListSignInMethodsRequest copyWith(
          void Function(ListSignInMethodsRequest) updates) =>
      super.copyWith((message) => updates(message as ListSignInMethodsRequest))
          as ListSignInMethodsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListSignInMethodsRequest() / ListSignInMethodsRequest.new instead')
  static ListSignInMethodsRequest create() => ListSignInMethodsRequest._();
  static $pb.GeneratedMessage $_createMessage() => ListSignInMethodsRequest._();
  @$core.override
  ListSignInMethodsRequest createEmptyInstance() =>
      ListSignInMethodsRequest._();
  @$core.pragma('dart2js:noInline')
  static ListSignInMethodsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListSignInMethodsRequest>(
          ListSignInMethodsRequest.$_createMessage);
  static ListSignInMethodsRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.int get limit => $_getIZ(0);
  @$pb.TagNumber(1)
  set limit($core.int value) => $_setSignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasLimit() => $_has(0);
  @$pb.TagNumber(1)
  void clearLimit() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get cursor => $_getSZ(1);
  @$pb.TagNumber(2)
  set cursor($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasCursor() => $_has(1);
  @$pb.TagNumber(2)
  void clearCursor() => $_clearField(2);
}

class ListSignInMethodsResponse extends $pb.GeneratedMessage {
  factory ListSignInMethodsResponse({
    $core.Iterable<SignInMethod>? methods,
    $core.String? nextCursor,
  }) {
    final result = ListSignInMethodsResponse._();
    if (methods != null) result.methods.addAll(methods);
    if (nextCursor != null) result.nextCursor = nextCursor;
    return result;
  }

  ListSignInMethodsResponse._();

  factory ListSignInMethodsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListSignInMethodsResponse()..mergeFromBuffer(data, registry);
  factory ListSignInMethodsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListSignInMethodsResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListSignInMethodsResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.identity.v1'),
      createEmptyInstance: ListSignInMethodsResponse.$_createMessage)
    ..pPM<SignInMethod>(1, _omitFieldNames ? '' : 'methods',
        subBuilder: SignInMethod.$_createMessage)
    ..aOS(2, _omitFieldNames ? '' : 'nextCursor')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListSignInMethodsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListSignInMethodsResponse copyWith(
          void Function(ListSignInMethodsResponse) updates) =>
      super.copyWith((message) => updates(message as ListSignInMethodsResponse))
          as ListSignInMethodsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListSignInMethodsResponse() / ListSignInMethodsResponse.new instead')
  static ListSignInMethodsResponse create() => ListSignInMethodsResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      ListSignInMethodsResponse._();
  @$core.override
  ListSignInMethodsResponse createEmptyInstance() =>
      ListSignInMethodsResponse._();
  @$core.pragma('dart2js:noInline')
  static ListSignInMethodsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListSignInMethodsResponse>(
          ListSignInMethodsResponse.$_createMessage);
  static ListSignInMethodsResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<SignInMethod> get methods => $_getList(0);

  @$pb.TagNumber(2)
  $core.String get nextCursor => $_getSZ(1);
  @$pb.TagNumber(2)
  set nextCursor($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasNextCursor() => $_has(1);
  @$pb.TagNumber(2)
  void clearNextCursor() => $_clearField(2);
}

class ConfirmSignInMethodsRequest extends $pb.GeneratedMessage {
  factory ConfirmSignInMethodsRequest({
    $core.String? idempotencyKey,
    $core.Iterable<$core.String>? methodRefs,
  }) {
    final result = ConfirmSignInMethodsRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (methodRefs != null) result.methodRefs.addAll(methodRefs);
    return result;
  }

  ConfirmSignInMethodsRequest._();

  factory ConfirmSignInMethodsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ConfirmSignInMethodsRequest()..mergeFromBuffer(data, registry);
  factory ConfirmSignInMethodsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ConfirmSignInMethodsRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ConfirmSignInMethodsRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.identity.v1'),
      createEmptyInstance: ConfirmSignInMethodsRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..pPS(2, _omitFieldNames ? '' : 'methodRefs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ConfirmSignInMethodsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ConfirmSignInMethodsRequest copyWith(
          void Function(ConfirmSignInMethodsRequest) updates) =>
      super.copyWith(
              (message) => updates(message as ConfirmSignInMethodsRequest))
          as ConfirmSignInMethodsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ConfirmSignInMethodsRequest() / ConfirmSignInMethodsRequest.new instead')
  static ConfirmSignInMethodsRequest create() =>
      ConfirmSignInMethodsRequest._();
  static $pb.GeneratedMessage $_createMessage() =>
      ConfirmSignInMethodsRequest._();
  @$core.override
  ConfirmSignInMethodsRequest createEmptyInstance() =>
      ConfirmSignInMethodsRequest._();
  @$core.pragma('dart2js:noInline')
  static ConfirmSignInMethodsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ConfirmSignInMethodsRequest>(
          ConfirmSignInMethodsRequest.$_createMessage);
  static ConfirmSignInMethodsRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $pb.PbList<$core.String> get methodRefs => $_getList(1);
}

class ConfirmSignInMethodsResponse extends $pb.GeneratedMessage {
  factory ConfirmSignInMethodsResponse({
    $core.Iterable<SignInMethod>? methods,
  }) {
    final result = ConfirmSignInMethodsResponse._();
    if (methods != null) result.methods.addAll(methods);
    return result;
  }

  ConfirmSignInMethodsResponse._();

  factory ConfirmSignInMethodsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ConfirmSignInMethodsResponse()..mergeFromBuffer(data, registry);
  factory ConfirmSignInMethodsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ConfirmSignInMethodsResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ConfirmSignInMethodsResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.identity.v1'),
      createEmptyInstance: ConfirmSignInMethodsResponse.$_createMessage)
    ..pPM<SignInMethod>(1, _omitFieldNames ? '' : 'methods',
        subBuilder: SignInMethod.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ConfirmSignInMethodsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ConfirmSignInMethodsResponse copyWith(
          void Function(ConfirmSignInMethodsResponse) updates) =>
      super.copyWith(
              (message) => updates(message as ConfirmSignInMethodsResponse))
          as ConfirmSignInMethodsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ConfirmSignInMethodsResponse() / ConfirmSignInMethodsResponse.new instead')
  static ConfirmSignInMethodsResponse create() =>
      ConfirmSignInMethodsResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      ConfirmSignInMethodsResponse._();
  @$core.override
  ConfirmSignInMethodsResponse createEmptyInstance() =>
      ConfirmSignInMethodsResponse._();
  @$core.pragma('dart2js:noInline')
  static ConfirmSignInMethodsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ConfirmSignInMethodsResponse>(
          ConfirmSignInMethodsResponse.$_createMessage);
  static ConfirmSignInMethodsResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<SignInMethod> get methods => $_getList(0);
}

class RemoveSignInMethodRequest extends $pb.GeneratedMessage {
  factory RemoveSignInMethodRequest({
    $core.String? idempotencyKey,
    $core.String? methodRef,
  }) {
    final result = RemoveSignInMethodRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (methodRef != null) result.methodRef = methodRef;
    return result;
  }

  RemoveSignInMethodRequest._();

  factory RemoveSignInMethodRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RemoveSignInMethodRequest()..mergeFromBuffer(data, registry);
  factory RemoveSignInMethodRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RemoveSignInMethodRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RemoveSignInMethodRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.identity.v1'),
      createEmptyInstance: RemoveSignInMethodRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'methodRef')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RemoveSignInMethodRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RemoveSignInMethodRequest copyWith(
          void Function(RemoveSignInMethodRequest) updates) =>
      super.copyWith((message) => updates(message as RemoveSignInMethodRequest))
          as RemoveSignInMethodRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use RemoveSignInMethodRequest() / RemoveSignInMethodRequest.new instead')
  static RemoveSignInMethodRequest create() => RemoveSignInMethodRequest._();
  static $pb.GeneratedMessage $_createMessage() =>
      RemoveSignInMethodRequest._();
  @$core.override
  RemoveSignInMethodRequest createEmptyInstance() =>
      RemoveSignInMethodRequest._();
  @$core.pragma('dart2js:noInline')
  static RemoveSignInMethodRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RemoveSignInMethodRequest>(
          RemoveSignInMethodRequest.$_createMessage);
  static RemoveSignInMethodRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get methodRef => $_getSZ(1);
  @$pb.TagNumber(2)
  set methodRef($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasMethodRef() => $_has(1);
  @$pb.TagNumber(2)
  void clearMethodRef() => $_clearField(2);
}

class EndOtherSessionsRequest extends $pb.GeneratedMessage {
  factory EndOtherSessionsRequest({
    EndSessionsReason? reason,
  }) {
    final result = EndOtherSessionsRequest._();
    if (reason != null) result.reason = reason;
    return result;
  }

  EndOtherSessionsRequest._();

  factory EndOtherSessionsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      EndOtherSessionsRequest()..mergeFromBuffer(data, registry);
  factory EndOtherSessionsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      EndOtherSessionsRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'EndOtherSessionsRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.identity.v1'),
      createEmptyInstance: EndOtherSessionsRequest.$_createMessage)
    ..aE<EndSessionsReason>(1, _omitFieldNames ? '' : 'reason',
        enumValues: EndSessionsReason.values)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  EndOtherSessionsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  EndOtherSessionsRequest copyWith(
          void Function(EndOtherSessionsRequest) updates) =>
      super.copyWith((message) => updates(message as EndOtherSessionsRequest))
          as EndOtherSessionsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use EndOtherSessionsRequest() / EndOtherSessionsRequest.new instead')
  static EndOtherSessionsRequest create() => EndOtherSessionsRequest._();
  static $pb.GeneratedMessage $_createMessage() => EndOtherSessionsRequest._();
  @$core.override
  EndOtherSessionsRequest createEmptyInstance() => EndOtherSessionsRequest._();
  @$core.pragma('dart2js:noInline')
  static EndOtherSessionsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<EndOtherSessionsRequest>(
          EndOtherSessionsRequest.$_createMessage);
  static EndOtherSessionsRequest? _defaultInstance;

  @$pb.TagNumber(1)
  EndSessionsReason get reason => $_getN(0);
  @$pb.TagNumber(1)
  set reason(EndSessionsReason value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasReason() => $_has(0);
  @$pb.TagNumber(1)
  void clearReason() => $_clearField(1);
}

class ListSessionsRequest extends $pb.GeneratedMessage {
  factory ListSessionsRequest() => ListSessionsRequest._();

  ListSessionsRequest._();

  factory ListSessionsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListSessionsRequest()..mergeFromBuffer(data, registry);
  factory ListSessionsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListSessionsRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListSessionsRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.identity.v1'),
      createEmptyInstance: ListSessionsRequest.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListSessionsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListSessionsRequest copyWith(void Function(ListSessionsRequest) updates) =>
      super.copyWith((message) => updates(message as ListSessionsRequest))
          as ListSessionsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use ListSessionsRequest() / ListSessionsRequest.new instead')
  static ListSessionsRequest create() => ListSessionsRequest._();
  static $pb.GeneratedMessage $_createMessage() => ListSessionsRequest._();
  @$core.override
  ListSessionsRequest createEmptyInstance() => ListSessionsRequest._();
  @$core.pragma('dart2js:noInline')
  static ListSessionsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListSessionsRequest>(
          ListSessionsRequest.$_createMessage);
  static ListSessionsRequest? _defaultInstance;
}

class ListSessionsResponse extends $pb.GeneratedMessage {
  factory ListSessionsResponse({
    $core.Iterable<AccountSession>? sessions,
  }) {
    final result = ListSessionsResponse._();
    if (sessions != null) result.sessions.addAll(sessions);
    return result;
  }

  ListSessionsResponse._();

  factory ListSessionsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListSessionsResponse()..mergeFromBuffer(data, registry);
  factory ListSessionsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListSessionsResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListSessionsResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.identity.v1'),
      createEmptyInstance: ListSessionsResponse.$_createMessage)
    ..pPM<AccountSession>(1, _omitFieldNames ? '' : 'sessions',
        subBuilder: AccountSession.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListSessionsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListSessionsResponse copyWith(void Function(ListSessionsResponse) updates) =>
      super.copyWith((message) => updates(message as ListSessionsResponse))
          as ListSessionsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListSessionsResponse() / ListSessionsResponse.new instead')
  static ListSessionsResponse create() => ListSessionsResponse._();
  static $pb.GeneratedMessage $_createMessage() => ListSessionsResponse._();
  @$core.override
  ListSessionsResponse createEmptyInstance() => ListSessionsResponse._();
  @$core.pragma('dart2js:noInline')
  static ListSessionsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListSessionsResponse>(
          ListSessionsResponse.$_createMessage);
  static ListSessionsResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<AccountSession> get sessions => $_getList(0);
}

class AccountSession extends $pb.GeneratedMessage {
  factory AccountSession({
    $core.String? id,
    SessionPlatform? platform,
    $0.Timestamp? signedInAt,
    $0.Timestamp? lastSeenAt,
    $core.bool? current,
  }) {
    final result = AccountSession._();
    if (id != null) result.id = id;
    if (platform != null) result.platform = platform;
    if (signedInAt != null) result.signedInAt = signedInAt;
    if (lastSeenAt != null) result.lastSeenAt = lastSeenAt;
    if (current != null) result.current = current;
    return result;
  }

  AccountSession._();

  factory AccountSession.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AccountSession()..mergeFromBuffer(data, registry);
  factory AccountSession.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AccountSession()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AccountSession',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.identity.v1'),
      createEmptyInstance: AccountSession.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aE<SessionPlatform>(2, _omitFieldNames ? '' : 'platform',
        enumValues: SessionPlatform.values)
    ..aOM<$0.Timestamp>(3, _omitFieldNames ? '' : 'signedInAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..aOM<$0.Timestamp>(4, _omitFieldNames ? '' : 'lastSeenAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..aOB(5, _omitFieldNames ? '' : 'current')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AccountSession clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AccountSession copyWith(void Function(AccountSession) updates) =>
      super.copyWith((message) => updates(message as AccountSession))
          as AccountSession;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use AccountSession() / AccountSession.new instead')
  static AccountSession create() => AccountSession._();
  static $pb.GeneratedMessage $_createMessage() => AccountSession._();
  @$core.override
  AccountSession createEmptyInstance() => AccountSession._();
  @$core.pragma('dart2js:noInline')
  static AccountSession getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<AccountSession>(
          AccountSession.$_createMessage);
  static AccountSession? _defaultInstance;

  /// Opaque.
  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  @$pb.TagNumber(2)
  SessionPlatform get platform => $_getN(1);
  @$pb.TagNumber(2)
  set platform(SessionPlatform value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasPlatform() => $_has(1);
  @$pb.TagNumber(2)
  void clearPlatform() => $_clearField(2);

  @$pb.TagNumber(3)
  $0.Timestamp get signedInAt => $_getN(2);
  @$pb.TagNumber(3)
  set signedInAt($0.Timestamp value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasSignedInAt() => $_has(2);
  @$pb.TagNumber(3)
  void clearSignedInAt() => $_clearField(3);
  @$pb.TagNumber(3)
  $0.Timestamp ensureSignedInAt() => $_ensure(2);

  /// The last use, a day old at most.
  @$pb.TagNumber(4)
  $0.Timestamp get lastSeenAt => $_getN(3);
  @$pb.TagNumber(4)
  set lastSeenAt($0.Timestamp value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasLastSeenAt() => $_has(3);
  @$pb.TagNumber(4)
  void clearLastSeenAt() => $_clearField(4);
  @$pb.TagNumber(4)
  $0.Timestamp ensureLastSeenAt() => $_ensure(3);

  /// The session that asks.
  @$pb.TagNumber(5)
  $core.bool get current => $_getBF(4);
  @$pb.TagNumber(5)
  set current($core.bool value) => $_setBool(4, value);
  @$pb.TagNumber(5)
  $core.bool hasCurrent() => $_has(4);
  @$pb.TagNumber(5)
  void clearCurrent() => $_clearField(5);
}

class EndSessionRequest extends $pb.GeneratedMessage {
  factory EndSessionRequest({
    $core.String? sessionId,
  }) {
    final result = EndSessionRequest._();
    if (sessionId != null) result.sessionId = sessionId;
    return result;
  }

  EndSessionRequest._();

  factory EndSessionRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      EndSessionRequest()..mergeFromBuffer(data, registry);
  factory EndSessionRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      EndSessionRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'EndSessionRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.identity.v1'),
      createEmptyInstance: EndSessionRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'sessionId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  EndSessionRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  EndSessionRequest copyWith(void Function(EndSessionRequest) updates) =>
      super.copyWith((message) => updates(message as EndSessionRequest))
          as EndSessionRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use EndSessionRequest() / EndSessionRequest.new instead')
  static EndSessionRequest create() => EndSessionRequest._();
  static $pb.GeneratedMessage $_createMessage() => EndSessionRequest._();
  @$core.override
  EndSessionRequest createEmptyInstance() => EndSessionRequest._();
  @$core.pragma('dart2js:noInline')
  static EndSessionRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<EndSessionRequest>(
          EndSessionRequest.$_createMessage);
  static EndSessionRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get sessionId => $_getSZ(0);
  @$pb.TagNumber(1)
  set sessionId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSessionId() => $_has(0);
  @$pb.TagNumber(1)
  void clearSessionId() => $_clearField(1);
}

class EndSessionResponse extends $pb.GeneratedMessage {
  factory EndSessionResponse() => EndSessionResponse._();

  EndSessionResponse._();

  factory EndSessionResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      EndSessionResponse()..mergeFromBuffer(data, registry);
  factory EndSessionResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      EndSessionResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'EndSessionResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.identity.v1'),
      createEmptyInstance: EndSessionResponse.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  EndSessionResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  EndSessionResponse copyWith(void Function(EndSessionResponse) updates) =>
      super.copyWith((message) => updates(message as EndSessionResponse))
          as EndSessionResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use EndSessionResponse() / EndSessionResponse.new instead')
  static EndSessionResponse create() => EndSessionResponse._();
  static $pb.GeneratedMessage $_createMessage() => EndSessionResponse._();
  @$core.override
  EndSessionResponse createEmptyInstance() => EndSessionResponse._();
  @$core.pragma('dart2js:noInline')
  static EndSessionResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<EndSessionResponse>(
          EndSessionResponse.$_createMessage);
  static EndSessionResponse? _defaultInstance;
}

class EndOtherSessionsResponse extends $pb.GeneratedMessage {
  factory EndOtherSessionsResponse({
    $0.Timestamp? sessionsValidAfter,
  }) {
    final result = EndOtherSessionsResponse._();
    if (sessionsValidAfter != null)
      result.sessionsValidAfter = sessionsValidAfter;
    return result;
  }

  EndOtherSessionsResponse._();

  factory EndOtherSessionsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      EndOtherSessionsResponse()..mergeFromBuffer(data, registry);
  factory EndOtherSessionsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      EndOtherSessionsResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'EndOtherSessionsResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.identity.v1'),
      createEmptyInstance: EndOtherSessionsResponse.$_createMessage)
    ..aOM<$0.Timestamp>(1, _omitFieldNames ? '' : 'sessionsValidAfter',
        subBuilder: $0.Timestamp.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  EndOtherSessionsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  EndOtherSessionsResponse copyWith(
          void Function(EndOtherSessionsResponse) updates) =>
      super.copyWith((message) => updates(message as EndOtherSessionsResponse))
          as EndOtherSessionsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use EndOtherSessionsResponse() / EndOtherSessionsResponse.new instead')
  static EndOtherSessionsResponse create() => EndOtherSessionsResponse._();
  static $pb.GeneratedMessage $_createMessage() => EndOtherSessionsResponse._();
  @$core.override
  EndOtherSessionsResponse createEmptyInstance() =>
      EndOtherSessionsResponse._();
  @$core.pragma('dart2js:noInline')
  static EndOtherSessionsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<EndOtherSessionsResponse>(
          EndOtherSessionsResponse.$_createMessage);
  static EndOtherSessionsResponse? _defaultInstance;

  /// The account's session cut after the call: every session that signed in before it is refused.
  @$pb.TagNumber(1)
  $0.Timestamp get sessionsValidAfter => $_getN(0);
  @$pb.TagNumber(1)
  set sessionsValidAfter($0.Timestamp value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasSessionsValidAfter() => $_has(0);
  @$pb.TagNumber(1)
  void clearSessionsValidAfter() => $_clearField(1);
  @$pb.TagNumber(1)
  $0.Timestamp ensureSessionsValidAfter() => $_ensure(0);
}

class RemoveSignInMethodResponse extends $pb.GeneratedMessage {
  factory RemoveSignInMethodResponse({
    $core.Iterable<SignInMethod>? methods,
    $core.bool? otherSessionsEnded,
  }) {
    final result = RemoveSignInMethodResponse._();
    if (methods != null) result.methods.addAll(methods);
    if (otherSessionsEnded != null)
      result.otherSessionsEnded = otherSessionsEnded;
    return result;
  }

  RemoveSignInMethodResponse._();

  factory RemoveSignInMethodResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RemoveSignInMethodResponse()..mergeFromBuffer(data, registry);
  factory RemoveSignInMethodResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RemoveSignInMethodResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RemoveSignInMethodResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.identity.v1'),
      createEmptyInstance: RemoveSignInMethodResponse.$_createMessage)
    ..pPM<SignInMethod>(1, _omitFieldNames ? '' : 'methods',
        subBuilder: SignInMethod.$_createMessage)
    ..aOB(2, _omitFieldNames ? '' : 'otherSessionsEnded')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RemoveSignInMethodResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RemoveSignInMethodResponse copyWith(
          void Function(RemoveSignInMethodResponse) updates) =>
      super.copyWith(
              (message) => updates(message as RemoveSignInMethodResponse))
          as RemoveSignInMethodResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use RemoveSignInMethodResponse() / RemoveSignInMethodResponse.new instead')
  static RemoveSignInMethodResponse create() => RemoveSignInMethodResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      RemoveSignInMethodResponse._();
  @$core.override
  RemoveSignInMethodResponse createEmptyInstance() =>
      RemoveSignInMethodResponse._();
  @$core.pragma('dart2js:noInline')
  static RemoveSignInMethodResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RemoveSignInMethodResponse>(
          RemoveSignInMethodResponse.$_createMessage);
  static RemoveSignInMethodResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<SignInMethod> get methods => $_getList(0);

  /// True when the account's other sessions were ended (always, once the method is gone).
  @$pb.TagNumber(2)
  $core.bool get otherSessionsEnded => $_getBF(1);
  @$pb.TagNumber(2)
  set otherSessionsEnded($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasOtherSessionsEnded() => $_has(1);
  @$pb.TagNumber(2)
  void clearOtherSessionsEnded() => $_clearField(2);
}

class IdentityServiceApi {
  final $pb.RpcClient _client;

  IdentityServiceApi(this._client);

  /// Creates the caller's profile after Firebase sign-up. Idempotent by uid: a replay returns the existing profile.
  /// Transaction: read users/{uid} + handles/{h}; create users, handles, graph.
  /// Needs a verified identity (Google, Apple or a password account with a verified email),
  /// else FAILED_PRECONDITION + EMAIL_NOT_VERIFIED.
  $async.Future<CreateProfileResponse> createProfile(
          $pb.ClientContext? ctx, CreateProfileRequest request) =>
      _client.invoke<CreateProfileResponse>(ctx, 'IdentityService',
          'CreateProfile', request, CreateProfileResponse());

  /// Handle availability check for the sign-up form. In-memory rate limited (20/min/uid); there is no daily cap, so
  /// only the per-minute bucket can reject.
  /// Needs a verified identity: a password account whose email is unverified, and any sign-in other than Google,
  /// Apple or verified password, gets FAILED_PRECONDITION + EMAIL_NOT_VERIFIED before any lookup
  /// (and before any rate limiter). The client shows the "verify your email" banner and refreshes the ID token.
  /// "Taken" is reported even when the handle's owner blocked the caller (accepted residual).
  /// Free handles are negatively cached 10 s per instance (a just-freed handle may read "taken" for <= 60 s).
  $async.Future<CheckHandleAvailabilityResponse> checkHandleAvailability(
          $pb.ClientContext? ctx, CheckHandleAvailabilityRequest request) =>
      _client.invoke<CheckHandleAvailabilityResponse>(
          ctx,
          'IdentityService',
          'CheckHandleAvailability',
          request,
          CheckHandleAvailabilityResponse());

  /// Up to 5 free handles to offer when the handle the caller chose is taken (sign-up and Change handle). Read-only.
  /// Gated by FEATURE_HANDLE_SUGGESTIONS (FEATURE_DISABLED feature=handle_suggestions while off) and shares the
  /// CheckHandleAvailability limiter bucket and its verified-identity gate. Candidates are derived from the input
  /// (suffixes such as "name2" or "name_2"), each checked with the same format and reserved rules, and never equal the
  /// input. Reads: at most one batched handles lookup over at most 12 candidates per call; no negative cache is used.
  $async.Future<SuggestHandlesResponse> suggestHandles(
          $pb.ClientContext? ctx, SuggestHandlesRequest request) =>
      _client.invoke<SuggestHandlesResponse>(ctx, 'IdentityService',
          'SuggestHandles', request, SuggestHandlesResponse());

  /// The caller's own profile + account state. users/{uid} instance-cached 60 s (updated in place on own writes).
  /// unread_notification_count: the notifications with createdAt > users.notificationsSeenAt that ListNotifications
  /// would show by its block and mute rule: a row whose displayed actor the caller blocks or mutes, or who blocks the
  /// caller (including the blocked-by overflow lookup), is not counted. It does NOT apply ListNotifications' account
  /// status rule, so a row whose actor is no longer ACTIVE still counts until it is purged. Capped at 100, cached 30 s;
  /// a failed count answers 0 (not cached) and GetMe still answers.
  /// Rate limit: its own per-user bucket, RATE_LIMIT_GET_ME_PER_MIN (default 60/min per instance); no daily cap.
  /// enabled_features comes from server env config, with no lookup.
  /// pending_follow_request_count: for a protected caller only, a count() aggregation on followRequests
  /// where followeeId == caller, cached 30 s; every other caller gets 0 without a lookup. A
  /// failed count leaves it 0 and GetMe still answers.
  /// unread_conversation_count: only when FEATURE_MESSAGING is on for the caller, a count() aggregation
  /// on users/{uid}/dmInbox where unreadCount > 0, Limit 100, cached 30 s; no lookup otherwise.
  /// home_tabs: from users/{uid}, already read, so no lookup.
  $async.Future<GetMeResponse> getMe(
          $pb.ClientContext? ctx, GetMeRequest request) =>
      _client.invoke<GetMeResponse>(
          ctx, 'IdentityService', 'GetMe', request, GetMeResponse());

  /// Public profile by id or handle. Returns NOT_FOUND if the target blocked the caller, byte-identical to the
  /// error for a missing user (no existence leak). The check uses the caller's own graph (blockedBy).
  /// A caller who blocks the target still gets the profile (so they can unblock).
  /// A protected account's profile is returned to every caller with every field, is_private and the
  /// counts included, except pinned_post_id, which is empty unless the caller is the account or follows it (0 extra
  /// reads: the follow bit comes from the caller's cached graph).
  /// Reads: handles (if by handle) + users + caller graph; all instance-cached 60 s; a handle that doesn't exist is
  /// negatively cached 10 s.
  $async.Future<GetProfileResponse> getProfile(
          $pb.ClientContext? ctx, GetProfileRequest request) =>
      _client.invoke<GetProfileResponse>(
          ctx, 'IdentityService', 'GetProfile', request, GetProfileResponse());

  /// Partial update; only fields that are set are changed. Naturally idempotent (sets values).
  /// A change to display_name or avatar enqueues the author-snapshot refresh job:
  /// async <= 100 post writes.
  /// Private accounts: is_private=true needs FEATURE_PRIVATE_ACCOUNTS (wire name
  /// "private_accounts") on for the caller, else FAILED_PRECONDITION + FEATURE_DISABLED, metadata["feature"] =
  /// "private_accounts", writing nothing, checked before any read; a request that sets it with other fields is refused whole
  /// while the flag is off for the caller. is_private=false is accepted from any caller whatever the flag, globally off
  /// included. A changed is_private runs one transaction that reads users and the protected-author set fresh
  /// and writes isPrivate and the set (add or remove the uid); it does not touch quotas/{uid}.
  /// A value equal to the stored one writes nothing. Protecting
  /// while PROTECTED_AUTHORS_MAX (20,000) accounts are protected => FAILED_PRECONDITION + LIMIT_REACHED,
  /// metadata["limit"] = "private_accounts", writing nothing. No post is rewritten (there is no visibility job): every
  /// read path applies the new setting at once on the instance that committed it and within 60 s on the others.
  /// Existing followers stay. After an unprotect commit the server publishes one privacy_public job (the jobs topic)
  /// that accepts every pending follow request (in pages of 100),
  /// so the request path does none of that work; a failed publish is logged at ERROR. A toggle enqueues no
  /// author-snapshot job.
  /// Profile extras: setting location, website or pinned_post_id
  /// (any non-empty value, whitespace-only included) needs FEATURE_PROFILE_EXTRAS (wire name "profile_extras") on for the
  /// caller; otherwise FAILED_PRECONDITION + FEATURE_DISABLED, metadata["feature"] = "profile_extras", writing nothing, checked
  /// before validation. A request from outside the cohort that mixes a clear with a set is refused whole. The exact
  /// string "" is a clear (location or website emptied, pin removed) and is accepted from any
  /// authenticated caller whatever the flag, globally off included, and is handled like a bio edit. While the flag
  /// is globally off the response omits website and pinned_post_id (Profile). DEGRADED_MODE=readonly still refuses the
  /// write. The display_name, bio and avatar path is unchanged. A location, website or pin change does not enqueue the author-snapshot job
  /// (none of them is in AuthorSnapshot). Field rules are on the request fields.
  /// A request that changes nothing writes nothing. Per-uid daily call cap
  /// PROFILE_UPDATES_PER_DAY, 100 calls/uid/IST day per instance (600 with 6) => RATE_LIMITED,
  /// metadata["limit"] = "profile_update_daily", retry_after = time to IST midnight, before any lookup.
  /// Replaced and removed images: a commit that replaced or removed the avatar
  /// hands the old image to a best-effort retire step after the commit (the old URLs come from the document the
  /// transaction read, and at most 1 Pub/Sub publish goes out); a failed hand-over is logged at ERROR and the image stays until account deletion.
  /// The async job (kind profile_media_retired on the jobs topic) runs once per
  /// image, and deletes the old public objects 24-48 h later through a bucket lifecycle rule, only while
  /// PROFILE_MEDIA_RETIRE allows it (off by default; all for avatars). A retired image can never be set
  /// again: it answers MEDIA_NOT_READY like any unusable id.
  $async.Future<UpdateProfileResponse> updateProfile(
          $pb.ClientContext? ctx, UpdateProfileRequest request) =>
      _client.invoke<UpdateProfileResponse>(ctx, 'IdentityService',
          'UpdateProfile', request, UpdateProfileResponse());

  /// Rename. Transaction: read users + handles/{new}; create handles/{new}, delete handles/{old}, update users.
  /// Cooldown 7 days (config HANDLE_CHANGE_COOLDOWN). Enqueues the author-snapshot refresh job.
  $async.Future<ChangeHandleResponse> changeHandle(
          $pb.ClientContext? ctx, ChangeHandleRequest request) =>
      _client.invoke<ChangeHandleResponse>(ctx, 'IdentityService',
          'ChangeHandle', request, ChangeHandleResponse());

  /// Irreversible account deletion of the caller's own account. The uid always comes from the ID token; the
  /// request has no uid field and must never get one. Requires a recent sign-in: ID token auth_time older than
  /// ACCOUNT_DELETE_REAUTH_MAX_AGE (5 min) or missing => FAILED_PRECONDITION + ERROR_REASON_REAUTH_REQUIRED, writing nothing.
  /// ACTIVE and SUSPENDED callers may both delete: this is the only RPC the account-status interceptor
  /// lets a SUSPENDED or DELETING caller through to.
  /// Sync part: one transaction reads users/{uid} fresh and sets status = DELETING, updatedAt, deletionRequestedAt and
  /// deletionJob{seq: 0} (no job doc); after the commit it publishes {kind: account_delete, uid, seq: 0} to the
  /// `jobs` Pub/Sub topic. A failed publish still returns success: a replay or the daily backstop re-publishes.
  /// Replay: a caller already DELETING (same or new idempotency_key) gets the stored deletion_requested_at and writes nothing,
  /// and the current job seq is re-published (deduped by the job).
  /// The job (`/internal/pubsub/jobs`, self-chaining, <= 20 s of work per delivery) disables the Firebase Auth user and
  /// revokes refresh tokens on its first delivery, waits until 120 s after deletionRequestedAt, then
  /// deletes posts, the social graph, later-slice data, exports, handle and the quotas doc in batches of <= 500, then the
  /// Firebase Auth user, and users/{uid} last. Reference account (300 posts, 100 following, 100 followers) completes in
  /// about 3-5 minutes. Existing ID tokens stay valid up to 1 h but are rejected by the interceptor.
  /// Only the per-minute default bucket limits it (no daily cap). DEGRADED_MODE=readonly rejects it; a
  /// started deletion still finishes.
  $async.Future<DeleteAccountResponse> deleteAccount(
          $pb.ClientContext? ctx, DeleteAccountRequest request) =>
      _client.invoke<DeleteAccountResponse>(ctx, 'IdentityService',
          'DeleteAccount', request, DeleteAccountResponse());

  /// Starts a data export of the caller's own account. Doc id = hash(uid, idempotency_key), so a replay with the same key
  /// returns the same export and status. One export runs at a time per user: while one is PENDING (and under 24 h old),
  /// a request with a new key returns that export, so export_id may belong to an earlier request; that key starts its own
  /// export if retried after that one finished. After the commit it publishes {kind: account_export, export_id} to the
  /// `jobs` topic; one delivery writes a single JSON file (account, profile, graph, posts; never who blocked you) to the
  /// private `<project>-exports` bucket and sets READY, usually within a minute.
  /// Requires a recent sign-in, like DeleteAccount: ID token auth_time older than ACCOUNT_DELETE_REAUTH_MAX_AGE (5 min)
  /// or missing => FAILED_PRECONDITION + ERROR_REASON_REAUTH_REQUIRED, writing nothing; also on a replay.
  /// GetAccountExport is not gated, so polling and the download keep working after the window.
  /// Only the per-minute default bucket limits it (no daily cap). The transaction reads and touches quotas/{uid}
  /// without counting anything, so two racing requests conflict and the loser replays the winner's export.
  /// DEGRADED_MODE=readonly rejects it.
  $async.Future<RequestAccountExportResponse> requestAccountExport(
          $pb.ClientContext? ctx, RequestAccountExportRequest request) =>
      _client.invoke<RequestAccountExportResponse>(ctx, 'IdentityService',
          'RequestAccountExport', request, RequestAccountExportResponse());

  /// Export status; when READY returns a fresh 15-minute signed GET URL (signed per call, never stored or logged).
  /// NOT_FOUND, byte-identical in every case, when the export doesn't exist, belongs to another user, or is past
  /// expires_at (even if the TTL or bucket lifecycle has not deleted it yet).
  /// Only the per-minute default bucket limits it (no daily cap).
  $async.Future<GetAccountExportResponse> getAccountExport(
          $pb.ClientContext? ctx, GetAccountExportRequest request) =>
      _client.invoke<GetAccountExportResponse>(ctx, 'IdentityService',
          'GetAccountExport', request, GetAccountExportResponse());

  /// F2 Creator Studio insights: the caller's own daily stats over the last window_days IST days (today included) and
  /// the window before it, plus up to 5 of the caller's posts by lifetime view count. Caller only: there is no target
  /// field, so nobody can read another account's insights. Not affected by whether view counts are shown publicly.
  /// Gated by FEATURE_CREATOR_INSIGHTS on for the caller: off is FAILED_PRECONDITION + FEATURE_DISABLED with metadata
  /// feature=creator_insights, before any Firestore read.
  /// Data: users/{uid}/dailyStats/{yyyymmdd IST}_{shard} {impressions, engagements, followersGained, followersLost}, written by
  /// the view rollup (impressions, about every 15 minutes), likes, reposts, replies and quotes received from other
  /// accounts (engagements; an undo subtracts on the day of the undo) and follows (gained and lost). Docs expire 400
  /// days after their day. Stats are only collected while the flag is not globally off.
  /// Reads: one range query over the 2 x window_days days, one read per stored shard doc (each day is up to 4 docs; at
  /// most 224 at the default, usually far fewer), plus one top-posts query (Limit 5). When the
  /// top-posts index is missing, top_posts is empty and the rest still answers.
  /// Rate limit: its own per-user bucket, RATE_LIMIT_CREATOR_INSIGHTS_PER_MIN (default 10/min per instance); no daily cap.
  $async.Future<GetCreatorInsightsResponse> getCreatorInsights(
          $pb.ClientContext? ctx, GetCreatorInsightsRequest request) =>
      _client.invoke<GetCreatorInsightsResponse>(ctx, 'IdentityService',
          'GetCreatorInsights', request, GetCreatorInsightsResponse());

  /// ListSignInMethods lists the sign-in methods linked to the caller's account that can sign in to Dzeroth
  /// (google.com, apple.com, password), each with whether the account trusts it. Behind FEATURE_SIGN_IN_METHODS.
  /// 1 Firebase Auth read, at most 1 Firestore read, no writes. The list has at most 3 entries; next_cursor is always "".
  $async.Future<ListSignInMethodsResponse> listSignInMethods(
          $pb.ClientContext? ctx, ListSignInMethodsRequest request) =>
      _client.invoke<ListSignInMethodsResponse>(ctx, 'IdentityService',
          'ListSignInMethods', request, ListSignInMethodsResponse());

  /// ConfirmSignInMethods marks the given methods as the account's own. It needs a recent sign-in
  /// (ACCOUNT_DELETE_REAUTH_MAX_AGE, else REAUTH_REQUIRED) with a method that is already confirmed (else
  /// SIGN_IN_METHOD_UNCONFIRMED). Refs not linked to the account right now are ignored.
  $async.Future<ConfirmSignInMethodsResponse> confirmSignInMethods(
          $pb.ClientContext? ctx, ConfirmSignInMethodsRequest request) =>
      _client.invoke<ConfirmSignInMethodsResponse>(ctx, 'IdentityService',
          'ConfirmSignInMethods', request, ConfirmSignInMethodsResponse());

  /// RemoveSignInMethod unlinks one method from the account in Firebase Auth. It then ends every other session (a new
  /// session cut at this session's sign-in time, and a refresh-token revoke), so a session that signed in with the
  /// removed method stops. It needs a recent sign-in with a confirmed method. It refuses the method this session signed
  /// in with and the account's last method that can sign in (FAILED_PRECONDITION). A retry is safe: a method that is
  /// already gone is skipped, and the cut and revoke run again.
  $async.Future<RemoveSignInMethodResponse> removeSignInMethod(
          $pb.ClientContext? ctx, RemoveSignInMethodRequest request) =>
      _client.invoke<RemoveSignInMethodResponse>(ctx, 'IdentityService',
          'RemoveSignInMethod', request, RemoveSignInMethodResponse());

  /// EndOtherSessions ends every session of the caller's account that signed in before this one: it advances
  /// users/{uid}.sessionsValidAfter to max(stored, this token's auth_time), so those sessions get UNAUTHENTICATED +
  /// SESSION_ENDED on every RPC until they sign in again (another server instance may accept them for up to 60 s).
  /// This session is kept. It does not revoke refresh tokens: the app calls it right after a Firebase password change,
  /// which already revoked every other session's refresh token, and only the API's own cut was missing.
  /// Needs a recent sign-in (ACCOUNT_DELETE_REAUTH_MAX_AGE, else FAILED_PRECONDITION + REAUTH_REQUIRED) and a token
  /// that Firebase has not revoked since it was minted (checked against Firebase Auth on every call). Idempotent: the
  /// cut only moves forward, so a retry writes nothing. 1 Auth read, 1 Firestore transaction (1 read, at most 1 write).
  /// Writes one PII-safe auth_event=sessions_ended audit line with the reason.
  $async.Future<EndOtherSessionsResponse> endOtherSessions(
          $pb.ClientContext? ctx, EndOtherSessionsRequest request) =>
      _client.invoke<EndOtherSessionsResponse>(ctx, 'IdentityService',
          'EndOtherSessions', request, EndOtherSessionsResponse());

  /// ListSessions is where the caller's account is signed in: the sessions GetMe has seen in the last 90 days that were
  /// not ended, this one first, then by last use. Nothing but the kind of app and two dates is kept of a session: no
  /// address, no place, no device name. FEATURE_DEVICE_SIGN_OUT. No extra Firestore read (the cached profile, up to 60 s old).
  $async.Future<ListSessionsResponse> listSessions(
          $pb.ClientContext? ctx, ListSessionsRequest request) =>
      _client.invoke<ListSessionsResponse>(ctx, 'IdentityService',
          'ListSessions', request, ListSessionsResponse());

  /// EndSession ends one other session of the account: from then on it gets UNAUTHENTICATED + SESSION_ENDED on every RPC
  /// (another server instance may accept it for up to 60 s), and that session's push registrations are dropped, so its
  /// device gets no more notifications and every other device keeps them. Rules as EndOtherSessions.
  /// The caller's own session is refused (VALIDATION "session_id"); one that is unknown or already ended is a no-op.
  /// LIMIT_REACHED "ended_sessions" once 40 are kept: EndOtherSessions clears them. 1 Auth read, 1 Firestore transaction
  /// (1 read, at most 1 write). Writes one PII-safe auth_event=session_ended audit line.
  $async.Future<EndSessionResponse> endSession(
          $pb.ClientContext? ctx, EndSessionRequest request) =>
      _client.invoke<EndSessionResponse>(
          ctx, 'IdentityService', 'EndSession', request, EndSessionResponse());
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
