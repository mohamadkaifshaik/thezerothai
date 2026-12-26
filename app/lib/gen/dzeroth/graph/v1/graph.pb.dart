// This is a generated file - do not edit.
//
// Generated from dzeroth/graph/v1/graph.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:async' as $async;
import 'dart:core' as $core;

import 'package:protobuf/protobuf.dart' as $pb;
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as $1;

import '../../common/v1/common.pb.dart' as $0;
import 'graph.pbenum.dart';

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

export 'graph.pbenum.dart';

class Relationship extends $pb.GeneratedMessage {
  factory Relationship({
    $core.String? userId,
    FollowState? followState,
    $core.bool? blocking,
    $core.bool? muting,
  }) {
    final result = Relationship._();
    if (userId != null) result.userId = userId;
    if (followState != null) result.followState = followState;
    if (blocking != null) result.blocking = blocking;
    if (muting != null) result.muting = muting;
    return result;
  }

  Relationship._();

  factory Relationship.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Relationship()..mergeFromBuffer(data, registry);
  factory Relationship.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Relationship()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Relationship',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.graph.v1'),
      createEmptyInstance: Relationship.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'userId')
    ..aE<FollowState>(2, _omitFieldNames ? '' : 'followState',
        enumValues: FollowState.values)
    ..aOB(3, _omitFieldNames ? '' : 'blocking')
    ..aOB(4, _omitFieldNames ? '' : 'muting')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Relationship clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Relationship copyWith(void Function(Relationship) updates) =>
      super.copyWith((message) => updates(message as Relationship))
          as Relationship;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Relationship() / Relationship.new instead')
  static Relationship create() => Relationship._();
  static $pb.GeneratedMessage $_createMessage() => Relationship._();
  @$core.override
  Relationship createEmptyInstance() => Relationship._();
  @$core.pragma('dart2js:noInline')
  static Relationship getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<Relationship>(
          Relationship.$_createMessage);
  static Relationship? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get userId => $_getSZ(0);
  @$pb.TagNumber(1)
  set userId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasUserId() => $_has(0);
  @$pb.TagNumber(1)
  void clearUserId() => $_clearField(1);

  @$pb.TagNumber(2)
  FollowState get followState => $_getN(1);
  @$pb.TagNumber(2)
  set followState(FollowState value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasFollowState() => $_has(1);
  @$pb.TagNumber(2)
  void clearFollowState() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.bool get blocking => $_getBF(2);
  @$pb.TagNumber(3)
  set blocking($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasBlocking() => $_has(2);
  @$pb.TagNumber(3)
  void clearBlocking() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.bool get muting => $_getBF(3);
  @$pb.TagNumber(4)
  set muting($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasMuting() => $_has(3);
  @$pb.TagNumber(4)
  void clearMuting() => $_clearField(4);
}

/// A user row in a list, with when the edge was created (unset for blocked/muted: stored as plain uid arrays).
class UserListItem extends $pb.GeneratedMessage {
  factory UserListItem({
    $0.AuthorSnapshot? user,
    $1.Timestamp? since,
    Relationship? relationship,
    $core.String? bio,
    $core.bool? unavailable,
  }) {
    final result = UserListItem._();
    if (user != null) result.user = user;
    if (since != null) result.since = since;
    if (relationship != null) result.relationship = relationship;
    if (bio != null) result.bio = bio;
    if (unavailable != null) result.unavailable = unavailable;
    return result;
  }

  UserListItem._();

  factory UserListItem.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UserListItem()..mergeFromBuffer(data, registry);
  factory UserListItem.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UserListItem()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'UserListItem',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.graph.v1'),
      createEmptyInstance: UserListItem.$_createMessage)
    ..aOM<$0.AuthorSnapshot>(1, _omitFieldNames ? '' : 'user',
        subBuilder: $0.AuthorSnapshot.$_createMessage)
    ..aOM<$1.Timestamp>(2, _omitFieldNames ? '' : 'since',
        subBuilder: $1.Timestamp.$_createMessage)
    ..aOM<Relationship>(3, _omitFieldNames ? '' : 'relationship',
        subBuilder: Relationship.$_createMessage)
    ..aOS(4, _omitFieldNames ? '' : 'bio')
    ..aOB(5, _omitFieldNames ? '' : 'unavailable')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UserListItem clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UserListItem copyWith(void Function(UserListItem) updates) =>
      super.copyWith((message) => updates(message as UserListItem))
          as UserListItem;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use UserListItem() / UserListItem.new instead')
  static UserListItem create() => UserListItem._();
  static $pb.GeneratedMessage $_createMessage() => UserListItem._();
  @$core.override
  UserListItem createEmptyInstance() => UserListItem._();
  @$core.pragma('dart2js:noInline')
  static UserListItem getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<UserListItem>(
          UserListItem.$_createMessage);
  static UserListItem? _defaultInstance;

  @$pb.TagNumber(1)
  $0.AuthorSnapshot get user => $_getN(0);
  @$pb.TagNumber(1)
  set user($0.AuthorSnapshot value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasUser() => $_has(0);
  @$pb.TagNumber(1)
  void clearUser() => $_clearField(1);
  @$pb.TagNumber(1)
  $0.AuthorSnapshot ensureUser() => $_ensure(0);

  /// When the follow was made; on ListBlockedUsers / ListMutedUsers when the caller blocked or muted the person (unset for
  /// one from before the date was kept).
  @$pb.TagNumber(2)
  $1.Timestamp get since => $_getN(1);
  @$pb.TagNumber(2)
  set since($1.Timestamp value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasSince() => $_has(1);
  @$pb.TagNumber(2)
  void clearSince() => $_clearField(2);
  @$pb.TagNumber(2)
  $1.Timestamp ensureSince() => $_ensure(1);

  /// The caller's relationship to `user`, computed from the caller's own graph, so clients can render
  /// follow buttons on list rows without calling GetRelationships.
  @$pb.TagNumber(3)
  Relationship get relationship => $_getN(2);
  @$pb.TagNumber(3)
  set relationship(Relationship value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasRelationship() => $_has(2);
  @$pb.TagNumber(3)
  void clearRelationship() => $_clearField(3);
  @$pb.TagNumber(3)
  Relationship ensureRelationship() => $_ensure(2);

  /// The user's bio (<= 160 chars), hydrated from the live profile like `user` (up to 60 s stale); empty if none.
  /// Lets the follower, following and suggested rows show it without a second call. Costs no extra read.
  @$pb.TagNumber(4)
  $core.String get bio => $_getSZ(3);
  @$pb.TagNumber(4)
  set bio($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasBio() => $_has(3);
  @$pb.TagNumber(4)
  void clearBio() => $_clearField(4);

  /// True only on ListBlockedUsers / ListMutedUsers rows for an account that also blocked the caller: user carries only
  /// user_id (no handle, name or avatar) and bio is empty. Clients show "Unavailable account" with the Unblock or
  /// Unmute action, which still works on it.
  @$pb.TagNumber(5)
  $core.bool get unavailable => $_getBF(4);
  @$pb.TagNumber(5)
  set unavailable($core.bool value) => $_setBool(4, value);
  @$pb.TagNumber(5)
  $core.bool hasUnavailable() => $_has(4);
  @$pb.TagNumber(5)
  void clearUnavailable() => $_clearField(5);
}

class FollowRequest extends $pb.GeneratedMessage {
  factory FollowRequest({
    $core.String? idempotencyKey,
    $core.String? userId,
  }) {
    final result = FollowRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (userId != null) result.userId = userId;
    return result;
  }

  FollowRequest._();

  factory FollowRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      FollowRequest()..mergeFromBuffer(data, registry);
  factory FollowRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      FollowRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'FollowRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.graph.v1'),
      createEmptyInstance: FollowRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'userId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  FollowRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  FollowRequest copyWith(void Function(FollowRequest) updates) =>
      super.copyWith((message) => updates(message as FollowRequest))
          as FollowRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use FollowRequest() / FollowRequest.new instead')
  static FollowRequest create() => FollowRequest._();
  static $pb.GeneratedMessage $_createMessage() => FollowRequest._();
  @$core.override
  FollowRequest createEmptyInstance() => FollowRequest._();
  @$core.pragma('dart2js:noInline')
  static FollowRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<FollowRequest>(
          FollowRequest.$_createMessage);
  static FollowRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  /// [A-Za-z0-9-]{1,128}. `_` is reserved (the follows doc-id separator); anything else => VALIDATION.
  /// The same charset applies to every user_id / user_ids field in this service.
  @$pb.TagNumber(2)
  $core.String get userId => $_getSZ(1);
  @$pb.TagNumber(2)
  set userId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasUserId() => $_has(1);
  @$pb.TagNumber(2)
  void clearUserId() => $_clearField(2);
}

class FollowResponse extends $pb.GeneratedMessage {
  factory FollowResponse({
    Relationship? relationship,
  }) {
    final result = FollowResponse._();
    if (relationship != null) result.relationship = relationship;
    return result;
  }

  FollowResponse._();

  factory FollowResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      FollowResponse()..mergeFromBuffer(data, registry);
  factory FollowResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      FollowResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'FollowResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.graph.v1'),
      createEmptyInstance: FollowResponse.$_createMessage)
    ..aOM<Relationship>(1, _omitFieldNames ? '' : 'relationship',
        subBuilder: Relationship.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  FollowResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  FollowResponse copyWith(void Function(FollowResponse) updates) =>
      super.copyWith((message) => updates(message as FollowResponse))
          as FollowResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use FollowResponse() / FollowResponse.new instead')
  static FollowResponse create() => FollowResponse._();
  static $pb.GeneratedMessage $_createMessage() => FollowResponse._();
  @$core.override
  FollowResponse createEmptyInstance() => FollowResponse._();
  @$core.pragma('dart2js:noInline')
  static FollowResponse getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<FollowResponse>(
          FollowResponse.$_createMessage);
  static FollowResponse? _defaultInstance;

  @$pb.TagNumber(1)
  Relationship get relationship => $_getN(0);
  @$pb.TagNumber(1)
  set relationship(Relationship value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasRelationship() => $_has(0);
  @$pb.TagNumber(1)
  void clearRelationship() => $_clearField(1);
  @$pb.TagNumber(1)
  Relationship ensureRelationship() => $_ensure(0);
}

class UnfollowRequest extends $pb.GeneratedMessage {
  factory UnfollowRequest({
    $core.String? idempotencyKey,
    $core.String? userId,
  }) {
    final result = UnfollowRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (userId != null) result.userId = userId;
    return result;
  }

  UnfollowRequest._();

  factory UnfollowRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UnfollowRequest()..mergeFromBuffer(data, registry);
  factory UnfollowRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UnfollowRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'UnfollowRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.graph.v1'),
      createEmptyInstance: UnfollowRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'userId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UnfollowRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UnfollowRequest copyWith(void Function(UnfollowRequest) updates) =>
      super.copyWith((message) => updates(message as UnfollowRequest))
          as UnfollowRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use UnfollowRequest() / UnfollowRequest.new instead')
  static UnfollowRequest create() => UnfollowRequest._();
  static $pb.GeneratedMessage $_createMessage() => UnfollowRequest._();
  @$core.override
  UnfollowRequest createEmptyInstance() => UnfollowRequest._();
  @$core.pragma('dart2js:noInline')
  static UnfollowRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<UnfollowRequest>(
          UnfollowRequest.$_createMessage);
  static UnfollowRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get userId => $_getSZ(1);
  @$pb.TagNumber(2)
  set userId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasUserId() => $_has(1);
  @$pb.TagNumber(2)
  void clearUserId() => $_clearField(2);
}

class UnfollowResponse extends $pb.GeneratedMessage {
  factory UnfollowResponse({
    Relationship? relationship,
  }) {
    final result = UnfollowResponse._();
    if (relationship != null) result.relationship = relationship;
    return result;
  }

  UnfollowResponse._();

  factory UnfollowResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UnfollowResponse()..mergeFromBuffer(data, registry);
  factory UnfollowResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UnfollowResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'UnfollowResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.graph.v1'),
      createEmptyInstance: UnfollowResponse.$_createMessage)
    ..aOM<Relationship>(1, _omitFieldNames ? '' : 'relationship',
        subBuilder: Relationship.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UnfollowResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UnfollowResponse copyWith(void Function(UnfollowResponse) updates) =>
      super.copyWith((message) => updates(message as UnfollowResponse))
          as UnfollowResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use UnfollowResponse() / UnfollowResponse.new instead')
  static UnfollowResponse create() => UnfollowResponse._();
  static $pb.GeneratedMessage $_createMessage() => UnfollowResponse._();
  @$core.override
  UnfollowResponse createEmptyInstance() => UnfollowResponse._();
  @$core.pragma('dart2js:noInline')
  static UnfollowResponse getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<UnfollowResponse>(
          UnfollowResponse.$_createMessage);
  static UnfollowResponse? _defaultInstance;

  @$pb.TagNumber(1)
  Relationship get relationship => $_getN(0);
  @$pb.TagNumber(1)
  set relationship(Relationship value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasRelationship() => $_has(0);
  @$pb.TagNumber(1)
  void clearRelationship() => $_clearField(1);
  @$pb.TagNumber(1)
  Relationship ensureRelationship() => $_ensure(0);
}

class ListFollowRequestsRequest extends $pb.GeneratedMessage {
  factory ListFollowRequestsRequest({
    $core.int? pageSize,
    $core.String? pageToken,
  }) {
    final result = ListFollowRequestsRequest._();
    if (pageSize != null) result.pageSize = pageSize;
    if (pageToken != null) result.pageToken = pageToken;
    return result;
  }

  ListFollowRequestsRequest._();

  factory ListFollowRequestsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListFollowRequestsRequest()..mergeFromBuffer(data, registry);
  factory ListFollowRequestsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListFollowRequestsRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListFollowRequestsRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.graph.v1'),
      createEmptyInstance: ListFollowRequestsRequest.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'pageSize')
    ..aOS(2, _omitFieldNames ? '' : 'pageToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListFollowRequestsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListFollowRequestsRequest copyWith(
          void Function(ListFollowRequestsRequest) updates) =>
      super.copyWith((message) => updates(message as ListFollowRequestsRequest))
          as ListFollowRequestsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListFollowRequestsRequest() / ListFollowRequestsRequest.new instead')
  static ListFollowRequestsRequest create() => ListFollowRequestsRequest._();
  static $pb.GeneratedMessage $_createMessage() =>
      ListFollowRequestsRequest._();
  @$core.override
  ListFollowRequestsRequest createEmptyInstance() =>
      ListFollowRequestsRequest._();
  @$core.pragma('dart2js:noInline')
  static ListFollowRequestsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListFollowRequestsRequest>(
          ListFollowRequestsRequest.$_createMessage);
  static ListFollowRequestsRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.int get pageSize => $_getIZ(0);
  @$pb.TagNumber(1)
  set pageSize($core.int value) => $_setSignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPageSize() => $_has(0);
  @$pb.TagNumber(1)
  void clearPageSize() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get pageToken => $_getSZ(1);
  @$pb.TagNumber(2)
  set pageToken($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPageToken() => $_has(1);
  @$pb.TagNumber(2)
  void clearPageToken() => $_clearField(2);
}

class ListFollowRequestsResponse extends $pb.GeneratedMessage {
  factory ListFollowRequestsResponse({
    $core.Iterable<UserListItem>? requests,
    $core.String? nextPageToken,
  }) {
    final result = ListFollowRequestsResponse._();
    if (requests != null) result.requests.addAll(requests);
    if (nextPageToken != null) result.nextPageToken = nextPageToken;
    return result;
  }

  ListFollowRequestsResponse._();

  factory ListFollowRequestsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListFollowRequestsResponse()..mergeFromBuffer(data, registry);
  factory ListFollowRequestsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListFollowRequestsResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListFollowRequestsResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.graph.v1'),
      createEmptyInstance: ListFollowRequestsResponse.$_createMessage)
    ..pPM<UserListItem>(1, _omitFieldNames ? '' : 'requests',
        subBuilder: UserListItem.$_createMessage)
    ..aOS(2, _omitFieldNames ? '' : 'nextPageToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListFollowRequestsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListFollowRequestsResponse copyWith(
          void Function(ListFollowRequestsResponse) updates) =>
      super.copyWith(
              (message) => updates(message as ListFollowRequestsResponse))
          as ListFollowRequestsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListFollowRequestsResponse() / ListFollowRequestsResponse.new instead')
  static ListFollowRequestsResponse create() => ListFollowRequestsResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      ListFollowRequestsResponse._();
  @$core.override
  ListFollowRequestsResponse createEmptyInstance() =>
      ListFollowRequestsResponse._();
  @$core.pragma('dart2js:noInline')
  static ListFollowRequestsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListFollowRequestsResponse>(
          ListFollowRequestsResponse.$_createMessage);
  static ListFollowRequestsResponse? _defaultInstance;

  /// Newest first; since is when the request was made.
  @$pb.TagNumber(1)
  $pb.PbList<UserListItem> get requests => $_getList(0);

  @$pb.TagNumber(2)
  $core.String get nextPageToken => $_getSZ(1);
  @$pb.TagNumber(2)
  set nextPageToken($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasNextPageToken() => $_has(1);
  @$pb.TagNumber(2)
  void clearNextPageToken() => $_clearField(2);
}

class RespondToFollowRequestRequest extends $pb.GeneratedMessage {
  factory RespondToFollowRequestRequest({
    $core.String? idempotencyKey,
    $core.String? requesterUserId,
    $core.bool? accept,
  }) {
    final result = RespondToFollowRequestRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (requesterUserId != null) result.requesterUserId = requesterUserId;
    if (accept != null) result.accept = accept;
    return result;
  }

  RespondToFollowRequestRequest._();

  factory RespondToFollowRequestRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RespondToFollowRequestRequest()..mergeFromBuffer(data, registry);
  factory RespondToFollowRequestRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RespondToFollowRequestRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RespondToFollowRequestRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.graph.v1'),
      createEmptyInstance: RespondToFollowRequestRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'requesterUserId')
    ..aOB(3, _omitFieldNames ? '' : 'accept')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RespondToFollowRequestRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RespondToFollowRequestRequest copyWith(
          void Function(RespondToFollowRequestRequest) updates) =>
      super.copyWith(
              (message) => updates(message as RespondToFollowRequestRequest))
          as RespondToFollowRequestRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use RespondToFollowRequestRequest() / RespondToFollowRequestRequest.new instead')
  static RespondToFollowRequestRequest create() =>
      RespondToFollowRequestRequest._();
  static $pb.GeneratedMessage $_createMessage() =>
      RespondToFollowRequestRequest._();
  @$core.override
  RespondToFollowRequestRequest createEmptyInstance() =>
      RespondToFollowRequestRequest._();
  @$core.pragma('dart2js:noInline')
  static RespondToFollowRequestRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RespondToFollowRequestRequest>(
          RespondToFollowRequestRequest.$_createMessage);
  static RespondToFollowRequestRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get requesterUserId => $_getSZ(1);
  @$pb.TagNumber(2)
  set requesterUserId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasRequesterUserId() => $_has(1);
  @$pb.TagNumber(2)
  void clearRequesterUserId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.bool get accept => $_getBF(2);
  @$pb.TagNumber(3)
  set accept($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasAccept() => $_has(2);
  @$pb.TagNumber(3)
  void clearAccept() => $_clearField(3);
}

class RespondToFollowRequestResponse extends $pb.GeneratedMessage {
  factory RespondToFollowRequestResponse({
    Relationship? relationship,
  }) {
    final result = RespondToFollowRequestResponse._();
    if (relationship != null) result.relationship = relationship;
    return result;
  }

  RespondToFollowRequestResponse._();

  factory RespondToFollowRequestResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RespondToFollowRequestResponse()..mergeFromBuffer(data, registry);
  factory RespondToFollowRequestResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RespondToFollowRequestResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RespondToFollowRequestResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.graph.v1'),
      createEmptyInstance: RespondToFollowRequestResponse.$_createMessage)
    ..aOM<Relationship>(1, _omitFieldNames ? '' : 'relationship',
        subBuilder: Relationship.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RespondToFollowRequestResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RespondToFollowRequestResponse copyWith(
          void Function(RespondToFollowRequestResponse) updates) =>
      super.copyWith(
              (message) => updates(message as RespondToFollowRequestResponse))
          as RespondToFollowRequestResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use RespondToFollowRequestResponse() / RespondToFollowRequestResponse.new instead')
  static RespondToFollowRequestResponse create() =>
      RespondToFollowRequestResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      RespondToFollowRequestResponse._();
  @$core.override
  RespondToFollowRequestResponse createEmptyInstance() =>
      RespondToFollowRequestResponse._();
  @$core.pragma('dart2js:noInline')
  static RespondToFollowRequestResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RespondToFollowRequestResponse>(
          RespondToFollowRequestResponse.$_createMessage);
  static RespondToFollowRequestResponse? _defaultInstance;

  /// The caller's relationship to the requester after the response, from the caller's graph snapshot, so
  /// the client can offer "Follow back".
  @$pb.TagNumber(1)
  Relationship get relationship => $_getN(0);
  @$pb.TagNumber(1)
  set relationship(Relationship value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasRelationship() => $_has(0);
  @$pb.TagNumber(1)
  void clearRelationship() => $_clearField(1);
  @$pb.TagNumber(1)
  Relationship ensureRelationship() => $_ensure(0);
}

class BlockRequest extends $pb.GeneratedMessage {
  factory BlockRequest({
    $core.String? idempotencyKey,
    $core.String? userId,
  }) {
    final result = BlockRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (userId != null) result.userId = userId;
    return result;
  }

  BlockRequest._();

  factory BlockRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      BlockRequest()..mergeFromBuffer(data, registry);
  factory BlockRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      BlockRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'BlockRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.graph.v1'),
      createEmptyInstance: BlockRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'userId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  BlockRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  BlockRequest copyWith(void Function(BlockRequest) updates) =>
      super.copyWith((message) => updates(message as BlockRequest))
          as BlockRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use BlockRequest() / BlockRequest.new instead')
  static BlockRequest create() => BlockRequest._();
  static $pb.GeneratedMessage $_createMessage() => BlockRequest._();
  @$core.override
  BlockRequest createEmptyInstance() => BlockRequest._();
  @$core.pragma('dart2js:noInline')
  static BlockRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<BlockRequest>(
          BlockRequest.$_createMessage);
  static BlockRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get userId => $_getSZ(1);
  @$pb.TagNumber(2)
  set userId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasUserId() => $_has(1);
  @$pb.TagNumber(2)
  void clearUserId() => $_clearField(2);
}

class BlockResponse extends $pb.GeneratedMessage {
  factory BlockResponse({
    Relationship? relationship,
  }) {
    final result = BlockResponse._();
    if (relationship != null) result.relationship = relationship;
    return result;
  }

  BlockResponse._();

  factory BlockResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      BlockResponse()..mergeFromBuffer(data, registry);
  factory BlockResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      BlockResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'BlockResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.graph.v1'),
      createEmptyInstance: BlockResponse.$_createMessage)
    ..aOM<Relationship>(1, _omitFieldNames ? '' : 'relationship',
        subBuilder: Relationship.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  BlockResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  BlockResponse copyWith(void Function(BlockResponse) updates) =>
      super.copyWith((message) => updates(message as BlockResponse))
          as BlockResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use BlockResponse() / BlockResponse.new instead')
  static BlockResponse create() => BlockResponse._();
  static $pb.GeneratedMessage $_createMessage() => BlockResponse._();
  @$core.override
  BlockResponse createEmptyInstance() => BlockResponse._();
  @$core.pragma('dart2js:noInline')
  static BlockResponse getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<BlockResponse>(
          BlockResponse.$_createMessage);
  static BlockResponse? _defaultInstance;

  @$pb.TagNumber(1)
  Relationship get relationship => $_getN(0);
  @$pb.TagNumber(1)
  set relationship(Relationship value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasRelationship() => $_has(0);
  @$pb.TagNumber(1)
  void clearRelationship() => $_clearField(1);
  @$pb.TagNumber(1)
  Relationship ensureRelationship() => $_ensure(0);
}

class UnblockRequest extends $pb.GeneratedMessage {
  factory UnblockRequest({
    $core.String? idempotencyKey,
    $core.String? userId,
  }) {
    final result = UnblockRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (userId != null) result.userId = userId;
    return result;
  }

  UnblockRequest._();

  factory UnblockRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UnblockRequest()..mergeFromBuffer(data, registry);
  factory UnblockRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UnblockRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'UnblockRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.graph.v1'),
      createEmptyInstance: UnblockRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'userId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UnblockRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UnblockRequest copyWith(void Function(UnblockRequest) updates) =>
      super.copyWith((message) => updates(message as UnblockRequest))
          as UnblockRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use UnblockRequest() / UnblockRequest.new instead')
  static UnblockRequest create() => UnblockRequest._();
  static $pb.GeneratedMessage $_createMessage() => UnblockRequest._();
  @$core.override
  UnblockRequest createEmptyInstance() => UnblockRequest._();
  @$core.pragma('dart2js:noInline')
  static UnblockRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<UnblockRequest>(
          UnblockRequest.$_createMessage);
  static UnblockRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get userId => $_getSZ(1);
  @$pb.TagNumber(2)
  set userId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasUserId() => $_has(1);
  @$pb.TagNumber(2)
  void clearUserId() => $_clearField(2);
}

class UnblockResponse extends $pb.GeneratedMessage {
  factory UnblockResponse({
    Relationship? relationship,
  }) {
    final result = UnblockResponse._();
    if (relationship != null) result.relationship = relationship;
    return result;
  }

  UnblockResponse._();

  factory UnblockResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UnblockResponse()..mergeFromBuffer(data, registry);
  factory UnblockResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UnblockResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'UnblockResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.graph.v1'),
      createEmptyInstance: UnblockResponse.$_createMessage)
    ..aOM<Relationship>(1, _omitFieldNames ? '' : 'relationship',
        subBuilder: Relationship.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UnblockResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UnblockResponse copyWith(void Function(UnblockResponse) updates) =>
      super.copyWith((message) => updates(message as UnblockResponse))
          as UnblockResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use UnblockResponse() / UnblockResponse.new instead')
  static UnblockResponse create() => UnblockResponse._();
  static $pb.GeneratedMessage $_createMessage() => UnblockResponse._();
  @$core.override
  UnblockResponse createEmptyInstance() => UnblockResponse._();
  @$core.pragma('dart2js:noInline')
  static UnblockResponse getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<UnblockResponse>(
          UnblockResponse.$_createMessage);
  static UnblockResponse? _defaultInstance;

  @$pb.TagNumber(1)
  Relationship get relationship => $_getN(0);
  @$pb.TagNumber(1)
  set relationship(Relationship value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasRelationship() => $_has(0);
  @$pb.TagNumber(1)
  void clearRelationship() => $_clearField(1);
  @$pb.TagNumber(1)
  Relationship ensureRelationship() => $_ensure(0);
}

class MuteRequest extends $pb.GeneratedMessage {
  factory MuteRequest({
    $core.String? idempotencyKey,
    $core.String? userId,
  }) {
    final result = MuteRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (userId != null) result.userId = userId;
    return result;
  }

  MuteRequest._();

  factory MuteRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MuteRequest()..mergeFromBuffer(data, registry);
  factory MuteRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MuteRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MuteRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.graph.v1'),
      createEmptyInstance: MuteRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'userId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MuteRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MuteRequest copyWith(void Function(MuteRequest) updates) =>
      super.copyWith((message) => updates(message as MuteRequest))
          as MuteRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use MuteRequest() / MuteRequest.new instead')
  static MuteRequest create() => MuteRequest._();
  static $pb.GeneratedMessage $_createMessage() => MuteRequest._();
  @$core.override
  MuteRequest createEmptyInstance() => MuteRequest._();
  @$core.pragma('dart2js:noInline')
  static MuteRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<MuteRequest>(
          MuteRequest.$_createMessage);
  static MuteRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get userId => $_getSZ(1);
  @$pb.TagNumber(2)
  set userId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasUserId() => $_has(1);
  @$pb.TagNumber(2)
  void clearUserId() => $_clearField(2);
}

class MuteResponse extends $pb.GeneratedMessage {
  factory MuteResponse({
    Relationship? relationship,
  }) {
    final result = MuteResponse._();
    if (relationship != null) result.relationship = relationship;
    return result;
  }

  MuteResponse._();

  factory MuteResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MuteResponse()..mergeFromBuffer(data, registry);
  factory MuteResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MuteResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MuteResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.graph.v1'),
      createEmptyInstance: MuteResponse.$_createMessage)
    ..aOM<Relationship>(1, _omitFieldNames ? '' : 'relationship',
        subBuilder: Relationship.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MuteResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MuteResponse copyWith(void Function(MuteResponse) updates) =>
      super.copyWith((message) => updates(message as MuteResponse))
          as MuteResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use MuteResponse() / MuteResponse.new instead')
  static MuteResponse create() => MuteResponse._();
  static $pb.GeneratedMessage $_createMessage() => MuteResponse._();
  @$core.override
  MuteResponse createEmptyInstance() => MuteResponse._();
  @$core.pragma('dart2js:noInline')
  static MuteResponse getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<MuteResponse>(
          MuteResponse.$_createMessage);
  static MuteResponse? _defaultInstance;

  @$pb.TagNumber(1)
  Relationship get relationship => $_getN(0);
  @$pb.TagNumber(1)
  set relationship(Relationship value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasRelationship() => $_has(0);
  @$pb.TagNumber(1)
  void clearRelationship() => $_clearField(1);
  @$pb.TagNumber(1)
  Relationship ensureRelationship() => $_ensure(0);
}

class UnmuteRequest extends $pb.GeneratedMessage {
  factory UnmuteRequest({
    $core.String? idempotencyKey,
    $core.String? userId,
  }) {
    final result = UnmuteRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (userId != null) result.userId = userId;
    return result;
  }

  UnmuteRequest._();

  factory UnmuteRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UnmuteRequest()..mergeFromBuffer(data, registry);
  factory UnmuteRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UnmuteRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'UnmuteRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.graph.v1'),
      createEmptyInstance: UnmuteRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'userId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UnmuteRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UnmuteRequest copyWith(void Function(UnmuteRequest) updates) =>
      super.copyWith((message) => updates(message as UnmuteRequest))
          as UnmuteRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use UnmuteRequest() / UnmuteRequest.new instead')
  static UnmuteRequest create() => UnmuteRequest._();
  static $pb.GeneratedMessage $_createMessage() => UnmuteRequest._();
  @$core.override
  UnmuteRequest createEmptyInstance() => UnmuteRequest._();
  @$core.pragma('dart2js:noInline')
  static UnmuteRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<UnmuteRequest>(
          UnmuteRequest.$_createMessage);
  static UnmuteRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get userId => $_getSZ(1);
  @$pb.TagNumber(2)
  set userId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasUserId() => $_has(1);
  @$pb.TagNumber(2)
  void clearUserId() => $_clearField(2);
}

class UnmuteResponse extends $pb.GeneratedMessage {
  factory UnmuteResponse({
    Relationship? relationship,
  }) {
    final result = UnmuteResponse._();
    if (relationship != null) result.relationship = relationship;
    return result;
  }

  UnmuteResponse._();

  factory UnmuteResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UnmuteResponse()..mergeFromBuffer(data, registry);
  factory UnmuteResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UnmuteResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'UnmuteResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.graph.v1'),
      createEmptyInstance: UnmuteResponse.$_createMessage)
    ..aOM<Relationship>(1, _omitFieldNames ? '' : 'relationship',
        subBuilder: Relationship.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UnmuteResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UnmuteResponse copyWith(void Function(UnmuteResponse) updates) =>
      super.copyWith((message) => updates(message as UnmuteResponse))
          as UnmuteResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use UnmuteResponse() / UnmuteResponse.new instead')
  static UnmuteResponse create() => UnmuteResponse._();
  static $pb.GeneratedMessage $_createMessage() => UnmuteResponse._();
  @$core.override
  UnmuteResponse createEmptyInstance() => UnmuteResponse._();
  @$core.pragma('dart2js:noInline')
  static UnmuteResponse getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<UnmuteResponse>(
          UnmuteResponse.$_createMessage);
  static UnmuteResponse? _defaultInstance;

  @$pb.TagNumber(1)
  Relationship get relationship => $_getN(0);
  @$pb.TagNumber(1)
  set relationship(Relationship value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasRelationship() => $_has(0);
  @$pb.TagNumber(1)
  void clearRelationship() => $_clearField(1);
  @$pb.TagNumber(1)
  Relationship ensureRelationship() => $_ensure(0);
}

class GetRelationshipsRequest extends $pb.GeneratedMessage {
  factory GetRelationshipsRequest({
    $core.Iterable<$core.String>? userIds,
  }) {
    final result = GetRelationshipsRequest._();
    if (userIds != null) result.userIds.addAll(userIds);
    return result;
  }

  GetRelationshipsRequest._();

  factory GetRelationshipsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetRelationshipsRequest()..mergeFromBuffer(data, registry);
  factory GetRelationshipsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetRelationshipsRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetRelationshipsRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.graph.v1'),
      createEmptyInstance: GetRelationshipsRequest.$_createMessage)
    ..pPS(1, _omitFieldNames ? '' : 'userIds')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetRelationshipsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetRelationshipsRequest copyWith(
          void Function(GetRelationshipsRequest) updates) =>
      super.copyWith((message) => updates(message as GetRelationshipsRequest))
          as GetRelationshipsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GetRelationshipsRequest() / GetRelationshipsRequest.new instead')
  static GetRelationshipsRequest create() => GetRelationshipsRequest._();
  static $pb.GeneratedMessage $_createMessage() => GetRelationshipsRequest._();
  @$core.override
  GetRelationshipsRequest createEmptyInstance() => GetRelationshipsRequest._();
  @$core.pragma('dart2js:noInline')
  static GetRelationshipsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetRelationshipsRequest>(
          GetRelationshipsRequest.$_createMessage);
  static GetRelationshipsRequest? _defaultInstance;

  /// 1-50 user ids.
  @$pb.TagNumber(1)
  $pb.PbList<$core.String> get userIds => $_getList(0);
}

class GetRelationshipsResponse extends $pb.GeneratedMessage {
  factory GetRelationshipsResponse({
    $core.Iterable<Relationship>? relationships,
  }) {
    final result = GetRelationshipsResponse._();
    if (relationships != null) result.relationships.addAll(relationships);
    return result;
  }

  GetRelationshipsResponse._();

  factory GetRelationshipsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetRelationshipsResponse()..mergeFromBuffer(data, registry);
  factory GetRelationshipsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetRelationshipsResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetRelationshipsResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.graph.v1'),
      createEmptyInstance: GetRelationshipsResponse.$_createMessage)
    ..pPM<Relationship>(1, _omitFieldNames ? '' : 'relationships',
        subBuilder: Relationship.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetRelationshipsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetRelationshipsResponse copyWith(
          void Function(GetRelationshipsResponse) updates) =>
      super.copyWith((message) => updates(message as GetRelationshipsResponse))
          as GetRelationshipsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GetRelationshipsResponse() / GetRelationshipsResponse.new instead')
  static GetRelationshipsResponse create() => GetRelationshipsResponse._();
  static $pb.GeneratedMessage $_createMessage() => GetRelationshipsResponse._();
  @$core.override
  GetRelationshipsResponse createEmptyInstance() =>
      GetRelationshipsResponse._();
  @$core.pragma('dart2js:noInline')
  static GetRelationshipsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetRelationshipsResponse>(
          GetRelationshipsResponse.$_createMessage);
  static GetRelationshipsResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<Relationship> get relationships => $_getList(0);
}

class GetProfileRelationshipRequest extends $pb.GeneratedMessage {
  factory GetProfileRelationshipRequest({
    $core.String? userId,
  }) {
    final result = GetProfileRelationshipRequest._();
    if (userId != null) result.userId = userId;
    return result;
  }

  GetProfileRelationshipRequest._();

  factory GetProfileRelationshipRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetProfileRelationshipRequest()..mergeFromBuffer(data, registry);
  factory GetProfileRelationshipRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetProfileRelationshipRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetProfileRelationshipRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.graph.v1'),
      createEmptyInstance: GetProfileRelationshipRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'userId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetProfileRelationshipRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetProfileRelationshipRequest copyWith(
          void Function(GetProfileRelationshipRequest) updates) =>
      super.copyWith(
              (message) => updates(message as GetProfileRelationshipRequest))
          as GetProfileRelationshipRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GetProfileRelationshipRequest() / GetProfileRelationshipRequest.new instead')
  static GetProfileRelationshipRequest create() =>
      GetProfileRelationshipRequest._();
  static $pb.GeneratedMessage $_createMessage() =>
      GetProfileRelationshipRequest._();
  @$core.override
  GetProfileRelationshipRequest createEmptyInstance() =>
      GetProfileRelationshipRequest._();
  @$core.pragma('dart2js:noInline')
  static GetProfileRelationshipRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetProfileRelationshipRequest>(
          GetProfileRelationshipRequest.$_createMessage);
  static GetProfileRelationshipRequest? _defaultInstance;

  /// The profile's owner. [A-Za-z0-9-]{1,128}.
  @$pb.TagNumber(1)
  $core.String get userId => $_getSZ(0);
  @$pb.TagNumber(1)
  set userId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasUserId() => $_has(0);
  @$pb.TagNumber(1)
  void clearUserId() => $_clearField(1);
}

class GetProfileRelationshipResponse extends $pb.GeneratedMessage {
  factory GetProfileRelationshipResponse({
    Relationship? relationship,
    $core.bool? followedBy,
  }) {
    final result = GetProfileRelationshipResponse._();
    if (relationship != null) result.relationship = relationship;
    if (followedBy != null) result.followedBy = followedBy;
    return result;
  }

  GetProfileRelationshipResponse._();

  factory GetProfileRelationshipResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetProfileRelationshipResponse()..mergeFromBuffer(data, registry);
  factory GetProfileRelationshipResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetProfileRelationshipResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetProfileRelationshipResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.graph.v1'),
      createEmptyInstance: GetProfileRelationshipResponse.$_createMessage)
    ..aOM<Relationship>(1, _omitFieldNames ? '' : 'relationship',
        subBuilder: Relationship.$_createMessage)
    ..aOB(2, _omitFieldNames ? '' : 'followedBy')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetProfileRelationshipResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetProfileRelationshipResponse copyWith(
          void Function(GetProfileRelationshipResponse) updates) =>
      super.copyWith(
              (message) => updates(message as GetProfileRelationshipResponse))
          as GetProfileRelationshipResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GetProfileRelationshipResponse() / GetProfileRelationshipResponse.new instead')
  static GetProfileRelationshipResponse create() =>
      GetProfileRelationshipResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      GetProfileRelationshipResponse._();
  @$core.override
  GetProfileRelationshipResponse createEmptyInstance() =>
      GetProfileRelationshipResponse._();
  @$core.pragma('dart2js:noInline')
  static GetProfileRelationshipResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetProfileRelationshipResponse>(
          GetProfileRelationshipResponse.$_createMessage);
  static GetProfileRelationshipResponse? _defaultInstance;

  /// The caller's relationship to user_id, as GetRelationships reports it.
  @$pb.TagNumber(1)
  Relationship get relationship => $_getN(0);
  @$pb.TagNumber(1)
  set relationship(Relationship value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasRelationship() => $_has(0);
  @$pb.TagNumber(1)
  void clearRelationship() => $_clearField(1);
  @$pb.TagNumber(1)
  Relationship ensureRelationship() => $_ensure(0);

  /// True when user_id follows the caller ("Follows you"). Up to 60 s stale on other instances.
  @$pb.TagNumber(2)
  $core.bool get followedBy => $_getBF(1);
  @$pb.TagNumber(2)
  set followedBy($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasFollowedBy() => $_has(1);
  @$pb.TagNumber(2)
  void clearFollowedBy() => $_clearField(2);
}

class ListSuggestedUsersRequest extends $pb.GeneratedMessage {
  factory ListSuggestedUsersRequest({
    $core.int? maxResults,
  }) {
    final result = ListSuggestedUsersRequest._();
    if (maxResults != null) result.maxResults = maxResults;
    return result;
  }

  ListSuggestedUsersRequest._();

  factory ListSuggestedUsersRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListSuggestedUsersRequest()..mergeFromBuffer(data, registry);
  factory ListSuggestedUsersRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListSuggestedUsersRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListSuggestedUsersRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.graph.v1'),
      createEmptyInstance: ListSuggestedUsersRequest.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'maxResults')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListSuggestedUsersRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListSuggestedUsersRequest copyWith(
          void Function(ListSuggestedUsersRequest) updates) =>
      super.copyWith((message) => updates(message as ListSuggestedUsersRequest))
          as ListSuggestedUsersRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListSuggestedUsersRequest() / ListSuggestedUsersRequest.new instead')
  static ListSuggestedUsersRequest create() => ListSuggestedUsersRequest._();
  static $pb.GeneratedMessage $_createMessage() =>
      ListSuggestedUsersRequest._();
  @$core.override
  ListSuggestedUsersRequest createEmptyInstance() =>
      ListSuggestedUsersRequest._();
  @$core.pragma('dart2js:noInline')
  static ListSuggestedUsersRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListSuggestedUsersRequest>(
          ListSuggestedUsersRequest.$_createMessage);
  static ListSuggestedUsersRequest? _defaultInstance;

  /// 0 => 5; clamped to 1..5.
  @$pb.TagNumber(1)
  $core.int get maxResults => $_getIZ(0);
  @$pb.TagNumber(1)
  set maxResults($core.int value) => $_setSignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasMaxResults() => $_has(0);
  @$pb.TagNumber(1)
  void clearMaxResults() => $_clearField(1);
}

class ListSuggestedUsersResponse extends $pb.GeneratedMessage {
  factory ListSuggestedUsersResponse({
    $core.Iterable<UserListItem>? users,
  }) {
    final result = ListSuggestedUsersResponse._();
    if (users != null) result.users.addAll(users);
    return result;
  }

  ListSuggestedUsersResponse._();

  factory ListSuggestedUsersResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListSuggestedUsersResponse()..mergeFromBuffer(data, registry);
  factory ListSuggestedUsersResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListSuggestedUsersResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListSuggestedUsersResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.graph.v1'),
      createEmptyInstance: ListSuggestedUsersResponse.$_createMessage)
    ..pPM<UserListItem>(1, _omitFieldNames ? '' : 'users',
        subBuilder: UserListItem.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListSuggestedUsersResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListSuggestedUsersResponse copyWith(
          void Function(ListSuggestedUsersResponse) updates) =>
      super.copyWith(
              (message) => updates(message as ListSuggestedUsersResponse))
          as ListSuggestedUsersResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListSuggestedUsersResponse() / ListSuggestedUsersResponse.new instead')
  static ListSuggestedUsersResponse create() => ListSuggestedUsersResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      ListSuggestedUsersResponse._();
  @$core.override
  ListSuggestedUsersResponse createEmptyInstance() =>
      ListSuggestedUsersResponse._();
  @$core.pragma('dart2js:noInline')
  static ListSuggestedUsersResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListSuggestedUsersResponse>(
          ListSuggestedUsersResponse.$_createMessage);
  static ListSuggestedUsersResponse? _defaultInstance;

  /// Best first. Each row has user and relationship; since is unset. May be empty.
  @$pb.TagNumber(1)
  $pb.PbList<UserListItem> get users => $_getList(0);
}

class ListFollowersRequest extends $pb.GeneratedMessage {
  factory ListFollowersRequest({
    $core.String? userId,
    $core.int? pageSize,
    $core.String? pageToken,
  }) {
    final result = ListFollowersRequest._();
    if (userId != null) result.userId = userId;
    if (pageSize != null) result.pageSize = pageSize;
    if (pageToken != null) result.pageToken = pageToken;
    return result;
  }

  ListFollowersRequest._();

  factory ListFollowersRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListFollowersRequest()..mergeFromBuffer(data, registry);
  factory ListFollowersRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListFollowersRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListFollowersRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.graph.v1'),
      createEmptyInstance: ListFollowersRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'userId')
    ..aI(2, _omitFieldNames ? '' : 'pageSize')
    ..aOS(3, _omitFieldNames ? '' : 'pageToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListFollowersRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListFollowersRequest copyWith(void Function(ListFollowersRequest) updates) =>
      super.copyWith((message) => updates(message as ListFollowersRequest))
          as ListFollowersRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListFollowersRequest() / ListFollowersRequest.new instead')
  static ListFollowersRequest create() => ListFollowersRequest._();
  static $pb.GeneratedMessage $_createMessage() => ListFollowersRequest._();
  @$core.override
  ListFollowersRequest createEmptyInstance() => ListFollowersRequest._();
  @$core.pragma('dart2js:noInline')
  static ListFollowersRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListFollowersRequest>(
          ListFollowersRequest.$_createMessage);
  static ListFollowersRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get userId => $_getSZ(0);
  @$pb.TagNumber(1)
  set userId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasUserId() => $_has(0);
  @$pb.TagNumber(1)
  void clearUserId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.int get pageSize => $_getIZ(1);
  @$pb.TagNumber(2)
  set pageSize($core.int value) => $_setSignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPageSize() => $_has(1);
  @$pb.TagNumber(2)
  void clearPageSize() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get pageToken => $_getSZ(2);
  @$pb.TagNumber(3)
  set pageToken($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasPageToken() => $_has(2);
  @$pb.TagNumber(3)
  void clearPageToken() => $_clearField(3);
}

class ListFollowersResponse extends $pb.GeneratedMessage {
  factory ListFollowersResponse({
    $core.Iterable<UserListItem>? users,
    $core.String? nextPageToken,
  }) {
    final result = ListFollowersResponse._();
    if (users != null) result.users.addAll(users);
    if (nextPageToken != null) result.nextPageToken = nextPageToken;
    return result;
  }

  ListFollowersResponse._();

  factory ListFollowersResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListFollowersResponse()..mergeFromBuffer(data, registry);
  factory ListFollowersResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListFollowersResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListFollowersResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.graph.v1'),
      createEmptyInstance: ListFollowersResponse.$_createMessage)
    ..pPM<UserListItem>(1, _omitFieldNames ? '' : 'users',
        subBuilder: UserListItem.$_createMessage)
    ..aOS(2, _omitFieldNames ? '' : 'nextPageToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListFollowersResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListFollowersResponse copyWith(
          void Function(ListFollowersResponse) updates) =>
      super.copyWith((message) => updates(message as ListFollowersResponse))
          as ListFollowersResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListFollowersResponse() / ListFollowersResponse.new instead')
  static ListFollowersResponse create() => ListFollowersResponse._();
  static $pb.GeneratedMessage $_createMessage() => ListFollowersResponse._();
  @$core.override
  ListFollowersResponse createEmptyInstance() => ListFollowersResponse._();
  @$core.pragma('dart2js:noInline')
  static ListFollowersResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListFollowersResponse>(
          ListFollowersResponse.$_createMessage);
  static ListFollowersResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<UserListItem> get users => $_getList(0);

  @$pb.TagNumber(2)
  $core.String get nextPageToken => $_getSZ(1);
  @$pb.TagNumber(2)
  set nextPageToken($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasNextPageToken() => $_has(1);
  @$pb.TagNumber(2)
  void clearNextPageToken() => $_clearField(2);
}

class ListFollowingRequest extends $pb.GeneratedMessage {
  factory ListFollowingRequest({
    $core.String? userId,
    $core.int? pageSize,
    $core.String? pageToken,
  }) {
    final result = ListFollowingRequest._();
    if (userId != null) result.userId = userId;
    if (pageSize != null) result.pageSize = pageSize;
    if (pageToken != null) result.pageToken = pageToken;
    return result;
  }

  ListFollowingRequest._();

  factory ListFollowingRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListFollowingRequest()..mergeFromBuffer(data, registry);
  factory ListFollowingRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListFollowingRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListFollowingRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.graph.v1'),
      createEmptyInstance: ListFollowingRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'userId')
    ..aI(2, _omitFieldNames ? '' : 'pageSize')
    ..aOS(3, _omitFieldNames ? '' : 'pageToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListFollowingRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListFollowingRequest copyWith(void Function(ListFollowingRequest) updates) =>
      super.copyWith((message) => updates(message as ListFollowingRequest))
          as ListFollowingRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListFollowingRequest() / ListFollowingRequest.new instead')
  static ListFollowingRequest create() => ListFollowingRequest._();
  static $pb.GeneratedMessage $_createMessage() => ListFollowingRequest._();
  @$core.override
  ListFollowingRequest createEmptyInstance() => ListFollowingRequest._();
  @$core.pragma('dart2js:noInline')
  static ListFollowingRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListFollowingRequest>(
          ListFollowingRequest.$_createMessage);
  static ListFollowingRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get userId => $_getSZ(0);
  @$pb.TagNumber(1)
  set userId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasUserId() => $_has(0);
  @$pb.TagNumber(1)
  void clearUserId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.int get pageSize => $_getIZ(1);
  @$pb.TagNumber(2)
  set pageSize($core.int value) => $_setSignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPageSize() => $_has(1);
  @$pb.TagNumber(2)
  void clearPageSize() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get pageToken => $_getSZ(2);
  @$pb.TagNumber(3)
  set pageToken($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasPageToken() => $_has(2);
  @$pb.TagNumber(3)
  void clearPageToken() => $_clearField(3);
}

class ListFollowingResponse extends $pb.GeneratedMessage {
  factory ListFollowingResponse({
    $core.Iterable<UserListItem>? users,
    $core.String? nextPageToken,
  }) {
    final result = ListFollowingResponse._();
    if (users != null) result.users.addAll(users);
    if (nextPageToken != null) result.nextPageToken = nextPageToken;
    return result;
  }

  ListFollowingResponse._();

  factory ListFollowingResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListFollowingResponse()..mergeFromBuffer(data, registry);
  factory ListFollowingResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListFollowingResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListFollowingResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.graph.v1'),
      createEmptyInstance: ListFollowingResponse.$_createMessage)
    ..pPM<UserListItem>(1, _omitFieldNames ? '' : 'users',
        subBuilder: UserListItem.$_createMessage)
    ..aOS(2, _omitFieldNames ? '' : 'nextPageToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListFollowingResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListFollowingResponse copyWith(
          void Function(ListFollowingResponse) updates) =>
      super.copyWith((message) => updates(message as ListFollowingResponse))
          as ListFollowingResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListFollowingResponse() / ListFollowingResponse.new instead')
  static ListFollowingResponse create() => ListFollowingResponse._();
  static $pb.GeneratedMessage $_createMessage() => ListFollowingResponse._();
  @$core.override
  ListFollowingResponse createEmptyInstance() => ListFollowingResponse._();
  @$core.pragma('dart2js:noInline')
  static ListFollowingResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListFollowingResponse>(
          ListFollowingResponse.$_createMessage);
  static ListFollowingResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<UserListItem> get users => $_getList(0);

  @$pb.TagNumber(2)
  $core.String get nextPageToken => $_getSZ(1);
  @$pb.TagNumber(2)
  set nextPageToken($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasNextPageToken() => $_has(1);
  @$pb.TagNumber(2)
  void clearNextPageToken() => $_clearField(2);
}

class ListMutualsRequest extends $pb.GeneratedMessage {
  factory ListMutualsRequest({
    $core.String? userId,
    $core.int? pageSize,
    $core.String? pageToken,
  }) {
    final result = ListMutualsRequest._();
    if (userId != null) result.userId = userId;
    if (pageSize != null) result.pageSize = pageSize;
    if (pageToken != null) result.pageToken = pageToken;
    return result;
  }

  ListMutualsRequest._();

  factory ListMutualsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListMutualsRequest()..mergeFromBuffer(data, registry);
  factory ListMutualsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListMutualsRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListMutualsRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.graph.v1'),
      createEmptyInstance: ListMutualsRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'userId')
    ..aI(2, _omitFieldNames ? '' : 'pageSize')
    ..aOS(3, _omitFieldNames ? '' : 'pageToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListMutualsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListMutualsRequest copyWith(void Function(ListMutualsRequest) updates) =>
      super.copyWith((message) => updates(message as ListMutualsRequest))
          as ListMutualsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ListMutualsRequest() / ListMutualsRequest.new instead')
  static ListMutualsRequest create() => ListMutualsRequest._();
  static $pb.GeneratedMessage $_createMessage() => ListMutualsRequest._();
  @$core.override
  ListMutualsRequest createEmptyInstance() => ListMutualsRequest._();
  @$core.pragma('dart2js:noInline')
  static ListMutualsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListMutualsRequest>(
          ListMutualsRequest.$_createMessage);
  static ListMutualsRequest? _defaultInstance;

  /// [A-Za-z0-9-]{1,128}; the caller's own id lists the caller's mutual follows.
  @$pb.TagNumber(1)
  $core.String get userId => $_getSZ(0);
  @$pb.TagNumber(1)
  set userId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasUserId() => $_has(0);
  @$pb.TagNumber(1)
  void clearUserId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.int get pageSize => $_getIZ(1);
  @$pb.TagNumber(2)
  set pageSize($core.int value) => $_setSignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPageSize() => $_has(1);
  @$pb.TagNumber(2)
  void clearPageSize() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get pageToken => $_getSZ(2);
  @$pb.TagNumber(3)
  set pageToken($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasPageToken() => $_has(2);
  @$pb.TagNumber(3)
  void clearPageToken() => $_clearField(3);
}

class ListMutualsResponse extends $pb.GeneratedMessage {
  factory ListMutualsResponse({
    $core.Iterable<UserListItem>? users,
    $core.String? nextPageToken,
  }) {
    final result = ListMutualsResponse._();
    if (users != null) result.users.addAll(users);
    if (nextPageToken != null) result.nextPageToken = nextPageToken;
    return result;
  }

  ListMutualsResponse._();

  factory ListMutualsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListMutualsResponse()..mergeFromBuffer(data, registry);
  factory ListMutualsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListMutualsResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListMutualsResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.graph.v1'),
      createEmptyInstance: ListMutualsResponse.$_createMessage)
    ..pPM<UserListItem>(1, _omitFieldNames ? '' : 'users',
        subBuilder: UserListItem.$_createMessage)
    ..aOS(2, _omitFieldNames ? '' : 'nextPageToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListMutualsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListMutualsResponse copyWith(void Function(ListMutualsResponse) updates) =>
      super.copyWith((message) => updates(message as ListMutualsResponse))
          as ListMutualsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use ListMutualsResponse() / ListMutualsResponse.new instead')
  static ListMutualsResponse create() => ListMutualsResponse._();
  static $pb.GeneratedMessage $_createMessage() => ListMutualsResponse._();
  @$core.override
  ListMutualsResponse createEmptyInstance() => ListMutualsResponse._();
  @$core.pragma('dart2js:noInline')
  static ListMutualsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListMutualsResponse>(
          ListMutualsResponse.$_createMessage);
  static ListMutualsResponse? _defaultInstance;

  /// since is when the row's user followed user_id.
  @$pb.TagNumber(1)
  $pb.PbList<UserListItem> get users => $_getList(0);

  @$pb.TagNumber(2)
  $core.String get nextPageToken => $_getSZ(1);
  @$pb.TagNumber(2)
  set nextPageToken($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasNextPageToken() => $_has(1);
  @$pb.TagNumber(2)
  void clearNextPageToken() => $_clearField(2);
}

class ListBlockedUsersRequest extends $pb.GeneratedMessage {
  factory ListBlockedUsersRequest({
    $core.int? pageSize,
    $core.String? pageToken,
  }) {
    final result = ListBlockedUsersRequest._();
    if (pageSize != null) result.pageSize = pageSize;
    if (pageToken != null) result.pageToken = pageToken;
    return result;
  }

  ListBlockedUsersRequest._();

  factory ListBlockedUsersRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListBlockedUsersRequest()..mergeFromBuffer(data, registry);
  factory ListBlockedUsersRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListBlockedUsersRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListBlockedUsersRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.graph.v1'),
      createEmptyInstance: ListBlockedUsersRequest.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'pageSize')
    ..aOS(2, _omitFieldNames ? '' : 'pageToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListBlockedUsersRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListBlockedUsersRequest copyWith(
          void Function(ListBlockedUsersRequest) updates) =>
      super.copyWith((message) => updates(message as ListBlockedUsersRequest))
          as ListBlockedUsersRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListBlockedUsersRequest() / ListBlockedUsersRequest.new instead')
  static ListBlockedUsersRequest create() => ListBlockedUsersRequest._();
  static $pb.GeneratedMessage $_createMessage() => ListBlockedUsersRequest._();
  @$core.override
  ListBlockedUsersRequest createEmptyInstance() => ListBlockedUsersRequest._();
  @$core.pragma('dart2js:noInline')
  static ListBlockedUsersRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListBlockedUsersRequest>(
          ListBlockedUsersRequest.$_createMessage);
  static ListBlockedUsersRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.int get pageSize => $_getIZ(0);
  @$pb.TagNumber(1)
  set pageSize($core.int value) => $_setSignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPageSize() => $_has(0);
  @$pb.TagNumber(1)
  void clearPageSize() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get pageToken => $_getSZ(1);
  @$pb.TagNumber(2)
  set pageToken($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPageToken() => $_has(1);
  @$pb.TagNumber(2)
  void clearPageToken() => $_clearField(2);
}

class ListBlockedUsersResponse extends $pb.GeneratedMessage {
  factory ListBlockedUsersResponse({
    $core.Iterable<UserListItem>? users,
    $core.String? nextPageToken,
  }) {
    final result = ListBlockedUsersResponse._();
    if (users != null) result.users.addAll(users);
    if (nextPageToken != null) result.nextPageToken = nextPageToken;
    return result;
  }

  ListBlockedUsersResponse._();

  factory ListBlockedUsersResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListBlockedUsersResponse()..mergeFromBuffer(data, registry);
  factory ListBlockedUsersResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListBlockedUsersResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListBlockedUsersResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.graph.v1'),
      createEmptyInstance: ListBlockedUsersResponse.$_createMessage)
    ..pPM<UserListItem>(1, _omitFieldNames ? '' : 'users',
        subBuilder: UserListItem.$_createMessage)
    ..aOS(2, _omitFieldNames ? '' : 'nextPageToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListBlockedUsersResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListBlockedUsersResponse copyWith(
          void Function(ListBlockedUsersResponse) updates) =>
      super.copyWith((message) => updates(message as ListBlockedUsersResponse))
          as ListBlockedUsersResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListBlockedUsersResponse() / ListBlockedUsersResponse.new instead')
  static ListBlockedUsersResponse create() => ListBlockedUsersResponse._();
  static $pb.GeneratedMessage $_createMessage() => ListBlockedUsersResponse._();
  @$core.override
  ListBlockedUsersResponse createEmptyInstance() =>
      ListBlockedUsersResponse._();
  @$core.pragma('dart2js:noInline')
  static ListBlockedUsersResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListBlockedUsersResponse>(
          ListBlockedUsersResponse.$_createMessage);
  static ListBlockedUsersResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<UserListItem> get users => $_getList(0);

  @$pb.TagNumber(2)
  $core.String get nextPageToken => $_getSZ(1);
  @$pb.TagNumber(2)
  set nextPageToken($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasNextPageToken() => $_has(1);
  @$pb.TagNumber(2)
  void clearNextPageToken() => $_clearField(2);
}

class ListMutedUsersRequest extends $pb.GeneratedMessage {
  factory ListMutedUsersRequest({
    $core.int? pageSize,
    $core.String? pageToken,
  }) {
    final result = ListMutedUsersRequest._();
    if (pageSize != null) result.pageSize = pageSize;
    if (pageToken != null) result.pageToken = pageToken;
    return result;
  }

  ListMutedUsersRequest._();

  factory ListMutedUsersRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListMutedUsersRequest()..mergeFromBuffer(data, registry);
  factory ListMutedUsersRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListMutedUsersRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListMutedUsersRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.graph.v1'),
      createEmptyInstance: ListMutedUsersRequest.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'pageSize')
    ..aOS(2, _omitFieldNames ? '' : 'pageToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListMutedUsersRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListMutedUsersRequest copyWith(
          void Function(ListMutedUsersRequest) updates) =>
      super.copyWith((message) => updates(message as ListMutedUsersRequest))
          as ListMutedUsersRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListMutedUsersRequest() / ListMutedUsersRequest.new instead')
  static ListMutedUsersRequest create() => ListMutedUsersRequest._();
  static $pb.GeneratedMessage $_createMessage() => ListMutedUsersRequest._();
  @$core.override
  ListMutedUsersRequest createEmptyInstance() => ListMutedUsersRequest._();
  @$core.pragma('dart2js:noInline')
  static ListMutedUsersRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListMutedUsersRequest>(
          ListMutedUsersRequest.$_createMessage);
  static ListMutedUsersRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.int get pageSize => $_getIZ(0);
  @$pb.TagNumber(1)
  set pageSize($core.int value) => $_setSignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPageSize() => $_has(0);
  @$pb.TagNumber(1)
  void clearPageSize() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get pageToken => $_getSZ(1);
  @$pb.TagNumber(2)
  set pageToken($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPageToken() => $_has(1);
  @$pb.TagNumber(2)
  void clearPageToken() => $_clearField(2);
}

class ListMutedUsersResponse extends $pb.GeneratedMessage {
  factory ListMutedUsersResponse({
    $core.Iterable<UserListItem>? users,
    $core.String? nextPageToken,
  }) {
    final result = ListMutedUsersResponse._();
    if (users != null) result.users.addAll(users);
    if (nextPageToken != null) result.nextPageToken = nextPageToken;
    return result;
  }

  ListMutedUsersResponse._();

  factory ListMutedUsersResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListMutedUsersResponse()..mergeFromBuffer(data, registry);
  factory ListMutedUsersResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListMutedUsersResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListMutedUsersResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.graph.v1'),
      createEmptyInstance: ListMutedUsersResponse.$_createMessage)
    ..pPM<UserListItem>(1, _omitFieldNames ? '' : 'users',
        subBuilder: UserListItem.$_createMessage)
    ..aOS(2, _omitFieldNames ? '' : 'nextPageToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListMutedUsersResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListMutedUsersResponse copyWith(
          void Function(ListMutedUsersResponse) updates) =>
      super.copyWith((message) => updates(message as ListMutedUsersResponse))
          as ListMutedUsersResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListMutedUsersResponse() / ListMutedUsersResponse.new instead')
  static ListMutedUsersResponse create() => ListMutedUsersResponse._();
  static $pb.GeneratedMessage $_createMessage() => ListMutedUsersResponse._();
  @$core.override
  ListMutedUsersResponse createEmptyInstance() => ListMutedUsersResponse._();
  @$core.pragma('dart2js:noInline')
  static ListMutedUsersResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListMutedUsersResponse>(
          ListMutedUsersResponse.$_createMessage);
  static ListMutedUsersResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<UserListItem> get users => $_getList(0);

  @$pb.TagNumber(2)
  $core.String get nextPageToken => $_getSZ(1);
  @$pb.TagNumber(2)
  set nextPageToken($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasNextPageToken() => $_has(1);
  @$pb.TagNumber(2)
  void clearNextPageToken() => $_clearField(2);
}

class ListCommonGroundRequest extends $pb.GeneratedMessage {
  factory ListCommonGroundRequest({
    $core.Iterable<$core.String>? userIds,
    $core.bool? includeHosting,
  }) {
    final result = ListCommonGroundRequest._();
    if (userIds != null) result.userIds.addAll(userIds);
    if (includeHosting != null) result.includeHosting = includeHosting;
    return result;
  }

  ListCommonGroundRequest._();

  factory ListCommonGroundRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListCommonGroundRequest()..mergeFromBuffer(data, registry);
  factory ListCommonGroundRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListCommonGroundRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListCommonGroundRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.graph.v1'),
      createEmptyInstance: ListCommonGroundRequest.$_createMessage)
    ..pPS(1, _omitFieldNames ? '' : 'userIds')
    ..aOB(2, _omitFieldNames ? '' : 'includeHosting')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListCommonGroundRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListCommonGroundRequest copyWith(
          void Function(ListCommonGroundRequest) updates) =>
      super.copyWith((message) => updates(message as ListCommonGroundRequest))
          as ListCommonGroundRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListCommonGroundRequest() / ListCommonGroundRequest.new instead')
  static ListCommonGroundRequest create() => ListCommonGroundRequest._();
  static $pb.GeneratedMessage $_createMessage() => ListCommonGroundRequest._();
  @$core.override
  ListCommonGroundRequest createEmptyInstance() => ListCommonGroundRequest._();
  @$core.pragma('dart2js:noInline')
  static ListCommonGroundRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListCommonGroundRequest>(
          ListCommonGroundRequest.$_createMessage);
  static ListCommonGroundRequest? _defaultInstance;

  /// 1-50 user ids. The caller's own is ignored.
  @$pb.TagNumber(1)
  $pb.PbList<$core.String> get userIds => $_getList(0);

  /// Also say which plan each of them hosts next (public ones, within 7 days).
  @$pb.TagNumber(2)
  $core.bool get includeHosting => $_getBF(1);
  @$pb.TagNumber(2)
  set includeHosting($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasIncludeHosting() => $_has(1);
  @$pb.TagNumber(2)
  void clearIncludeHosting() => $_clearField(2);
}

class ListCommonGroundResponse extends $pb.GeneratedMessage {
  factory ListCommonGroundResponse({
    $core.Iterable<CommonGround>? people,
  }) {
    final result = ListCommonGroundResponse._();
    if (people != null) result.people.addAll(people);
    return result;
  }

  ListCommonGroundResponse._();

  factory ListCommonGroundResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListCommonGroundResponse()..mergeFromBuffer(data, registry);
  factory ListCommonGroundResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListCommonGroundResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListCommonGroundResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.graph.v1'),
      createEmptyInstance: ListCommonGroundResponse.$_createMessage)
    ..pPM<CommonGround>(1, _omitFieldNames ? '' : 'people',
        subBuilder: CommonGround.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListCommonGroundResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListCommonGroundResponse copyWith(
          void Function(ListCommonGroundResponse) updates) =>
      super.copyWith((message) => updates(message as ListCommonGroundResponse))
          as ListCommonGroundResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListCommonGroundResponse() / ListCommonGroundResponse.new instead')
  static ListCommonGroundResponse create() => ListCommonGroundResponse._();
  static $pb.GeneratedMessage $_createMessage() => ListCommonGroundResponse._();
  @$core.override
  ListCommonGroundResponse createEmptyInstance() =>
      ListCommonGroundResponse._();
  @$core.pragma('dart2js:noInline')
  static ListCommonGroundResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListCommonGroundResponse>(
          ListCommonGroundResponse.$_createMessage);
  static ListCommonGroundResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<CommonGround> get people => $_getList(0);
}

class CommonGround extends $pb.GeneratedMessage {
  factory CommonGround({
    $core.String? userId,
    CommonPlan? plan,
    CommonCommunity? community,
    $core.Iterable<$0.AuthorSnapshot>? followedBy,
    $core.int? followedByCount,
    CommonPlan? hosting,
  }) {
    final result = CommonGround._();
    if (userId != null) result.userId = userId;
    if (plan != null) result.plan = plan;
    if (community != null) result.community = community;
    if (followedBy != null) result.followedBy.addAll(followedBy);
    if (followedByCount != null) result.followedByCount = followedByCount;
    if (hosting != null) result.hosting = hosting;
    return result;
  }

  CommonGround._();

  factory CommonGround.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CommonGround()..mergeFromBuffer(data, registry);
  factory CommonGround.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CommonGround()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CommonGround',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.graph.v1'),
      createEmptyInstance: CommonGround.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'userId')
    ..aOM<CommonPlan>(2, _omitFieldNames ? '' : 'plan',
        subBuilder: CommonPlan.$_createMessage)
    ..aOM<CommonCommunity>(3, _omitFieldNames ? '' : 'community',
        subBuilder: CommonCommunity.$_createMessage)
    ..pPM<$0.AuthorSnapshot>(4, _omitFieldNames ? '' : 'followedBy',
        subBuilder: $0.AuthorSnapshot.$_createMessage)
    ..aI(5, _omitFieldNames ? '' : 'followedByCount')
    ..aOM<CommonPlan>(6, _omitFieldNames ? '' : 'hosting',
        subBuilder: CommonPlan.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CommonGround clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CommonGround copyWith(void Function(CommonGround) updates) =>
      super.copyWith((message) => updates(message as CommonGround))
          as CommonGround;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use CommonGround() / CommonGround.new instead')
  static CommonGround create() => CommonGround._();
  static $pb.GeneratedMessage $_createMessage() => CommonGround._();
  @$core.override
  CommonGround createEmptyInstance() => CommonGround._();
  @$core.pragma('dart2js:noInline')
  static CommonGround getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<CommonGround>(
          CommonGround.$_createMessage);
  static CommonGround? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get userId => $_getSZ(0);
  @$pb.TagNumber(1)
  set userId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasUserId() => $_has(0);
  @$pb.TagNumber(1)
  void clearUserId() => $_clearField(1);

  /// The next plan both are in, or one of the caller's own that they asked to join.
  @$pb.TagNumber(2)
  CommonPlan get plan => $_getN(1);
  @$pb.TagNumber(2)
  set plan(CommonPlan value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasPlan() => $_has(1);
  @$pb.TagNumber(2)
  void clearPlan() => $_clearField(2);
  @$pb.TagNumber(2)
  CommonPlan ensurePlan() => $_ensure(1);

  /// The newest of the caller's communities they are in too.
  @$pb.TagNumber(3)
  CommonCommunity get community => $_getN(2);
  @$pb.TagNumber(3)
  set community(CommonCommunity value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasCommunity() => $_has(2);
  @$pb.TagNumber(3)
  void clearCommunity() => $_clearField(3);
  @$pb.TagNumber(3)
  CommonCommunity ensureCommunity() => $_ensure(2);

  /// People the caller follows who follow them, the caller's newest follows first; at most 3.
  @$pb.TagNumber(4)
  $pb.PbList<$0.AuthorSnapshot> get followedBy => $_getList(3);

  /// How many of those there are, at least: it looks at the caller's newest 30 follows, and stops at 3 when several
  /// people are asked about. For those the caller shares a plan or a community with it is then left out.
  @$pb.TagNumber(5)
  $core.int get followedByCount => $_getIZ(4);
  @$pb.TagNumber(5)
  set followedByCount($core.int value) => $_setSignedInt32(4, value);
  @$pb.TagNumber(5)
  $core.bool hasFollowedByCount() => $_has(4);
  @$pb.TagNumber(5)
  void clearFollowedByCount() => $_clearField(5);

  /// The public plan they host next. Only with include_hosting.
  @$pb.TagNumber(6)
  CommonPlan get hosting => $_getN(5);
  @$pb.TagNumber(6)
  set hosting(CommonPlan value) => $_setField(6, value);
  @$pb.TagNumber(6)
  $core.bool hasHosting() => $_has(5);
  @$pb.TagNumber(6)
  void clearHosting() => $_clearField(6);
  @$pb.TagNumber(6)
  CommonPlan ensureHosting() => $_ensure(5);
}

class CommonPlan extends $pb.GeneratedMessage {
  factory CommonPlan({
    $core.String? beaconId,
    $core.String? title,
    $1.Timestamp? startAt,
    $core.bool? asked,
  }) {
    final result = CommonPlan._();
    if (beaconId != null) result.beaconId = beaconId;
    if (title != null) result.title = title;
    if (startAt != null) result.startAt = startAt;
    if (asked != null) result.asked = asked;
    return result;
  }

  CommonPlan._();

  factory CommonPlan.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CommonPlan()..mergeFromBuffer(data, registry);
  factory CommonPlan.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CommonPlan()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CommonPlan',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.graph.v1'),
      createEmptyInstance: CommonPlan.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'beaconId')
    ..aOS(2, _omitFieldNames ? '' : 'title')
    ..aOM<$1.Timestamp>(3, _omitFieldNames ? '' : 'startAt',
        subBuilder: $1.Timestamp.$_createMessage)
    ..aOB(4, _omitFieldNames ? '' : 'asked')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CommonPlan clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CommonPlan copyWith(void Function(CommonPlan) updates) =>
      super.copyWith((message) => updates(message as CommonPlan)) as CommonPlan;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use CommonPlan() / CommonPlan.new instead')
  static CommonPlan create() => CommonPlan._();
  static $pb.GeneratedMessage $_createMessage() => CommonPlan._();
  @$core.override
  CommonPlan createEmptyInstance() => CommonPlan._();
  @$core.pragma('dart2js:noInline')
  static CommonPlan getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CommonPlan>(CommonPlan.$_createMessage);
  static CommonPlan? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get beaconId => $_getSZ(0);
  @$pb.TagNumber(1)
  set beaconId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasBeaconId() => $_has(0);
  @$pb.TagNumber(1)
  void clearBeaconId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get title => $_getSZ(1);
  @$pb.TagNumber(2)
  set title($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasTitle() => $_has(1);
  @$pb.TagNumber(2)
  void clearTitle() => $_clearField(2);

  @$pb.TagNumber(3)
  $1.Timestamp get startAt => $_getN(2);
  @$pb.TagNumber(3)
  set startAt($1.Timestamp value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasStartAt() => $_has(2);
  @$pb.TagNumber(3)
  void clearStartAt() => $_clearField(3);
  @$pb.TagNumber(3)
  $1.Timestamp ensureStartAt() => $_ensure(2);

  /// They asked to join it and the caller, its organiser, has not answered.
  @$pb.TagNumber(4)
  $core.bool get asked => $_getBF(3);
  @$pb.TagNumber(4)
  set asked($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasAsked() => $_has(3);
  @$pb.TagNumber(4)
  void clearAsked() => $_clearField(4);
}

class CommonCommunity extends $pb.GeneratedMessage {
  factory CommonCommunity({
    $core.String? communityId,
    $core.String? name,
  }) {
    final result = CommonCommunity._();
    if (communityId != null) result.communityId = communityId;
    if (name != null) result.name = name;
    return result;
  }

  CommonCommunity._();

  factory CommonCommunity.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CommonCommunity()..mergeFromBuffer(data, registry);
  factory CommonCommunity.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CommonCommunity()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CommonCommunity',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.graph.v1'),
      createEmptyInstance: CommonCommunity.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'communityId')
    ..aOS(2, _omitFieldNames ? '' : 'name')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CommonCommunity clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CommonCommunity copyWith(void Function(CommonCommunity) updates) =>
      super.copyWith((message) => updates(message as CommonCommunity))
          as CommonCommunity;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use CommonCommunity() / CommonCommunity.new instead')
  static CommonCommunity create() => CommonCommunity._();
  static $pb.GeneratedMessage $_createMessage() => CommonCommunity._();
  @$core.override
  CommonCommunity createEmptyInstance() => CommonCommunity._();
  @$core.pragma('dart2js:noInline')
  static CommonCommunity getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<CommonCommunity>(
          CommonCommunity.$_createMessage);
  static CommonCommunity? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get communityId => $_getSZ(0);
  @$pb.TagNumber(1)
  set communityId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasCommunityId() => $_has(0);
  @$pb.TagNumber(1)
  void clearCommunityId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get name => $_getSZ(1);
  @$pb.TagNumber(2)
  set name($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasName() => $_has(1);
  @$pb.TagNumber(2)
  void clearName() => $_clearField(2);
}

class ListSimilarUsersRequest extends $pb.GeneratedMessage {
  factory ListSimilarUsersRequest({
    $core.String? userId,
    $core.int? maxResults,
  }) {
    final result = ListSimilarUsersRequest._();
    if (userId != null) result.userId = userId;
    if (maxResults != null) result.maxResults = maxResults;
    return result;
  }

  ListSimilarUsersRequest._();

  factory ListSimilarUsersRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListSimilarUsersRequest()..mergeFromBuffer(data, registry);
  factory ListSimilarUsersRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListSimilarUsersRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListSimilarUsersRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.graph.v1'),
      createEmptyInstance: ListSimilarUsersRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'userId')
    ..aI(2, _omitFieldNames ? '' : 'maxResults')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListSimilarUsersRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListSimilarUsersRequest copyWith(
          void Function(ListSimilarUsersRequest) updates) =>
      super.copyWith((message) => updates(message as ListSimilarUsersRequest))
          as ListSimilarUsersRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListSimilarUsersRequest() / ListSimilarUsersRequest.new instead')
  static ListSimilarUsersRequest create() => ListSimilarUsersRequest._();
  static $pb.GeneratedMessage $_createMessage() => ListSimilarUsersRequest._();
  @$core.override
  ListSimilarUsersRequest createEmptyInstance() => ListSimilarUsersRequest._();
  @$core.pragma('dart2js:noInline')
  static ListSimilarUsersRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListSimilarUsersRequest>(
          ListSimilarUsersRequest.$_createMessage);
  static ListSimilarUsersRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get userId => $_getSZ(0);
  @$pb.TagNumber(1)
  set userId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasUserId() => $_has(0);
  @$pb.TagNumber(1)
  void clearUserId() => $_clearField(1);

  /// 0 => 5; clamped to 1..5.
  @$pb.TagNumber(2)
  $core.int get maxResults => $_getIZ(1);
  @$pb.TagNumber(2)
  set maxResults($core.int value) => $_setSignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasMaxResults() => $_has(1);
  @$pb.TagNumber(2)
  void clearMaxResults() => $_clearField(2);
}

class ListSimilarUsersResponse extends $pb.GeneratedMessage {
  factory ListSimilarUsersResponse({
    $core.Iterable<UserListItem>? users,
  }) {
    final result = ListSimilarUsersResponse._();
    if (users != null) result.users.addAll(users);
    return result;
  }

  ListSimilarUsersResponse._();

  factory ListSimilarUsersResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListSimilarUsersResponse()..mergeFromBuffer(data, registry);
  factory ListSimilarUsersResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListSimilarUsersResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListSimilarUsersResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.graph.v1'),
      createEmptyInstance: ListSimilarUsersResponse.$_createMessage)
    ..pPM<UserListItem>(1, _omitFieldNames ? '' : 'users',
        subBuilder: UserListItem.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListSimilarUsersResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListSimilarUsersResponse copyWith(
          void Function(ListSimilarUsersResponse) updates) =>
      super.copyWith((message) => updates(message as ListSimilarUsersResponse))
          as ListSimilarUsersResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListSimilarUsersResponse() / ListSimilarUsersResponse.new instead')
  static ListSimilarUsersResponse create() => ListSimilarUsersResponse._();
  static $pb.GeneratedMessage $_createMessage() => ListSimilarUsersResponse._();
  @$core.override
  ListSimilarUsersResponse createEmptyInstance() =>
      ListSimilarUsersResponse._();
  @$core.pragma('dart2js:noInline')
  static ListSimilarUsersResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListSimilarUsersResponse>(
          ListSimilarUsersResponse.$_createMessage);
  static ListSimilarUsersResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<UserListItem> get users => $_getList(0);
}

class SearchFollowingRequest extends $pb.GeneratedMessage {
  factory SearchFollowingRequest({
    $core.String? query,
    $core.int? limit,
  }) {
    final result = SearchFollowingRequest._();
    if (query != null) result.query = query;
    if (limit != null) result.limit = limit;
    return result;
  }

  SearchFollowingRequest._();

  factory SearchFollowingRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SearchFollowingRequest()..mergeFromBuffer(data, registry);
  factory SearchFollowingRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SearchFollowingRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SearchFollowingRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.graph.v1'),
      createEmptyInstance: SearchFollowingRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'query')
    ..aI(2, _omitFieldNames ? '' : 'limit')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SearchFollowingRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SearchFollowingRequest copyWith(
          void Function(SearchFollowingRequest) updates) =>
      super.copyWith((message) => updates(message as SearchFollowingRequest))
          as SearchFollowingRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use SearchFollowingRequest() / SearchFollowingRequest.new instead')
  static SearchFollowingRequest create() => SearchFollowingRequest._();
  static $pb.GeneratedMessage $_createMessage() => SearchFollowingRequest._();
  @$core.override
  SearchFollowingRequest createEmptyInstance() => SearchFollowingRequest._();
  @$core.pragma('dart2js:noInline')
  static SearchFollowingRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SearchFollowingRequest>(
          SearchFollowingRequest.$_createMessage);
  static SearchFollowingRequest? _defaultInstance;

  /// 1 to 50 characters, no control characters.
  @$pb.TagNumber(1)
  $core.String get query => $_getSZ(0);
  @$pb.TagNumber(1)
  set query($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasQuery() => $_has(0);
  @$pb.TagNumber(1)
  void clearQuery() => $_clearField(1);

  /// 0 => 20; max 50 (clamped).
  @$pb.TagNumber(2)
  $core.int get limit => $_getIZ(1);
  @$pb.TagNumber(2)
  set limit($core.int value) => $_setSignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasLimit() => $_has(1);
  @$pb.TagNumber(2)
  void clearLimit() => $_clearField(2);
}

class SearchFollowingResponse extends $pb.GeneratedMessage {
  factory SearchFollowingResponse({
    $core.Iterable<UserListItem>? users,
  }) {
    final result = SearchFollowingResponse._();
    if (users != null) result.users.addAll(users);
    return result;
  }

  SearchFollowingResponse._();

  factory SearchFollowingResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SearchFollowingResponse()..mergeFromBuffer(data, registry);
  factory SearchFollowingResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SearchFollowingResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SearchFollowingResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.graph.v1'),
      createEmptyInstance: SearchFollowingResponse.$_createMessage)
    ..pPM<UserListItem>(1, _omitFieldNames ? '' : 'users',
        subBuilder: UserListItem.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SearchFollowingResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SearchFollowingResponse copyWith(
          void Function(SearchFollowingResponse) updates) =>
      super.copyWith((message) => updates(message as SearchFollowingResponse))
          as SearchFollowingResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use SearchFollowingResponse() / SearchFollowingResponse.new instead')
  static SearchFollowingResponse create() => SearchFollowingResponse._();
  static $pb.GeneratedMessage $_createMessage() => SearchFollowingResponse._();
  @$core.override
  SearchFollowingResponse createEmptyInstance() => SearchFollowingResponse._();
  @$core.pragma('dart2js:noInline')
  static SearchFollowingResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SearchFollowingResponse>(
          SearchFollowingResponse.$_createMessage);
  static SearchFollowingResponse? _defaultInstance;

  /// `since` is unset.
  @$pb.TagNumber(1)
  $pb.PbList<UserListItem> get users => $_getList(0);
}

class GraphServiceApi {
  final $pb.RpcClient _client;

  GraphServiceApi(this._client);

  /// Follow a user, or ask to follow a protected one. Cap: 5,000 following (graph doc size). Rate limits: the graph
  /// follow bucket (30/min/uid per instance) and the in-memory graph_mutation_daily cap shared by every graph mutation
  /// (GRAPH_MUTATIONS_PER_DAY per uid per instance) => RESOURCE_EXHAUSTED + RATE_LIMITED, metadata["limit"] =
  /// "graph_mutation_daily".
  /// Transaction: caller graph read fresh, and the target's users doc read fresh too (so
  /// a Follow and a protect of the same account serialize and no Follow becomes an edge past a protect); the caller's
  /// users doc from the 60 s instance cache.
  /// Writes (edge): follows doc, caller graph, caller users counter, target users counter.
  /// Protected target the caller does not follow: Create followRequests/{caller}_{target}, add the target
  /// to the caller's requested[], returns REQUESTED; the target gets a follow_request notification,
  /// nobody gets a follow one. Replay (the request exists, or the target is in requested[]) => REQUESTED, writing nothing.
  /// 500 pending outgoing requests => FAILED_PRECONDITION + LIMIT_REACHED, metadata["limit"] =
  /// "follow_requests". A public target the caller still has a pending request to (the account went public and the
  /// job has not accepted it yet) => the edge, and the same transaction deletes the request and removes it from
  /// requested[].
  /// Errors: self => VALIDATION; target missing, not active, or blocked the caller => NOT_FOUND; caller blocks the
  /// target => FAILED_PRECONDITION + TARGET_BLOCKED (these three come before any request logic); at the cap =>
  /// LIMIT_REACHED. Replay (already following) => FOLLOWING, writing nothing, also before any
  /// request logic. Never gated by FEATURE_PRIVATE_ACCOUNTS.
  /// Notifications are events published after the commit, so this path does no Firestore work for them.
  /// user_id: [A-Za-z0-9-]{1,128}.
  $async.Future<FollowResponse> follow(
          $pb.ClientContext? ctx, FollowRequest request) =>
      _client.invoke<FollowResponse>(
          ctx, 'GraphService', 'Follow', request, FollowResponse());

  /// Unfollow. Blind batch: delete follows doc (Exists precondition) + caller graph following -= + 2 users counters.
  /// Not following => NONE, writing nothing (the precondition fails the whole batch). Any failed precondition is
  /// answered NONE, never a distinct code: by the invariant an ACTIVE caller's edge, following entry and
  /// both users docs exist together, so a failed batch means "not following".
  /// Withdraw: Unfollow also withdraws a pending follow request. When the edge batch fails its
  /// precondition, a second blind batch deletes followRequests/{caller}_{target} (Exists precondition) and removes the
  /// target from the caller's requested[]. A second failed precondition
  /// means there was nothing to withdraw: NONE, writing nothing. The target's follow_request notification row is not deleted.
  /// Never gated by FEATURE_PRIVATE_ACCOUNTS.
  /// user_id: [A-Za-z0-9-]{1,128}.
  $async.Future<UnfollowResponse> unfollow(
          $pb.ClientContext? ctx, UnfollowRequest request) =>
      _client.invoke<UnfollowResponse>(
          ctx, 'GraphService', 'Unfollow', request, UnfollowResponse());

  /// Incoming follow requests for the caller, newest first. Query: followRequests where followeeId ==
  /// caller ORDER BY createdAt DESC, Limit(page_size). Rows are hydrated through the identity directory; requesters who
  /// are not ACTIVE, whom the caller blocks or who block the caller are dropped, so a page may be short: keep following
  /// next_page_token while it is non-empty. Each row carries the caller's relationship to the requester (0 extra
  /// reads), and since is when the request was made.
  /// page_size 0 => 20, clamped to 1..50. page_token is opaque, bound to the caller, 24 h TTL; expired, foreign or
  /// tampered => INVALID_ARGUMENT + VALIDATION, metadata["field"] = "page_token", before any lookup.
  /// Flag: needs FEATURE_PRIVATE_ACCOUNTS (wire name "private_accounts") not globally off, or the caller
  /// to be protected now; else FAILED_PRECONDITION + FEATURE_DISABLED, metadata["feature"] = "private_accounts", 0
  /// reads beyond the account-status check. So with the flag globally off, a protected account can still manage its
  /// requests. Rate limit: the graph list bucket (20/min/uid per instance); no daily cap.
  $async.Future<ListFollowRequestsResponse> listFollowRequests(
          $pb.ClientContext? ctx, ListFollowRequestsRequest request) =>
      _client.invoke<ListFollowRequestsResponse>(ctx, 'GraphService',
          'ListFollowRequests', request, ListFollowRequestsResponse());

  /// Accept or decline the pending request from requester_user_id. One transaction reads the request and
  /// the requester's graph fresh; the requester's status comes from the identity directory, cache-first.
  /// Accept: Create follows/{requester}_{caller}; in the requester's graph following += caller and requested -= caller;
  /// followingCount +1 on the requester and followersCount +1 on the caller; the request is deleted. The requester
  /// gets a follow_accepted notification; the caller gets no follow notification.
  /// Decline: the request is deleted and requested -= caller in the requester's graph; nobody is notified.
  /// A requester who is no longer ACTIVE: the request is deleted and requested cleaned, success, no edge. A requester
  /// already following 5,000 accounts: FAILED_PRECONDITION + LIMIT_REACHED, metadata["limit"] =
  /// "requester_following", nothing written (decline still works).
  /// Replay (the request is gone: answered, withdrawn or never made) => success, writing nothing. The response always carries
  /// the caller's relationship to the requester. Idempotency is by natural key and state: idempotency_key is
  /// validated, not stored.
  /// Flag: as ListFollowRequests. Rate limit: RATE_LIMIT_FOLLOW_REQUESTS_RESPOND_PER_MIN, 60/min/uid per instance (at
  /// most 360/min with 6 instances); no daily cap (responses are bounded by the requests that exist).
  /// requester_user_id: [A-Za-z0-9-]{1,128}.
  $async.Future<RespondToFollowRequestResponse> respondToFollowRequest(
          $pb.ClientContext? ctx, RespondToFollowRequestRequest request) =>
      _client.invoke<RespondToFollowRequestResponse>(ctx, 'GraphService',
          'RespondToFollowRequest', request, RespondToFollowRequestResponse());

  /// Block: removes follows in both directions (Unblock does not restore them).
  /// Transaction reads both graphs. Writes: caller graph (blocked +=, following -=), target graph
  /// (blockedBy +=, following -=) and, when edges existed, both users docs (counter decrements
  /// combined per doc) + follows deletes. Worst = mutual follow.
  /// Pending follow requests in either direction are deleted in the same transaction, and removed from
  /// both requested[] arrays in the graph writes it already makes.
  /// Cap: 2,000 blocked => LIMIT_REACHED. Shares the graph_mutation_daily cap (see Follow).
  /// Self => VALIDATION; unknown user => NOT_FOUND. Replay (already blocking) => blocking=true, writing nothing.
  $async.Future<BlockResponse> block(
          $pb.ClientContext? ctx, BlockRequest request) =>
      _client.invoke<BlockResponse>(
          ctx, 'GraphService', 'Block', request, BlockResponse());

  /// Removes the block on both sides (caller blocked -=, target blockedBy -=). Follows are not restored.
  /// Caller graph is read fresh; not blocking => writes nothing. No Firestore quota; shares the graph_mutation_daily cap (see Follow).
  $async.Future<UnblockResponse> unblock(
          $pb.ClientContext? ctx, UnblockRequest request) =>
      _client.invoke<UnblockResponse>(
          ctx, 'GraphService', 'Unblock', request, UnblockResponse());

  /// Mute hides the target's posts from the caller's timelines and notifications only; never visible to the target.
  /// Transaction reads caller graph, then the target's graph doc (existence only; its content, including who blocked
  /// whom, is never inspected); writes caller graph (muted +=).
  /// Cap: 2,000 muted => LIMIT_REACHED. Replay (already muting) => writes nothing.
  /// Target without an account => NOT_FOUND (same rule and response as Block), writing nothing.
  /// Muting a user who blocked the caller succeeds exactly as for a stranger.
  /// user_id: [A-Za-z0-9-]{1,128}.
  $async.Future<MuteResponse> mute(
          $pb.ClientContext? ctx, MuteRequest request) =>
      _client.invoke<MuteResponse>(
          ctx, 'GraphService', 'Mute', request, MuteResponse());

  /// Caller graph is read fresh; not muting => writes nothing. Shares the graph_mutation_daily cap (see Follow).
  $async.Future<UnmuteResponse> unmute(
          $pb.ClientContext? ctx, UnmuteRequest request) =>
      _client.invoke<UnmuteResponse>(
          ctx, 'GraphService', 'Unmute', request, UnmuteResponse());

  /// Caller's relationship to up to 50 users, computed from the caller's graph doc only (cached 60 s).
  /// Does not report whether the target follows the caller (that would need a lookup per user; GetProfileRelationship
  /// does, for one user).
  /// Never reflects blocks against the caller: a user who blocked the caller looks like a stranger (only the
  /// caller's own blocking/muting bits are reported). The caller's own id => NONE.
  $async.Future<GetRelationshipsResponse> getRelationships(
          $pb.ClientContext? ctx, GetRelationshipsRequest request) =>
      _client.invoke<GetRelationshipsResponse>(ctx, 'GraphService',
          'GetRelationships', request, GetRelationshipsResponse());

  /// The caller's relationship to ONE user for a profile header, plus followed_by ("Follows you").
  /// relationship is exactly what GetRelationships computes from the caller's graph snapshot; followed_by is whether
  /// follows/{user_id}_{caller} exists. Single target by contract: there is no batch form, and list rows never carry
  /// followed_by (that would need a lookup per row). Clients call it instead of GetRelationships([user_id]) for the header.
  /// NOT_FOUND, byte-identical to GetProfile's missing-user error, when the target is missing or not ACTIVE, or has
  /// blocked the caller (the edge is then never read). The caller's own id => NONE and followed_by false, 0 extra
  /// reads. A caller who blocks the target gets blocking = true and followed_by = false (Block removed both edges).
  /// Staleness: the edge is cached 60 s per (caller, target) on the instance; this instance evicts the pair when the
  /// target follows or unfollows the caller and on a Block either way; other instances converge within 60 s.
  /// Flag: FEATURE_GRAPH, like every GraphService RPC. Rate limit: RATE_LIMIT_PROFILE_RELATIONSHIP_PER_MIN,
  /// 60/min/uid per instance (at most 360/min with 6 instances).
  /// The target's status comes from the identity directory, cache-first and usually warm from the header's GetProfile.
  /// user_id: [A-Za-z0-9-]{1,128}.
  $async.Future<GetProfileRelationshipResponse> getProfileRelationship(
          $pb.ClientContext? ctx, GetProfileRelationshipRequest request) =>
      _client.invoke<GetProfileRelationshipResponse>(ctx, 'GraphService',
          'GetProfileRelationship', request, GetProfileRelationshipResponse());

  /// "Who to follow" for the caller: at most max_results users, no cursor, never a scan. Source
  /// (behind a server-side interface; clients must not assume it): friends of friends from one query over the
  /// follows of the caller's 30 newest followees (<= 30 edges), ranked by how many of them follow each candidate,
  /// ties broken by a per-day stable order; a curated server list fills in when the caller follows fewer than 3
  /// accounts or fewer than 3 candidates are found. Never returns the caller, anyone the caller follows or has
  /// requested, blocks, mutes, or is blocked by, or a user who is not ACTIVE. Each row carries relationship;
  /// since is unset. Results may change once a day per caller; the client caches them 24 h.
  /// Needs FEATURE_FOLLOW_SUGGESTIONS (wire name "follow_suggestions") on for the caller, and FEATURE_GRAPH; else
  /// FAILED_PRECONDITION + FEATURE_DISABLED, metadata["feature"] = "follow_suggestions", before any lookup.
  /// Rate limit: RATE_LIMIT_SUGGESTIONS_PER_MIN, 10/min/uid per instance (60/min with 6 instances); no daily cap.
  /// The result is cached per viewer on the instance for 1 h.
  $async.Future<ListSuggestedUsersResponse> listSuggestedUsers(
          $pb.ClientContext? ctx, ListSuggestedUsersRequest request) =>
      _client.invoke<ListSuggestedUsersResponse>(ctx, 'GraphService',
          'ListSuggestedUsers', request, ListSuggestedUsersResponse());

  /// Followers of a user, newest first. NOT_FOUND if the target is missing, not active, or blocked the caller.
  /// Rows for users the caller blocks or who blocked the caller are dropped (pages may be short; follow
  /// next_page_token). Each row carries the caller's relationship to that user.
  /// The target user and caller graph are cached 60 s; the page is a follows query limited to page_size, with the users
  /// hydrated in one batch.
  /// Protected account: a caller who is neither the account nor a follower of it gets
  /// FAILED_PRECONDITION + PROTECTED_ACCOUNT after the target and caller graph lookups, before any page read.
  /// The NOT_FOUND rules above come first.
  /// Rate limits: the graph list bucket (20/min/uid per instance) and the in-memory follow_list_daily cap shared with
  /// ListFollowing (FOLLOW_LIST_CALLS_PER_DAY per uid per instance) => RESOURCE_EXHAUSTED + RATE_LIMITED,
  /// metadata["limit"] = "follow_list_daily".
  $async.Future<ListFollowersResponse> listFollowers(
          $pb.ClientContext? ctx, ListFollowersRequest request) =>
      _client.invoke<ListFollowersResponse>(ctx, 'GraphService',
          'ListFollowers', request, ListFollowersResponse());

  /// Accounts a user follows, newest first. Same visibility (the PROTECTED_ACCOUNT rule included), row filtering and
  /// paging and rate limits as ListFollowers (the follow_list_daily cap is shared).
  $async.Future<ListFollowingResponse> listFollowing(
          $pb.ClientContext? ctx, ListFollowingRequest request) =>
      _client.invoke<ListFollowingResponse>(ctx, 'GraphService',
          'ListFollowing', request, ListFollowingResponse());

  /// Mutuals of user_id for the caller: accounts that follow user_id AND that the caller follows. On the caller's own
  /// profile (user_id = caller) these are the caller's mutual follows; on someone else's they are "followed by people
  /// you follow". Order: the caller's follow order, newest first (stable across pages; a page token names the last
  /// followee scanned). Visibility, NOT_FOUND and PROTECTED_ACCOUNT rules, row filtering (blocks either way, users who
  /// are not ACTIVE) and rate limits are ListFollowers' (the follow_list_daily cap is shared).
  /// Reads: the caller's graph doc (1), then one `followeeId == user_id AND followerId in [<=30 followees]` query per
  /// chunk of the caller's followees, each billed as its matches (minimum 1), scanning at most 10 chunks (300
  /// followees) per call, so a page may be short or empty with a next_page_token: keep following it. Hydration as
  /// ListFollowers. page_size 0 => 20, clamped to 1..50; page_token as ListFollowers.
  $async.Future<ListMutualsResponse> listMutuals(
          $pb.ClientContext? ctx, ListMutualsRequest request) =>
      _client.invoke<ListMutualsResponse>(
          ctx, 'GraphService', 'ListMutuals', request, ListMutualsResponse());

  /// "Similar people" beside a profile: who the newest followers of user_id also follow, those most of them follow
  /// first. Never the caller, anyone they follow or have requested, block, mute, or are blocked by, nor a user who is
  /// not ACTIVE; often fewer than asked for, and none for someone hardly anyone follows. Each row carries relationship.
  /// A protected account the caller does not follow gives none: its followers are not the caller's to know.
  /// user_id missing, not active or blocked the caller => NOT_FOUND.
  /// Needs FEATURE_FOLLOW_SUGGESTIONS for the caller, like ListSuggestedUsers.
  /// Reads on a cold cache: at most 30 followers and 50 of their follows, kept 1 h per person for every caller, then
  /// the rows' profiles (cached 60 s). Rate limit: the GetProfileRelationship bucket (60/min/uid per instance).
  $async.Future<ListSimilarUsersResponse> listSimilarUsers(
          $pb.ClientContext? ctx, ListSimilarUsersRequest request) =>
      _client.invoke<ListSimilarUsersResponse>(ctx, 'GraphService',
          'ListSimilarUsers', request, ListSimilarUsersResponse());

  /// Finds people the caller follows: query starts their handle (with or without @), their name or a word of it, case
  /// ignored. The newest follows first. The newest 500 are searched by name; older ones by the start of the handle, from
  /// 2 characters. A name or handle changed within the last 5 minutes may still be found by the old one.
  /// Reads on a cold cache: the caller's graph and at most 500 profiles, kept 5 minutes, so typing on costs none.
  /// Rate limit: the SearchPeople bucket (30/min/uid per instance).
  $async.Future<SearchFollowingResponse> searchFollowing(
          $pb.ClientContext? ctx, SearchFollowingRequest request) =>
      _client.invoke<SearchFollowingResponse>(ctx, 'GraphService',
          'SearchFollowing', request, SearchFollowingResponse());

  /// What the caller shares with up to 50 people, to help place them: a plan both are in, a community both are in,
  /// people the caller follows who follow them and, when asked, the next plan they host. One entry per person with
  /// something to say, in request order; someone with nothing in common is left out, and so is anyone the caller could
  /// not open (missing, not active, a block either way), so the answer never tells the two apart.
  /// Only what the caller could already see: a plan needs both to be in it, a protected account the caller does not
  /// follow gives no followed_by. A source that fails, or whose feature is off, leaves its part empty.
  /// Reads, whatever the number of people: the caller's graph (cached), next 5 plans and newest 5 communities, one query
  /// of each among the people (30 at a time, billed as its matches, minimum 1), at most 20 followed_by queries of 3 (one
  /// of 30 for a single person) and, for hosting, one query of up to 50 plans per 15 people.
  /// Rate limit: the GetProfileRelationship bucket (60/min/uid per instance).
  $async.Future<ListCommonGroundResponse> listCommonGround(
          $pb.ClientContext? ctx, ListCommonGroundRequest request) =>
      _client.invoke<ListCommonGroundResponse>(ctx, 'GraphService',
          'ListCommonGround', request, ListCommonGroundResponse());

  /// Caller's blocked accounts (from graph doc, newest first) hydrated with GetAll users (cached 60 s).
  /// Missing or inactive users are omitted. A user who also blocked the caller is listed as an unavailable row
  /// (UserListItem.unavailable: user carries only user_id, no profile fields) so the caller can still unblock them,
  /// without learning anything about that account.
  /// A page that finds a uid with no users doc removes that stale entry (one ArrayRemove of at most 50 ids).
  $async.Future<ListBlockedUsersResponse> listBlockedUsers(
          $pb.ClientContext? ctx, ListBlockedUsersRequest request) =>
      _client.invoke<ListBlockedUsersResponse>(ctx, 'GraphService',
          'ListBlockedUsers', request, ListBlockedUsersResponse());

  /// Caller's muted accounts (from graph doc, newest first) hydrated with GetAll users (cached 60 s).
  /// Missing or inactive users are omitted; a user who blocked the caller is an unavailable row (see ListBlockedUsers).
  /// A page that finds a uid with no users doc removes that stale entry (one ArrayRemove of at most 50 ids).
  $async.Future<ListMutedUsersResponse> listMutedUsers(
          $pb.ClientContext? ctx, ListMutedUsersRequest request) =>
      _client.invoke<ListMutedUsersResponse>(ctx, 'GraphService',
          'ListMutedUsers', request, ListMutedUsersResponse());
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
