// This is a generated file - do not edit.
//
// Generated from dzeroth/engagement/v1/engagement.proto.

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
    as $1;

import '../../posts/v1/posts.pb.dart' as $0;
import 'engagement.pbenum.dart';

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

export 'engagement.pbenum.dart';

class RecordPostShareRequest extends $pb.GeneratedMessage {
  factory RecordPostShareRequest({
    $core.String? idempotencyKey,
    $core.String? postId,
    ShareChannel? channel,
  }) {
    final result = RecordPostShareRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (postId != null) result.postId = postId;
    if (channel != null) result.channel = channel;
    return result;
  }

  RecordPostShareRequest._();

  factory RecordPostShareRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RecordPostShareRequest()..mergeFromBuffer(data, registry);
  factory RecordPostShareRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RecordPostShareRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RecordPostShareRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.engagement.v1'),
      createEmptyInstance: RecordPostShareRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'postId')
    ..aE<ShareChannel>(3, _omitFieldNames ? '' : 'channel',
        enumValues: ShareChannel.values)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RecordPostShareRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RecordPostShareRequest copyWith(
          void Function(RecordPostShareRequest) updates) =>
      super.copyWith((message) => updates(message as RecordPostShareRequest))
          as RecordPostShareRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use RecordPostShareRequest() / RecordPostShareRequest.new instead')
  static RecordPostShareRequest create() => RecordPostShareRequest._();
  static $pb.GeneratedMessage $_createMessage() => RecordPostShareRequest._();
  @$core.override
  RecordPostShareRequest createEmptyInstance() => RecordPostShareRequest._();
  @$core.pragma('dart2js:noInline')
  static RecordPostShareRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RecordPostShareRequest>(
          RecordPostShareRequest.$_createMessage);
  static RecordPostShareRequest? _defaultInstance;

  /// Validated (16-64 characters of [A-Za-z0-9_-]) but not stored; the (post_id, caller) pair is the record.
  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  /// The shared post; a REPOST id records a share of its original.
  @$pb.TagNumber(2)
  $core.String get postId => $_getSZ(1);
  @$pb.TagNumber(2)
  set postId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPostId() => $_has(1);
  @$pb.TagNumber(2)
  void clearPostId() => $_clearField(2);

  @$pb.TagNumber(3)
  ShareChannel get channel => $_getN(2);
  @$pb.TagNumber(3)
  set channel(ShareChannel value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasChannel() => $_has(2);
  @$pb.TagNumber(3)
  void clearChannel() => $_clearField(3);
}

class RecordImpressionsRequest extends $pb.GeneratedMessage {
  factory RecordImpressionsRequest({
    $core.String? idempotencyKey,
    $core.Iterable<$core.String>? postIds,
  }) {
    final result = RecordImpressionsRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (postIds != null) result.postIds.addAll(postIds);
    return result;
  }

  RecordImpressionsRequest._();

  factory RecordImpressionsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RecordImpressionsRequest()..mergeFromBuffer(data, registry);
  factory RecordImpressionsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RecordImpressionsRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RecordImpressionsRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.engagement.v1'),
      createEmptyInstance: RecordImpressionsRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..pPS(2, _omitFieldNames ? '' : 'postIds')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RecordImpressionsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RecordImpressionsRequest copyWith(
          void Function(RecordImpressionsRequest) updates) =>
      super.copyWith((message) => updates(message as RecordImpressionsRequest))
          as RecordImpressionsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use RecordImpressionsRequest() / RecordImpressionsRequest.new instead')
  static RecordImpressionsRequest create() => RecordImpressionsRequest._();
  static $pb.GeneratedMessage $_createMessage() => RecordImpressionsRequest._();
  @$core.override
  RecordImpressionsRequest createEmptyInstance() =>
      RecordImpressionsRequest._();
  @$core.pragma('dart2js:noInline')
  static RecordImpressionsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RecordImpressionsRequest>(
          RecordImpressionsRequest.$_createMessage);
  static RecordImpressionsRequest? _defaultInstance;

  /// Validated (16-64 characters of [A-Za-z0-9_-]) but not stored; the (caller, post, IST day) impression is the record.
  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  /// The posts the caller saw, 1 to 50 (duplicates merged); a REPOST id counts its original.
  @$pb.TagNumber(2)
  $pb.PbList<$core.String> get postIds => $_getList(1);
}

/// Empty on purpose: the answer never depends on what each id was (RecordImpressions).
class RecordImpressionsResponse extends $pb.GeneratedMessage {
  factory RecordImpressionsResponse() => RecordImpressionsResponse._();

  RecordImpressionsResponse._();

  factory RecordImpressionsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RecordImpressionsResponse()..mergeFromBuffer(data, registry);
  factory RecordImpressionsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RecordImpressionsResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RecordImpressionsResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.engagement.v1'),
      createEmptyInstance: RecordImpressionsResponse.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RecordImpressionsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RecordImpressionsResponse copyWith(
          void Function(RecordImpressionsResponse) updates) =>
      super.copyWith((message) => updates(message as RecordImpressionsResponse))
          as RecordImpressionsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use RecordImpressionsResponse() / RecordImpressionsResponse.new instead')
  static RecordImpressionsResponse create() => RecordImpressionsResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      RecordImpressionsResponse._();
  @$core.override
  RecordImpressionsResponse createEmptyInstance() =>
      RecordImpressionsResponse._();
  @$core.pragma('dart2js:noInline')
  static RecordImpressionsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RecordImpressionsResponse>(
          RecordImpressionsResponse.$_createMessage);
  static RecordImpressionsResponse? _defaultInstance;
}

class RecordPostShareResponse extends $pb.GeneratedMessage {
  factory RecordPostShareResponse({
    PostEngagement? engagement,
    $core.bool? counted,
  }) {
    final result = RecordPostShareResponse._();
    if (engagement != null) result.engagement = engagement;
    if (counted != null) result.counted = counted;
    return result;
  }

  RecordPostShareResponse._();

  factory RecordPostShareResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RecordPostShareResponse()..mergeFromBuffer(data, registry);
  factory RecordPostShareResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RecordPostShareResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RecordPostShareResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.engagement.v1'),
      createEmptyInstance: RecordPostShareResponse.$_createMessage)
    ..aOM<PostEngagement>(1, _omitFieldNames ? '' : 'engagement',
        subBuilder: PostEngagement.$_createMessage)
    ..aOB(2, _omitFieldNames ? '' : 'counted')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RecordPostShareResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RecordPostShareResponse copyWith(
          void Function(RecordPostShareResponse) updates) =>
      super.copyWith((message) => updates(message as RecordPostShareResponse))
          as RecordPostShareResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use RecordPostShareResponse() / RecordPostShareResponse.new instead')
  static RecordPostShareResponse create() => RecordPostShareResponse._();
  static $pb.GeneratedMessage $_createMessage() => RecordPostShareResponse._();
  @$core.override
  RecordPostShareResponse createEmptyInstance() => RecordPostShareResponse._();
  @$core.pragma('dart2js:noInline')
  static RecordPostShareResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RecordPostShareResponse>(
          RecordPostShareResponse.$_createMessage);
  static RecordPostShareResponse? _defaultInstance;

  /// The post (the original for a REPOST id) as the caller now sees it, share_count included. counted is true only
  /// when this call created the caller's marker.
  @$pb.TagNumber(1)
  PostEngagement get engagement => $_getN(0);
  @$pb.TagNumber(1)
  set engagement(PostEngagement value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasEngagement() => $_has(0);
  @$pb.TagNumber(1)
  void clearEngagement() => $_clearField(1);
  @$pb.TagNumber(1)
  PostEngagement ensureEngagement() => $_ensure(0);

  @$pb.TagNumber(2)
  $core.bool get counted => $_getBF(1);
  @$pb.TagNumber(2)
  set counted($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasCounted() => $_has(1);
  @$pb.TagNumber(2)
  void clearCounted() => $_clearField(2);
}

/// The post's engagement as the caller now sees it. Counts are the instance's best knowledge (the post doc read
/// plus this call's own change), so they may lag other users' concurrent actions by up to the 60 s cache TTL.
class PostEngagement extends $pb.GeneratedMessage {
  factory PostEngagement({
    $core.String? postId,
    $fixnum.Int64? likeCount,
    $fixnum.Int64? repostCount,
    $core.bool? likedByViewer,
    $core.bool? repostedByViewer,
    $fixnum.Int64? shareCount,
  }) {
    final result = PostEngagement._();
    if (postId != null) result.postId = postId;
    if (likeCount != null) result.likeCount = likeCount;
    if (repostCount != null) result.repostCount = repostCount;
    if (likedByViewer != null) result.likedByViewer = likedByViewer;
    if (repostedByViewer != null) result.repostedByViewer = repostedByViewer;
    if (shareCount != null) result.shareCount = shareCount;
    return result;
  }

  PostEngagement._();

  factory PostEngagement.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PostEngagement()..mergeFromBuffer(data, registry);
  factory PostEngagement.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PostEngagement()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PostEngagement',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.engagement.v1'),
      createEmptyInstance: PostEngagement.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'postId')
    ..aInt64(2, _omitFieldNames ? '' : 'likeCount')
    ..aInt64(3, _omitFieldNames ? '' : 'repostCount')
    ..aOB(4, _omitFieldNames ? '' : 'likedByViewer')
    ..aOB(5, _omitFieldNames ? '' : 'repostedByViewer')
    ..aInt64(6, _omitFieldNames ? '' : 'shareCount')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PostEngagement clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PostEngagement copyWith(void Function(PostEngagement) updates) =>
      super.copyWith((message) => updates(message as PostEngagement))
          as PostEngagement;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use PostEngagement() / PostEngagement.new instead')
  static PostEngagement create() => PostEngagement._();
  static $pb.GeneratedMessage $_createMessage() => PostEngagement._();
  @$core.override
  PostEngagement createEmptyInstance() => PostEngagement._();
  @$core.pragma('dart2js:noInline')
  static PostEngagement getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<PostEngagement>(
          PostEngagement.$_createMessage);
  static PostEngagement? _defaultInstance;

  /// The post the action applied to: the original when the request named a REPOST.
  @$pb.TagNumber(1)
  $core.String get postId => $_getSZ(0);
  @$pb.TagNumber(1)
  set postId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPostId() => $_has(0);
  @$pb.TagNumber(1)
  void clearPostId() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get likeCount => $_getI64(1);
  @$pb.TagNumber(2)
  set likeCount($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasLikeCount() => $_has(1);
  @$pb.TagNumber(2)
  void clearLikeCount() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get repostCount => $_getI64(2);
  @$pb.TagNumber(3)
  set repostCount($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasRepostCount() => $_has(2);
  @$pb.TagNumber(3)
  void clearRepostCount() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.bool get likedByViewer => $_getBF(3);
  @$pb.TagNumber(4)
  set likedByViewer($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasLikedByViewer() => $_has(3);
  @$pb.TagNumber(4)
  void clearLikedByViewer() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.bool get repostedByViewer => $_getBF(4);
  @$pb.TagNumber(5)
  set repostedByViewer($core.bool value) => $_setBool(4, value);
  @$pb.TagNumber(5)
  $core.bool hasRepostedByViewer() => $_has(4);
  @$pb.TagNumber(5)
  void clearRepostedByViewer() => $_clearField(5);

  /// posts/{id}.shareCount (Post.share_count), from the same post read as like_count and with the same staleness; plus
  /// this call's own change for RecordPostShare.
  @$pb.TagNumber(6)
  $fixnum.Int64 get shareCount => $_getI64(5);
  @$pb.TagNumber(6)
  set shareCount($fixnum.Int64 value) => $_setInt64(5, value);
  @$pb.TagNumber(6)
  $core.bool hasShareCount() => $_has(5);
  @$pb.TagNumber(6)
  void clearShareCount() => $_clearField(6);
}

class LikePostRequest extends $pb.GeneratedMessage {
  factory LikePostRequest({
    $core.String? idempotencyKey,
    $core.String? postId,
  }) {
    final result = LikePostRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (postId != null) result.postId = postId;
    return result;
  }

  LikePostRequest._();

  factory LikePostRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      LikePostRequest()..mergeFromBuffer(data, registry);
  factory LikePostRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      LikePostRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'LikePostRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.engagement.v1'),
      createEmptyInstance: LikePostRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'postId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  LikePostRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  LikePostRequest copyWith(void Function(LikePostRequest) updates) =>
      super.copyWith((message) => updates(message as LikePostRequest))
          as LikePostRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use LikePostRequest() / LikePostRequest.new instead')
  static LikePostRequest create() => LikePostRequest._();
  static $pb.GeneratedMessage $_createMessage() => LikePostRequest._();
  @$core.override
  LikePostRequest createEmptyInstance() => LikePostRequest._();
  @$core.pragma('dart2js:noInline')
  static LikePostRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<LikePostRequest>(
          LikePostRequest.$_createMessage);
  static LikePostRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get postId => $_getSZ(1);
  @$pb.TagNumber(2)
  set postId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPostId() => $_has(1);
  @$pb.TagNumber(2)
  void clearPostId() => $_clearField(2);
}

class LikePostResponse extends $pb.GeneratedMessage {
  factory LikePostResponse({
    PostEngagement? engagement,
  }) {
    final result = LikePostResponse._();
    if (engagement != null) result.engagement = engagement;
    return result;
  }

  LikePostResponse._();

  factory LikePostResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      LikePostResponse()..mergeFromBuffer(data, registry);
  factory LikePostResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      LikePostResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'LikePostResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.engagement.v1'),
      createEmptyInstance: LikePostResponse.$_createMessage)
    ..aOM<PostEngagement>(1, _omitFieldNames ? '' : 'engagement',
        subBuilder: PostEngagement.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  LikePostResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  LikePostResponse copyWith(void Function(LikePostResponse) updates) =>
      super.copyWith((message) => updates(message as LikePostResponse))
          as LikePostResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use LikePostResponse() / LikePostResponse.new instead')
  static LikePostResponse create() => LikePostResponse._();
  static $pb.GeneratedMessage $_createMessage() => LikePostResponse._();
  @$core.override
  LikePostResponse createEmptyInstance() => LikePostResponse._();
  @$core.pragma('dart2js:noInline')
  static LikePostResponse getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<LikePostResponse>(
          LikePostResponse.$_createMessage);
  static LikePostResponse? _defaultInstance;

  @$pb.TagNumber(1)
  PostEngagement get engagement => $_getN(0);
  @$pb.TagNumber(1)
  set engagement(PostEngagement value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasEngagement() => $_has(0);
  @$pb.TagNumber(1)
  void clearEngagement() => $_clearField(1);
  @$pb.TagNumber(1)
  PostEngagement ensureEngagement() => $_ensure(0);
}

class UnlikePostRequest extends $pb.GeneratedMessage {
  factory UnlikePostRequest({
    $core.String? idempotencyKey,
    $core.String? postId,
  }) {
    final result = UnlikePostRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (postId != null) result.postId = postId;
    return result;
  }

  UnlikePostRequest._();

  factory UnlikePostRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UnlikePostRequest()..mergeFromBuffer(data, registry);
  factory UnlikePostRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UnlikePostRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'UnlikePostRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.engagement.v1'),
      createEmptyInstance: UnlikePostRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'postId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UnlikePostRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UnlikePostRequest copyWith(void Function(UnlikePostRequest) updates) =>
      super.copyWith((message) => updates(message as UnlikePostRequest))
          as UnlikePostRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use UnlikePostRequest() / UnlikePostRequest.new instead')
  static UnlikePostRequest create() => UnlikePostRequest._();
  static $pb.GeneratedMessage $_createMessage() => UnlikePostRequest._();
  @$core.override
  UnlikePostRequest createEmptyInstance() => UnlikePostRequest._();
  @$core.pragma('dart2js:noInline')
  static UnlikePostRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<UnlikePostRequest>(
          UnlikePostRequest.$_createMessage);
  static UnlikePostRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get postId => $_getSZ(1);
  @$pb.TagNumber(2)
  set postId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPostId() => $_has(1);
  @$pb.TagNumber(2)
  void clearPostId() => $_clearField(2);
}

class UnlikePostResponse extends $pb.GeneratedMessage {
  factory UnlikePostResponse({
    PostEngagement? engagement,
  }) {
    final result = UnlikePostResponse._();
    if (engagement != null) result.engagement = engagement;
    return result;
  }

  UnlikePostResponse._();

  factory UnlikePostResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UnlikePostResponse()..mergeFromBuffer(data, registry);
  factory UnlikePostResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UnlikePostResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'UnlikePostResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.engagement.v1'),
      createEmptyInstance: UnlikePostResponse.$_createMessage)
    ..aOM<PostEngagement>(1, _omitFieldNames ? '' : 'engagement',
        subBuilder: PostEngagement.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UnlikePostResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UnlikePostResponse copyWith(void Function(UnlikePostResponse) updates) =>
      super.copyWith((message) => updates(message as UnlikePostResponse))
          as UnlikePostResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use UnlikePostResponse() / UnlikePostResponse.new instead')
  static UnlikePostResponse create() => UnlikePostResponse._();
  static $pb.GeneratedMessage $_createMessage() => UnlikePostResponse._();
  @$core.override
  UnlikePostResponse createEmptyInstance() => UnlikePostResponse._();
  @$core.pragma('dart2js:noInline')
  static UnlikePostResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<UnlikePostResponse>(
          UnlikePostResponse.$_createMessage);
  static UnlikePostResponse? _defaultInstance;

  @$pb.TagNumber(1)
  PostEngagement get engagement => $_getN(0);
  @$pb.TagNumber(1)
  set engagement(PostEngagement value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasEngagement() => $_has(0);
  @$pb.TagNumber(1)
  void clearEngagement() => $_clearField(1);
  @$pb.TagNumber(1)
  PostEngagement ensureEngagement() => $_ensure(0);
}

class RepostPostRequest extends $pb.GeneratedMessage {
  factory RepostPostRequest({
    $core.String? idempotencyKey,
    $core.String? postId,
  }) {
    final result = RepostPostRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (postId != null) result.postId = postId;
    return result;
  }

  RepostPostRequest._();

  factory RepostPostRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RepostPostRequest()..mergeFromBuffer(data, registry);
  factory RepostPostRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RepostPostRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RepostPostRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.engagement.v1'),
      createEmptyInstance: RepostPostRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'postId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RepostPostRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RepostPostRequest copyWith(void Function(RepostPostRequest) updates) =>
      super.copyWith((message) => updates(message as RepostPostRequest))
          as RepostPostRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use RepostPostRequest() / RepostPostRequest.new instead')
  static RepostPostRequest create() => RepostPostRequest._();
  static $pb.GeneratedMessage $_createMessage() => RepostPostRequest._();
  @$core.override
  RepostPostRequest createEmptyInstance() => RepostPostRequest._();
  @$core.pragma('dart2js:noInline')
  static RepostPostRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<RepostPostRequest>(
          RepostPostRequest.$_createMessage);
  static RepostPostRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get postId => $_getSZ(1);
  @$pb.TagNumber(2)
  set postId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPostId() => $_has(1);
  @$pb.TagNumber(2)
  void clearPostId() => $_clearField(2);
}

class RepostPostResponse extends $pb.GeneratedMessage {
  factory RepostPostResponse({
    PostEngagement? engagement,
    $core.String? repostPostId,
  }) {
    final result = RepostPostResponse._();
    if (engagement != null) result.engagement = engagement;
    if (repostPostId != null) result.repostPostId = repostPostId;
    return result;
  }

  RepostPostResponse._();

  factory RepostPostResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RepostPostResponse()..mergeFromBuffer(data, registry);
  factory RepostPostResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RepostPostResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RepostPostResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.engagement.v1'),
      createEmptyInstance: RepostPostResponse.$_createMessage)
    ..aOM<PostEngagement>(1, _omitFieldNames ? '' : 'engagement',
        subBuilder: PostEngagement.$_createMessage)
    ..aOS(2, _omitFieldNames ? '' : 'repostPostId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RepostPostResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RepostPostResponse copyWith(void Function(RepostPostResponse) updates) =>
      super.copyWith((message) => updates(message as RepostPostResponse))
          as RepostPostResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use RepostPostResponse() / RepostPostResponse.new instead')
  static RepostPostResponse create() => RepostPostResponse._();
  static $pb.GeneratedMessage $_createMessage() => RepostPostResponse._();
  @$core.override
  RepostPostResponse createEmptyInstance() => RepostPostResponse._();
  @$core.pragma('dart2js:noInline')
  static RepostPostResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RepostPostResponse>(
          RepostPostResponse.$_createMessage);
  static RepostPostResponse? _defaultInstance;

  @$pb.TagNumber(1)
  PostEngagement get engagement => $_getN(0);
  @$pb.TagNumber(1)
  set engagement(PostEngagement value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasEngagement() => $_has(0);
  @$pb.TagNumber(1)
  void clearEngagement() => $_clearField(1);
  @$pb.TagNumber(1)
  PostEngagement ensureEngagement() => $_ensure(0);

  /// The REPOST post doc created for (or already existing for) this repost; DeletePost on it has the same effect
  /// as UndoRepost.
  @$pb.TagNumber(2)
  $core.String get repostPostId => $_getSZ(1);
  @$pb.TagNumber(2)
  set repostPostId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasRepostPostId() => $_has(1);
  @$pb.TagNumber(2)
  void clearRepostPostId() => $_clearField(2);
}

class UndoRepostRequest extends $pb.GeneratedMessage {
  factory UndoRepostRequest({
    $core.String? idempotencyKey,
    $core.String? postId,
  }) {
    final result = UndoRepostRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (postId != null) result.postId = postId;
    return result;
  }

  UndoRepostRequest._();

  factory UndoRepostRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UndoRepostRequest()..mergeFromBuffer(data, registry);
  factory UndoRepostRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UndoRepostRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'UndoRepostRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.engagement.v1'),
      createEmptyInstance: UndoRepostRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'postId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UndoRepostRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UndoRepostRequest copyWith(void Function(UndoRepostRequest) updates) =>
      super.copyWith((message) => updates(message as UndoRepostRequest))
          as UndoRepostRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use UndoRepostRequest() / UndoRepostRequest.new instead')
  static UndoRepostRequest create() => UndoRepostRequest._();
  static $pb.GeneratedMessage $_createMessage() => UndoRepostRequest._();
  @$core.override
  UndoRepostRequest createEmptyInstance() => UndoRepostRequest._();
  @$core.pragma('dart2js:noInline')
  static UndoRepostRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<UndoRepostRequest>(
          UndoRepostRequest.$_createMessage);
  static UndoRepostRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get postId => $_getSZ(1);
  @$pb.TagNumber(2)
  set postId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPostId() => $_has(1);
  @$pb.TagNumber(2)
  void clearPostId() => $_clearField(2);
}

class UndoRepostResponse extends $pb.GeneratedMessage {
  factory UndoRepostResponse({
    PostEngagement? engagement,
  }) {
    final result = UndoRepostResponse._();
    if (engagement != null) result.engagement = engagement;
    return result;
  }

  UndoRepostResponse._();

  factory UndoRepostResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UndoRepostResponse()..mergeFromBuffer(data, registry);
  factory UndoRepostResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UndoRepostResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'UndoRepostResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.engagement.v1'),
      createEmptyInstance: UndoRepostResponse.$_createMessage)
    ..aOM<PostEngagement>(1, _omitFieldNames ? '' : 'engagement',
        subBuilder: PostEngagement.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UndoRepostResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UndoRepostResponse copyWith(void Function(UndoRepostResponse) updates) =>
      super.copyWith((message) => updates(message as UndoRepostResponse))
          as UndoRepostResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use UndoRepostResponse() / UndoRepostResponse.new instead')
  static UndoRepostResponse create() => UndoRepostResponse._();
  static $pb.GeneratedMessage $_createMessage() => UndoRepostResponse._();
  @$core.override
  UndoRepostResponse createEmptyInstance() => UndoRepostResponse._();
  @$core.pragma('dart2js:noInline')
  static UndoRepostResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<UndoRepostResponse>(
          UndoRepostResponse.$_createMessage);
  static UndoRepostResponse? _defaultInstance;

  @$pb.TagNumber(1)
  PostEngagement get engagement => $_getN(0);
  @$pb.TagNumber(1)
  set engagement(PostEngagement value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasEngagement() => $_has(0);
  @$pb.TagNumber(1)
  void clearEngagement() => $_clearField(1);
  @$pb.TagNumber(1)
  PostEngagement ensureEngagement() => $_ensure(0);
}

/// The caller's bookmark state of one post after AddBookmark or RemoveBookmark.
class BookmarkState extends $pb.GeneratedMessage {
  factory BookmarkState({
    $core.String? postId,
    $core.bool? bookmarked,
  }) {
    final result = BookmarkState._();
    if (postId != null) result.postId = postId;
    if (bookmarked != null) result.bookmarked = bookmarked;
    return result;
  }

  BookmarkState._();

  factory BookmarkState.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      BookmarkState()..mergeFromBuffer(data, registry);
  factory BookmarkState.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      BookmarkState()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'BookmarkState',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.engagement.v1'),
      createEmptyInstance: BookmarkState.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'postId')
    ..aOB(2, _omitFieldNames ? '' : 'bookmarked')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  BookmarkState clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  BookmarkState copyWith(void Function(BookmarkState) updates) =>
      super.copyWith((message) => updates(message as BookmarkState))
          as BookmarkState;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use BookmarkState() / BookmarkState.new instead')
  static BookmarkState create() => BookmarkState._();
  static $pb.GeneratedMessage $_createMessage() => BookmarkState._();
  @$core.override
  BookmarkState createEmptyInstance() => BookmarkState._();
  @$core.pragma('dart2js:noInline')
  static BookmarkState getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<BookmarkState>(
          BookmarkState.$_createMessage);
  static BookmarkState? _defaultInstance;

  /// The post the action applied to: the original when AddBookmark named a REPOST. Pass this id to RemoveBookmark.
  @$pb.TagNumber(1)
  $core.String get postId => $_getSZ(0);
  @$pb.TagNumber(1)
  set postId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPostId() => $_has(0);
  @$pb.TagNumber(1)
  void clearPostId() => $_clearField(1);

  /// True after AddBookmark (including a post that was already bookmarked), false after RemoveBookmark.
  @$pb.TagNumber(2)
  $core.bool get bookmarked => $_getBF(1);
  @$pb.TagNumber(2)
  set bookmarked($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasBookmarked() => $_has(1);
  @$pb.TagNumber(2)
  void clearBookmarked() => $_clearField(2);
}

class AddBookmarkRequest extends $pb.GeneratedMessage {
  factory AddBookmarkRequest({
    $core.String? idempotencyKey,
    $core.String? postId,
  }) {
    final result = AddBookmarkRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (postId != null) result.postId = postId;
    return result;
  }

  AddBookmarkRequest._();

  factory AddBookmarkRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AddBookmarkRequest()..mergeFromBuffer(data, registry);
  factory AddBookmarkRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AddBookmarkRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AddBookmarkRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.engagement.v1'),
      createEmptyInstance: AddBookmarkRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'postId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AddBookmarkRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AddBookmarkRequest copyWith(void Function(AddBookmarkRequest) updates) =>
      super.copyWith((message) => updates(message as AddBookmarkRequest))
          as AddBookmarkRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use AddBookmarkRequest() / AddBookmarkRequest.new instead')
  static AddBookmarkRequest create() => AddBookmarkRequest._();
  static $pb.GeneratedMessage $_createMessage() => AddBookmarkRequest._();
  @$core.override
  AddBookmarkRequest createEmptyInstance() => AddBookmarkRequest._();
  @$core.pragma('dart2js:noInline')
  static AddBookmarkRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<AddBookmarkRequest>(
          AddBookmarkRequest.$_createMessage);
  static AddBookmarkRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get postId => $_getSZ(1);
  @$pb.TagNumber(2)
  set postId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPostId() => $_has(1);
  @$pb.TagNumber(2)
  void clearPostId() => $_clearField(2);
}

class AddBookmarkResponse extends $pb.GeneratedMessage {
  factory AddBookmarkResponse({
    BookmarkState? state,
  }) {
    final result = AddBookmarkResponse._();
    if (state != null) result.state = state;
    return result;
  }

  AddBookmarkResponse._();

  factory AddBookmarkResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AddBookmarkResponse()..mergeFromBuffer(data, registry);
  factory AddBookmarkResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AddBookmarkResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AddBookmarkResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.engagement.v1'),
      createEmptyInstance: AddBookmarkResponse.$_createMessage)
    ..aOM<BookmarkState>(1, _omitFieldNames ? '' : 'state',
        subBuilder: BookmarkState.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AddBookmarkResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AddBookmarkResponse copyWith(void Function(AddBookmarkResponse) updates) =>
      super.copyWith((message) => updates(message as AddBookmarkResponse))
          as AddBookmarkResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use AddBookmarkResponse() / AddBookmarkResponse.new instead')
  static AddBookmarkResponse create() => AddBookmarkResponse._();
  static $pb.GeneratedMessage $_createMessage() => AddBookmarkResponse._();
  @$core.override
  AddBookmarkResponse createEmptyInstance() => AddBookmarkResponse._();
  @$core.pragma('dart2js:noInline')
  static AddBookmarkResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<AddBookmarkResponse>(
          AddBookmarkResponse.$_createMessage);
  static AddBookmarkResponse? _defaultInstance;

  @$pb.TagNumber(1)
  BookmarkState get state => $_getN(0);
  @$pb.TagNumber(1)
  set state(BookmarkState value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasState() => $_has(0);
  @$pb.TagNumber(1)
  void clearState() => $_clearField(1);
  @$pb.TagNumber(1)
  BookmarkState ensureState() => $_ensure(0);
}

class RemoveBookmarkRequest extends $pb.GeneratedMessage {
  factory RemoveBookmarkRequest({
    $core.String? idempotencyKey,
    $core.String? postId,
  }) {
    final result = RemoveBookmarkRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (postId != null) result.postId = postId;
    return result;
  }

  RemoveBookmarkRequest._();

  factory RemoveBookmarkRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RemoveBookmarkRequest()..mergeFromBuffer(data, registry);
  factory RemoveBookmarkRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RemoveBookmarkRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RemoveBookmarkRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.engagement.v1'),
      createEmptyInstance: RemoveBookmarkRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'postId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RemoveBookmarkRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RemoveBookmarkRequest copyWith(
          void Function(RemoveBookmarkRequest) updates) =>
      super.copyWith((message) => updates(message as RemoveBookmarkRequest))
          as RemoveBookmarkRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use RemoveBookmarkRequest() / RemoveBookmarkRequest.new instead')
  static RemoveBookmarkRequest create() => RemoveBookmarkRequest._();
  static $pb.GeneratedMessage $_createMessage() => RemoveBookmarkRequest._();
  @$core.override
  RemoveBookmarkRequest createEmptyInstance() => RemoveBookmarkRequest._();
  @$core.pragma('dart2js:noInline')
  static RemoveBookmarkRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RemoveBookmarkRequest>(
          RemoveBookmarkRequest.$_createMessage);
  static RemoveBookmarkRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  /// The original post id (BookmarkState.post_id), never a REPOST id.
  @$pb.TagNumber(2)
  $core.String get postId => $_getSZ(1);
  @$pb.TagNumber(2)
  set postId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPostId() => $_has(1);
  @$pb.TagNumber(2)
  void clearPostId() => $_clearField(2);
}

class RemoveBookmarkResponse extends $pb.GeneratedMessage {
  factory RemoveBookmarkResponse({
    BookmarkState? state,
  }) {
    final result = RemoveBookmarkResponse._();
    if (state != null) result.state = state;
    return result;
  }

  RemoveBookmarkResponse._();

  factory RemoveBookmarkResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RemoveBookmarkResponse()..mergeFromBuffer(data, registry);
  factory RemoveBookmarkResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RemoveBookmarkResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RemoveBookmarkResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.engagement.v1'),
      createEmptyInstance: RemoveBookmarkResponse.$_createMessage)
    ..aOM<BookmarkState>(1, _omitFieldNames ? '' : 'state',
        subBuilder: BookmarkState.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RemoveBookmarkResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RemoveBookmarkResponse copyWith(
          void Function(RemoveBookmarkResponse) updates) =>
      super.copyWith((message) => updates(message as RemoveBookmarkResponse))
          as RemoveBookmarkResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use RemoveBookmarkResponse() / RemoveBookmarkResponse.new instead')
  static RemoveBookmarkResponse create() => RemoveBookmarkResponse._();
  static $pb.GeneratedMessage $_createMessage() => RemoveBookmarkResponse._();
  @$core.override
  RemoveBookmarkResponse createEmptyInstance() => RemoveBookmarkResponse._();
  @$core.pragma('dart2js:noInline')
  static RemoveBookmarkResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RemoveBookmarkResponse>(
          RemoveBookmarkResponse.$_createMessage);
  static RemoveBookmarkResponse? _defaultInstance;

  @$pb.TagNumber(1)
  BookmarkState get state => $_getN(0);
  @$pb.TagNumber(1)
  set state(BookmarkState value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasState() => $_has(0);
  @$pb.TagNumber(1)
  void clearState() => $_clearField(1);
  @$pb.TagNumber(1)
  BookmarkState ensureState() => $_ensure(0);
}

class ListBookmarksRequest extends $pb.GeneratedMessage {
  factory ListBookmarksRequest({
    $core.int? pageSize,
    $core.String? pageToken,
  }) {
    final result = ListBookmarksRequest._();
    if (pageSize != null) result.pageSize = pageSize;
    if (pageToken != null) result.pageToken = pageToken;
    return result;
  }

  ListBookmarksRequest._();

  factory ListBookmarksRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListBookmarksRequest()..mergeFromBuffer(data, registry);
  factory ListBookmarksRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListBookmarksRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListBookmarksRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.engagement.v1'),
      createEmptyInstance: ListBookmarksRequest.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'pageSize')
    ..aOS(2, _omitFieldNames ? '' : 'pageToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListBookmarksRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListBookmarksRequest copyWith(void Function(ListBookmarksRequest) updates) =>
      super.copyWith((message) => updates(message as ListBookmarksRequest))
          as ListBookmarksRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListBookmarksRequest() / ListBookmarksRequest.new instead')
  static ListBookmarksRequest create() => ListBookmarksRequest._();
  static $pb.GeneratedMessage $_createMessage() => ListBookmarksRequest._();
  @$core.override
  ListBookmarksRequest createEmptyInstance() => ListBookmarksRequest._();
  @$core.pragma('dart2js:noInline')
  static ListBookmarksRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListBookmarksRequest>(
          ListBookmarksRequest.$_createMessage);
  static ListBookmarksRequest? _defaultInstance;

  /// 0 => 20, max 50 (clamped).
  @$pb.TagNumber(1)
  $core.int get pageSize => $_getIZ(0);
  @$pb.TagNumber(1)
  set pageSize($core.int value) => $_setSignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPageSize() => $_has(0);
  @$pb.TagNumber(1)
  void clearPageSize() => $_clearField(1);

  /// Opaque, bound to the caller. Empty => the first page (most recently bookmarked).
  @$pb.TagNumber(2)
  $core.String get pageToken => $_getSZ(1);
  @$pb.TagNumber(2)
  set pageToken($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPageToken() => $_has(1);
  @$pb.TagNumber(2)
  void clearPageToken() => $_clearField(2);
}

/// One saved post as the caller sees it now.
class Bookmark extends $pb.GeneratedMessage {
  factory Bookmark({
    $0.PostView? post,
    $1.Timestamp? bookmarkedAt,
  }) {
    final result = Bookmark._();
    if (post != null) result.post = post;
    if (bookmarkedAt != null) result.bookmarkedAt = bookmarkedAt;
    return result;
  }

  Bookmark._();

  factory Bookmark.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Bookmark()..mergeFromBuffer(data, registry);
  factory Bookmark.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Bookmark()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Bookmark',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.engagement.v1'),
      createEmptyInstance: Bookmark.$_createMessage)
    ..aOM<$0.PostView>(1, _omitFieldNames ? '' : 'post',
        subBuilder: $0.PostView.$_createMessage)
    ..aOM<$1.Timestamp>(2, _omitFieldNames ? '' : 'bookmarkedAt',
        subBuilder: $1.Timestamp.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Bookmark clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Bookmark copyWith(void Function(Bookmark) updates) =>
      super.copyWith((message) => updates(message as Bookmark)) as Bookmark;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Bookmark() / Bookmark.new instead')
  static Bookmark create() => Bookmark._();
  static $pb.GeneratedMessage $_createMessage() => Bookmark._();
  @$core.override
  Bookmark createEmptyInstance() => Bookmark._();
  @$core.pragma('dart2js:noInline')
  static Bookmark getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Bookmark>(Bookmark.$_createMessage);
  static Bookmark? _defaultInstance;

  /// The live post (never a stored copy), with the caller's viewer flags.
  @$pb.TagNumber(1)
  $0.PostView get post => $_getN(0);
  @$pb.TagNumber(1)
  set post($0.PostView value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasPost() => $_has(0);
  @$pb.TagNumber(1)
  void clearPost() => $_clearField(1);
  @$pb.TagNumber(1)
  $0.PostView ensurePost() => $_ensure(0);

  /// When the caller bookmarked it (server time); the list order.
  @$pb.TagNumber(2)
  $1.Timestamp get bookmarkedAt => $_getN(1);
  @$pb.TagNumber(2)
  set bookmarkedAt($1.Timestamp value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasBookmarkedAt() => $_has(1);
  @$pb.TagNumber(2)
  void clearBookmarkedAt() => $_clearField(2);
  @$pb.TagNumber(2)
  $1.Timestamp ensureBookmarkedAt() => $_ensure(1);
}

class ListBookmarksResponse extends $pb.GeneratedMessage {
  factory ListBookmarksResponse({
    $core.Iterable<Bookmark>? bookmarks,
    $core.String? nextPageToken,
  }) {
    final result = ListBookmarksResponse._();
    if (bookmarks != null) result.bookmarks.addAll(bookmarks);
    if (nextPageToken != null) result.nextPageToken = nextPageToken;
    return result;
  }

  ListBookmarksResponse._();

  factory ListBookmarksResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListBookmarksResponse()..mergeFromBuffer(data, registry);
  factory ListBookmarksResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListBookmarksResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListBookmarksResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.engagement.v1'),
      createEmptyInstance: ListBookmarksResponse.$_createMessage)
    ..pPM<Bookmark>(1, _omitFieldNames ? '' : 'bookmarks',
        subBuilder: Bookmark.$_createMessage)
    ..aOS(2, _omitFieldNames ? '' : 'nextPageToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListBookmarksResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListBookmarksResponse copyWith(
          void Function(ListBookmarksResponse) updates) =>
      super.copyWith((message) => updates(message as ListBookmarksResponse))
          as ListBookmarksResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListBookmarksResponse() / ListBookmarksResponse.new instead')
  static ListBookmarksResponse create() => ListBookmarksResponse._();
  static $pb.GeneratedMessage $_createMessage() => ListBookmarksResponse._();
  @$core.override
  ListBookmarksResponse createEmptyInstance() => ListBookmarksResponse._();
  @$core.pragma('dart2js:noInline')
  static ListBookmarksResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListBookmarksResponse>(
          ListBookmarksResponse.$_createMessage);
  static ListBookmarksResponse? _defaultInstance;

  /// Most recently bookmarked first. May be shorter than page_size (rows dropped after the read, see ListBookmarks).
  @$pb.TagNumber(1)
  $pb.PbList<Bookmark> get bookmarks => $_getList(0);

  /// "" => no more bookmarks.
  @$pb.TagNumber(2)
  $core.String get nextPageToken => $_getSZ(1);
  @$pb.TagNumber(2)
  set nextPageToken($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasNextPageToken() => $_has(1);
  @$pb.TagNumber(2)
  void clearNextPageToken() => $_clearField(2);
}

class ListLikedPostsRequest extends $pb.GeneratedMessage {
  factory ListLikedPostsRequest({
    $core.int? pageSize,
    $core.String? pageToken,
  }) {
    final result = ListLikedPostsRequest._();
    if (pageSize != null) result.pageSize = pageSize;
    if (pageToken != null) result.pageToken = pageToken;
    return result;
  }

  ListLikedPostsRequest._();

  factory ListLikedPostsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListLikedPostsRequest()..mergeFromBuffer(data, registry);
  factory ListLikedPostsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListLikedPostsRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListLikedPostsRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.engagement.v1'),
      createEmptyInstance: ListLikedPostsRequest.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'pageSize')
    ..aOS(2, _omitFieldNames ? '' : 'pageToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListLikedPostsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListLikedPostsRequest copyWith(
          void Function(ListLikedPostsRequest) updates) =>
      super.copyWith((message) => updates(message as ListLikedPostsRequest))
          as ListLikedPostsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListLikedPostsRequest() / ListLikedPostsRequest.new instead')
  static ListLikedPostsRequest create() => ListLikedPostsRequest._();
  static $pb.GeneratedMessage $_createMessage() => ListLikedPostsRequest._();
  @$core.override
  ListLikedPostsRequest createEmptyInstance() => ListLikedPostsRequest._();
  @$core.pragma('dart2js:noInline')
  static ListLikedPostsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListLikedPostsRequest>(
          ListLikedPostsRequest.$_createMessage);
  static ListLikedPostsRequest? _defaultInstance;

  /// 0 => 20, max 50 (clamped).
  @$pb.TagNumber(1)
  $core.int get pageSize => $_getIZ(0);
  @$pb.TagNumber(1)
  set pageSize($core.int value) => $_setSignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPageSize() => $_has(0);
  @$pb.TagNumber(1)
  void clearPageSize() => $_clearField(1);

  /// Opaque, bound to the caller, 24 h TTL. Empty => the first page (most recently liked).
  @$pb.TagNumber(2)
  $core.String get pageToken => $_getSZ(1);
  @$pb.TagNumber(2)
  set pageToken($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPageToken() => $_has(1);
  @$pb.TagNumber(2)
  void clearPageToken() => $_clearField(2);
}

class ListLikedPostsResponse extends $pb.GeneratedMessage {
  factory ListLikedPostsResponse({
    $core.Iterable<$0.PostView>? posts,
    $core.String? nextPageToken,
  }) {
    final result = ListLikedPostsResponse._();
    if (posts != null) result.posts.addAll(posts);
    if (nextPageToken != null) result.nextPageToken = nextPageToken;
    return result;
  }

  ListLikedPostsResponse._();

  factory ListLikedPostsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListLikedPostsResponse()..mergeFromBuffer(data, registry);
  factory ListLikedPostsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListLikedPostsResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListLikedPostsResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.engagement.v1'),
      createEmptyInstance: ListLikedPostsResponse.$_createMessage)
    ..pPM<$0.PostView>(1, _omitFieldNames ? '' : 'posts',
        subBuilder: $0.PostView.$_createMessage)
    ..aOS(2, _omitFieldNames ? '' : 'nextPageToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListLikedPostsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListLikedPostsResponse copyWith(
          void Function(ListLikedPostsResponse) updates) =>
      super.copyWith((message) => updates(message as ListLikedPostsResponse))
          as ListLikedPostsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListLikedPostsResponse() / ListLikedPostsResponse.new instead')
  static ListLikedPostsResponse create() => ListLikedPostsResponse._();
  static $pb.GeneratedMessage $_createMessage() => ListLikedPostsResponse._();
  @$core.override
  ListLikedPostsResponse createEmptyInstance() => ListLikedPostsResponse._();
  @$core.pragma('dart2js:noInline')
  static ListLikedPostsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListLikedPostsResponse>(
          ListLikedPostsResponse.$_createMessage);
  static ListLikedPostsResponse? _defaultInstance;

  /// Most recently liked first; the live posts with the caller's viewer flags. May be shorter than page_size (rows
  /// dropped after the read, see ListLikedPosts).
  @$pb.TagNumber(1)
  $pb.PbList<$0.PostView> get posts => $_getList(0);

  /// "" => no more likes.
  @$pb.TagNumber(2)
  $core.String get nextPageToken => $_getSZ(1);
  @$pb.TagNumber(2)
  set nextPageToken($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasNextPageToken() => $_has(1);
  @$pb.TagNumber(2)
  void clearNextPageToken() => $_clearField(2);
}

class VotePollRequest extends $pb.GeneratedMessage {
  factory VotePollRequest({
    $core.String? idempotencyKey,
    $core.String? postId,
    $core.int? choiceIndex,
    $core.int? expectedChoice,
  }) {
    final result = VotePollRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (postId != null) result.postId = postId;
    if (choiceIndex != null) result.choiceIndex = choiceIndex;
    if (expectedChoice != null) result.expectedChoice = expectedChoice;
    return result;
  }

  VotePollRequest._();

  factory VotePollRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      VotePollRequest()..mergeFromBuffer(data, registry);
  factory VotePollRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      VotePollRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'VotePollRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.engagement.v1'),
      createEmptyInstance: VotePollRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'postId')
    ..aI(3, _omitFieldNames ? '' : 'choiceIndex')
    ..aI(4, _omitFieldNames ? '' : 'expectedChoice')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  VotePollRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  VotePollRequest copyWith(void Function(VotePollRequest) updates) =>
      super.copyWith((message) => updates(message as VotePollRequest))
          as VotePollRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use VotePollRequest() / VotePollRequest.new instead')
  static VotePollRequest create() => VotePollRequest._();
  static $pb.GeneratedMessage $_createMessage() => VotePollRequest._();
  @$core.override
  VotePollRequest createEmptyInstance() => VotePollRequest._();
  @$core.pragma('dart2js:noInline')
  static VotePollRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<VotePollRequest>(
          VotePollRequest.$_createMessage);
  static VotePollRequest? _defaultInstance;

  /// Validated (16-64 characters of [A-Za-z0-9_-]) but not stored; one key per tap: reuse it
  /// only to retry that tap, and use a new key for every new tap.
  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  /// The post with the poll; a REPOST id votes in its original.
  @$pb.TagNumber(2)
  $core.String get postId => $_getSZ(1);
  @$pb.TagNumber(2)
  set postId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPostId() => $_has(1);
  @$pb.TagNumber(2)
  void clearPostId() => $_clearField(2);

  /// 0-based index into Poll.choices.
  @$pb.TagNumber(3)
  $core.int get choiceIndex => $_getIZ(2);
  @$pb.TagNumber(3)
  set choiceIndex($core.int value) => $_setSignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasChoiceIndex() => $_has(2);
  @$pb.TagNumber(3)
  void clearChoiceIndex() => $_clearField(3);

  /// Compare-and-set for a vote change. 0 = "I hold no vote, as far as I know"; 1-4 = the
  /// caller's current vote as choice index + 1, i.e. the viewer_poll_choice the client is rendering. A change to another
  /// choice applies only when this equals the stored vote; otherwise ALREADY_VOTED. Older clients send 0 and keep the
  /// behaviour before the amendment.
  @$pb.TagNumber(4)
  $core.int get expectedChoice => $_getIZ(3);
  @$pb.TagNumber(4)
  set expectedChoice($core.int value) => $_setSignedInt32(3, value);
  @$pb.TagNumber(4)
  $core.bool hasExpectedChoice() => $_has(3);
  @$pb.TagNumber(4)
  void clearExpectedChoice() => $_clearField(4);
}

class VotePollResponse extends $pb.GeneratedMessage {
  factory VotePollResponse({
    $0.PostView? post,
  }) {
    final result = VotePollResponse._();
    if (post != null) result.post = post;
    return result;
  }

  VotePollResponse._();

  factory VotePollResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      VotePollResponse()..mergeFromBuffer(data, registry);
  factory VotePollResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      VotePollResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'VotePollResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.engagement.v1'),
      createEmptyInstance: VotePollResponse.$_createMessage)
    ..aOM<$0.PostView>(1, _omitFieldNames ? '' : 'post',
        subBuilder: $0.PostView.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  VotePollResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  VotePollResponse copyWith(void Function(VotePollResponse) updates) =>
      super.copyWith((message) => updates(message as VotePollResponse))
          as VotePollResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use VotePollResponse() / VotePollResponse.new instead')
  static VotePollResponse create() => VotePollResponse._();
  static $pb.GeneratedMessage $_createMessage() => VotePollResponse._();
  @$core.override
  VotePollResponse createEmptyInstance() => VotePollResponse._();
  @$core.pragma('dart2js:noInline')
  static VotePollResponse getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<VotePollResponse>(
          VotePollResponse.$_createMessage);
  static VotePollResponse? _defaultInstance;

  /// The poll's post (the original when post_id named a REPOST) as the caller now sees it: results visible, the
  /// committed counts and viewer_poll_choice set.
  @$pb.TagNumber(1)
  $0.PostView get post => $_getN(0);
  @$pb.TagNumber(1)
  set post($0.PostView value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasPost() => $_has(0);
  @$pb.TagNumber(1)
  void clearPost() => $_clearField(1);
  @$pb.TagNumber(1)
  $0.PostView ensurePost() => $_ensure(0);
}

class EngagementServiceApi {
  final $pb.RpcClient _client;

  EngagementServiceApi(this._client);

  /// Like a post. Idempotent: liking a liked post succeeds and writes nothing. No daily quota: the per-user bucket
  /// RATE_LIMIT_LIKES_PER_MIN (30/min, shared with unlike and repost) is the only limit.
  /// One transaction: writes likes/{id} (Create; AlreadyExists at commit is the replay),
  /// posts/{id}.likeCount (Increment), userLikes/{uid} (ArrayUnion; trimmed to the newest 1,000 by a separate
  /// best-effort write).
  $async.Future<LikePostResponse> likePost(
          $pb.ClientContext? ctx, LikePostRequest request) =>
      _client.invoke<LikePostResponse>(
          ctx, 'EngagementService', 'LikePost', request, LikePostResponse());

  /// Remove a like. Idempotent: not liked => success and writes nothing. Needs no visibility check (a user can always
  /// retract), so a post that became invisible or was deleted can still be unliked.
  /// One batch: Delete likes/{id} (Exists precondition), posts/{id}.likeCount (Increment -1, skipped when the post
  /// is gone) and userLikes/{uid} (ArrayRemove). The post is read cache-first for the returned counts; a no-op writes nothing.
  $async.Future<UnlikePostResponse> unlikePost(
          $pb.ClientContext? ctx, UnlikePostRequest request) =>
      _client.invoke<UnlikePostResponse>(ctx, 'EngagementService', 'UnlikePost',
          request, UnlikePostResponse());

  /// Repost a post: creates reposts/{postId}_{uid} and a posts doc with kind REPOST, an embedded snapshot of the
  /// original, authored by the caller (it appears in the caller's profile and in followers' home timelines like
  /// any root post, and is removed by DeletePost or UndoRepost). Reposting a post you already reposted succeeds and
  /// returns the existing repost without writing. A repost of a REPOST resolves to the original. Counts toward
  /// users.postsCount; there is no daily repost quota (the like bucket, 30/min, is the only limit).
  /// One transaction: writes reposts/{id}, posts/{newId}, posts/{id}.repostCount,
  /// users/{uid}.postsCount and userLikes/{uid}.recentReposts. A replay writes nothing.
  /// Protected authors: reposting a protected account's post is refused for everyone but that account. A
  /// caller who may not see the post gets NOT_FOUND "post not found" (the visibility check); an approved follower gets
  /// FAILED_PRECONDITION + PROTECTED_ACCOUNT; both write nothing. The account may repost its own post.
  $async.Future<RepostPostResponse> repostPost(
          $pb.ClientContext? ctx, RepostPostRequest request) =>
      _client.invoke<RepostPostResponse>(ctx, 'EngagementService', 'RepostPost',
          request, RepostPostResponse());

  /// Undo a repost. post_id is the ORIGINAL post (use embedded.post_id of a REPOST item). Idempotent: not
  /// reposted => success and writes nothing. One read of reposts/{id}, then one batch: deletes reposts/{id} (Exists
  /// precondition) and the REPOST post doc, decrements the original's repostCount (skipped when it is gone) and
  /// users.postsCount, ArrayRemove on userLikes.recentReposts. The original is read cache-first for the returned counts.
  $async.Future<UndoRepostResponse> undoRepost(
          $pb.ClientContext? ctx, UndoRepostRequest request) =>
      _client.invoke<UndoRepostResponse>(ctx, 'EngagementService', 'UndoRepost',
          request, UndoRepostResponse());

  /// Bookmark a post. A REPOST id bookmarks its original (the returned post_id). The post must be visible to the
  /// caller by the GetPost rules (missing, deleted, hidden, suspended or blocking author, or a QUOTE whose embedded
  /// author blocks the caller => NOT_FOUND "post not found", writing nothing).
  /// Idempotency (rule 4): idempotency/{hash(uid, "AddBookmark", key)} is stored in the same transaction (TTL'd); a
  /// replay returns the stored state and writes nothing even if the bookmark was removed since, and a different post_id
  /// under the same key => INVALID_ARGUMENT + IDEMPOTENCY_KEY_REUSED. Bookmarking an already bookmarked post with a
  /// fresh key succeeds, writing only the idempotency doc, so a late retry replays (bookmarked_at is unchanged).
  /// Caps: at most BOOKMARKS_MAX_PER_USER bookmarks (1,000; exact: counted from userLikes/{uid}.bookmarks read inside
  /// the transaction) => FAILED_PRECONDITION + LIMIT_REACHED metadata["limit"] = "bookmarks". Rate limits: the
  /// bookmarks bucket (RATE_LIMIT_BOOKMARKS_PER_MIN, 30/min, shared with RemoveBookmark) and the in-memory
  /// bookmark_mutation_daily cap shared with RemoveBookmark (BOOKMARK_MUTATIONS_PER_DAY per uid per instance, counting
  /// every call) => RESOURCE_EXHAUSTED + RATE_LIMITED, metadata["limit"] = "bookmark_mutation_daily". There is no
  /// persisted bookmark quota.
  /// One transaction: reads idempotency and userLikes fresh; Create users/{uid}/bookmarks/{postId}, Create
  /// the idempotency doc, ArrayUnion userLikes/{uid}.bookmarks (the complete set of the
  /// caller's bookmarked post ids, which hydrates viewer state without an extra lookup).
  /// A replay, and a refusal at the cap, write nothing; bookmarking an already bookmarked post writes only
  /// the idempotency doc.
  $async.Future<AddBookmarkResponse> addBookmark(
          $pb.ClientContext? ctx, AddBookmarkRequest request) =>
      _client.invoke<AddBookmarkResponse>(ctx, 'EngagementService',
          'AddBookmark', request, AddBookmarkResponse());

  /// Remove a bookmark. post_id is the id AddBookmark returned (the original for a REPOST; a REPOST id here is a
  /// no-op). Needs no visibility check: a user can always remove a bookmark of a post that was deleted or became
  /// invisible. Shares the bookmark_mutation_daily cap with AddBookmark. Idempotent: not bookmarked => success, writing only the idempotency doc.
  /// Idempotency (rule 4): as AddBookmark ("RemoveBookmark" in the hash); a replay returns the stored state and
  /// writes nothing, so a late retry never removes a bookmark that was added again after it.
  /// One transaction: reads idempotency; Delete users/{uid}/bookmarks/{postId} (Exists precondition), Create the
  /// idempotency doc and ArrayRemove userLikes/{uid}.bookmarks; a failed Exists is the no-op (only the idempotency doc is written).
  /// A no-op writes only the idempotency doc; a replay writes nothing.
  $async.Future<RemoveBookmarkResponse> removeBookmark(
          $pb.ClientContext? ctx, RemoveBookmarkRequest request) =>
      _client.invoke<RemoveBookmarkResponse>(ctx, 'EngagementService',
          'RemoveBookmark', request, RemoveBookmarkResponse());

  /// The caller's bookmarks, most recently bookmarked first, each rendered from the LIVE post (current text, author
  /// snapshot and counts; viewer flags as in timelines). page_size 0 => 20, clamped to 1..50. Opaque page_token
  /// bound to the caller (cursor (bookmarkedAt, postId)); expired, foreign or tampered => INVALID_ARGUMENT +
  /// VALIDATION metadata["field"] = "page_token", before any lookup: drop it and reload the first page.
  /// Client contract: there is no since_token and no removed_ids. On every open, REPLACE the cached first page with
  /// the response, then scroll with next_page_token.
  /// Rows are dropped after the read: the post is missing (deleted, or its author's account was
  /// purged), hidden by a moderator (takedown or author suspension), or its author (or a QUOTE's embedded author) is
  /// blocked by, blocks, or is muted by the caller (the same drop rule as Home). A page may therefore be short or
  /// empty while next_page_token is non-empty: keep following it while it is non-empty. A post whose author is
  /// DELETING is shown until the purge deletes it, as in Home.
  /// A row whose post no longer exists is pruned (its bookmark doc deleted and its id removed from
  /// userLikes.bookmarks, best effort, once); hidden and blocked rows are kept, because a restore or an unblock
  /// brings them back. No pruning under DEGRADED_MODE=readonly.
  /// Protected authors: a post by a protected account the caller does not follow, or a REPOST of one, is
  /// dropped too, and kept, not pruned: it comes back when the caller follows the account or the account unprotects.
  /// A QUOTE of such a post is shown with embed_viewer_state = PROTECTED and its embed stripped.
  /// The graph and userLikes are cached 60 s. A page that prunes also removes each pruned row's bookmark and updates
  /// userLikes (a deleted post's bookmark is pruned once); any other page writes nothing.
  $async.Future<ListBookmarksResponse> listBookmarks(
          $pb.ClientContext? ctx, ListBookmarksRequest request) =>
      _client.invoke<ListBookmarksResponse>(ctx, 'EngagementService',
          'ListBookmarks', request, ListBookmarksResponse());

  /// The caller's own likes, most recently liked first. OWNER-ONLY: the request has no user id and
  /// must never get one; the source is userLikes/{caller}.recent (the newest 1,000 likes, read through engagement's
  /// 60 s cache), so nobody can list another user's likes. Likes older than the newest 1,000 are not listed, and there
  /// is no liked-at time (recent[] stores none). Each row is the LIVE post (one cache-first posts GetMany of the
  /// page's ids) with viewer flags from the same userLikes read.
  /// Needs FEATURE_LIKES_LIST (wire name "likes_list") on for the caller, and FEATURE_POSTS; it does not need
  /// FEATURE_ENGAGEMENT (it lists likes made while that was on). Otherwise FAILED_PRECONDITION + FEATURE_DISABLED,
  /// metadata["feature"] = "likes_list", before any lookup. Rate limit: RATE_LIMIT_LIKES_LIST_PER_MIN, 10/min/uid per instance
  /// (at most 60/min with 6 instances).
  /// Rows are dropped after the read, as in ListBookmarks: the post is missing, hidden by a moderator, or its author
  /// (or a QUOTE's or REPOST's embedded author) is blocked by, blocks, or is muted by the caller. Nothing is pruned
  /// (the like path owns recent[]), so a page may be short or empty while next_page_token is non-empty: keep
  /// following it while it is non-empty. Protected authors: the ListBookmarks rule (dropped, never
  /// pruned; a QUOTE kept with embed_viewer_state = PROTECTED).
  /// page_size 0 => 20, clamped to 1..50. page_token is opaque, bound to the caller ("likes" feed), 24 h TTL; it
  /// resumes by post id (the next and last returned ids, then an offset from the newest end), so an unlike, re-like
  /// or trim between pages skips or repeats nothing beyond the rows changed at the page boundary. Expired, foreign or
  /// tampered => INVALID_ARGUMENT + VALIDATION, metadata["field"] = "page_token", before any lookup: reload the first page.
  /// Client contract: no since_token, no removed_ids; on every open REPLACE the cached first page.
  $async.Future<ListLikedPostsResponse> listLikedPosts(
          $pb.ClientContext? ctx, ListLikedPostsRequest request) =>
      _client.invoke<ListLikedPostsResponse>(ctx, 'EngagementService',
          'ListLikedPosts', request, ListLikedPostsResponse());

  /// Vote in a post's poll. One vote per account per poll, final: it cannot be changed or withdrawn.
  /// Owns pollVotes/{postId}_{uid} {postId, uid, choice, createdAt, expireAt = closes_at + 30 d, TTL}. Nobody, the
  /// author included, can list who voted or for what; no notification is sent.
  /// Order (each refusal writes nothing):
  /// 1. Interceptors, before any handler read: per-uid bucket RATE_LIMIT_POLL_VOTE_PER_MIN (30/min per instance, at
  ///    most 180/min with 6 instances) => RESOURCE_EXHAUSTED + RATE_LIMITED. There is no daily vote cap.
  ///    DEGRADED_MODE=readonly => UNAVAILABLE + DEGRADED_MODE.
  /// 2. Flags, before any lookup: FEATURE_ENGAGEMENT on for the caller and FEATURE_POLLS not globally off (a caller outside a
  ///    "polls" allowlist may vote in an existing poll); else FAILED_PRECONDITION + FEATURE_DISABLED,
  ///    metadata["feature"] = "engagement" or "polls". FEATURE_POSTS must be on.
  /// 3. Shape, before any lookup: idempotency_key format, post_id 19 digits, choice_index 0..3, verified email or Google/Apple
  ///    provider; else VALIDATION (field "idempotency_key" | "post_id" | "choice_index") or EMAIL_NOT_VERIFIED.
  /// 4. The post must be visible to the caller by the GetPost rules (else NOT_FOUND "post not found", byte-identical);
  ///    a REPOST id votes in its original.
  /// 5. On that post, by server time: no poll => VALIDATION field "post_id"; the caller is the author => VALIDATION
  ///    field "post_id"; closed => FAILED_PRECONDITION + POLL_CLOSED; choice_index beyond its choices => VALIDATION
  ///    field "choice_index".
  /// 6. One batch, no read in it: Create the vote doc, Increment the post's poll counters (Exists precondition) and
  ///    ArrayUnion the choice into userLikes/{uid}. A concurrent or repeated vote commits at most once.
  /// 7. The vote doc already exists: the same choice is a replay (success, the current state, nothing written); another choice
  ///    => FAILED_PRECONDITION + ALREADY_VOTED with metadata["choice"] = the stored 0-based index; call again with that
  ///    choice to get the results view. The response's viewer_poll_choice and results come from the vote, never from
  ///    userLikes.
  /// Accepted in principle 2026-10-31, behaviour arrives later: a vote is changeable until
  /// closes_at, and a caller who blocks the poll's author cannot vote or change. Step 5 gains, after the choice_index
  /// check: the caller blocks the poll's author (a REPOST id: the original's author) => FAILED_PRECONDITION +
  /// TARGET_BLOCKED, writing nothing, for a cast, a change and a replay alike. An author who blocks the caller, or a mutual
  /// block, still answers the byte-identical NOT_FOUND of step 4; a mute is not a block. Steps 6 and 7 become, with the
  /// stored vote cs and change count n, the requested choice_index c and e = expected_choice:
  ///    no vote doc => a new vote (step 6), any e;
  ///    cs == c => replay, the current view, nothing written, any e;
  ///    cs != c and e == cs+1 and n < POLL_VOTE_CHANGES_MAX => a change;
  ///    cs != c and e == cs+1 and n >= POLL_VOTE_CHANGES_MAX => FAILED_PRECONDITION + LIMIT_REACHED with
  ///      metadata["limit"] = "poll_vote_changes" and metadata["choice"] = cs (0-based), nothing written;
  ///    cs != c and e != cs+1 (0 from an older client, or a stale value) => FAILED_PRECONDITION + ALREADY_VOTED with
  ///      metadata["choice"] = cs, nothing written.
  /// After closes_at every call answers POLL_CLOSED, changes and replays included. Until lands the server ignores
  /// expected_choice and keeps a vote final, as steps 6 and 7 below say.
  /// 8. Write contention on a hot poll after the server's bounded retry => UNAVAILABLE with retry_after; retry once with
  ///    the same idempotency_key.
  /// Idempotency (the idempotency rule is bent here, founder decision 2026-10-27): the key is validated
  /// but not stored; pollVotes/{postId}_{uid} is the record.
  /// All lookups but the interceptor's are cached 60 s. A replay, ALREADY_VOTED and a refusal at step 5 write nothing.
  $async.Future<VotePollResponse> votePoll(
          $pb.ClientContext? ctx, VotePollRequest request) =>
      _client.invoke<VotePollResponse>(
          ctx, 'EngagementService', 'VotePoll', request, VotePollResponse());

  /// Report that the caller shared a post outside the app: "Copy link" succeeded, or the native share sheet reported a
  /// completed share (not a dismissal; where the platform cannot tell, the client does not call). Feeds Post.share_count.
  /// Client-reported and therefore unverifiable: it counts at most ONCE per (caller, post), merged with direct-message
  /// shares (MessagingService.SendMessage shared_post_id) into one marker, so one account can move a post's count by at
  /// most 1 however it shares and however often it calls. The author's own shares are never counted.
  /// Order (each refusal writes nothing):
  /// 1. Interceptors: per-uid bucket RATE_LIMIT_SHARES_PER_MIN (20/min per instance, at most 120/min with 6 instances)
  ///    and the in-memory daily cap SHARES_RECORDED_PER_DAY (300 per uid per instance, counting every call) =>
  ///    RESOURCE_EXHAUSTED + RATE_LIMITED, metadata["limit"] = "shares_daily" for the cap. DEGRADED_MODE=readonly =>
  ///    UNAVAILABLE + DEGRADED_MODE.
  /// 2. Flags, before any lookup: FEATURE_SHARE_COUNT (wire name "share_count") on for the caller, else
  ///    FAILED_PRECONDITION + FEATURE_DISABLED, metadata["feature"] = "share_count". FEATURE_POSTS must be on.
  /// 3. Shape, before any lookup: idempotency_key format, post_id 19 digits, channel not UNSPECIFIED, verified email or
  ///    Google/Apple provider; else VALIDATION (field "idempotency_key" | "post_id" | "channel") or EMAIL_NOT_VERIFIED.
  /// 4. The post must be visible to the caller by the GetPost rules (else NOT_FOUND "post not found", byte-identical); a
  ///    REPOST id records a share of its original. A protected author's post may be copied by a follower who can see it
  ///    (the link opens only for followers), but it is not counted: success, nothing written.
  /// 5. The caller is the author => success, nothing written.
  /// 6. One read of postShares/{postId}_{uid}; present => success, nothing written (the replay and the repeat). Absent
  ///    => one batch: Create postShares/{postId}_{uid} {postId, uid, createdAt} and Increment posts/{id}.shareCount
  ///    (Exists precondition). A concurrent first share loses the Create and commits nothing, so the count moves once.
  /// Idempotency (the like rule): state-setting and keyed by (post_id, caller); the key is validated but not stored.
  /// channel is logged as a request field for aggregate metrics and is NOT stored.
  /// Worst case: the visibility check (cache-first, 0-3 reads) + 1 read + 2 writes on a first share; 1 read otherwise.
  /// A hot post's counter contention after the bounded retry => UNAVAILABLE with retry_after: the client drops it (the
  /// share itself already happened; never retry in a loop).
  $async.Future<RecordPostShareResponse> recordPostShare(
          $pb.ClientContext? ctx, RecordPostShareRequest request) =>
      _client.invoke<RecordPostShareResponse>(ctx, 'EngagementService',
          'RecordPostShare', request, RecordPostShareResponse());

  /// Report posts the caller saw (F1 post views, feeds Post.view_count). The client collects the ids of posts that were
  /// on screen, removes the ones it already sent today (its own dedupe), and flushes at most 50 per call, every 30 s and
  /// when the app is paused. Client-reported and therefore unverifiable: the server counts at most ONE impression per
  /// (caller, post, IST day) and never the author's own views. Fire and forget: the response is empty and identical
  /// whatever each id turned out to be (counted, already seen today, the caller's own, missing, hidden, or not visible to
  /// the caller), so it is not an existence oracle. Never retry a success; an error may be retried once with the same key.
  /// Order (each refusal writes nothing):
  /// 1. Interceptors: per-uid bucket RATE_LIMIT_IMPRESSIONS_PER_MIN (6/min per instance) and the in-memory daily cap
  ///    IMPRESSIONS_RECORDED_PER_DAY (500 calls per uid per instance, counting every call) => RESOURCE_EXHAUSTED +
  ///    RATE_LIMITED, metadata["limit"] = "impressions_daily" for the cap. DEGRADED_MODE=readonly => UNAVAILABLE +
  ///    DEGRADED_MODE.
  /// 2. Flags, before any lookup: FEATURE_POST_VIEWS (wire name "post_views") on for the caller, else
  ///    FAILED_PRECONDITION + FEATURE_DISABLED, metadata["feature"] = "post_views". FEATURE_POSTS must be on.
  /// 3. Shape, before any lookup: idempotency_key format, 1 to 50 post_ids, each 19 digits (duplicates are merged);
  ///    else VALIDATION (field "idempotency_key" | "post_ids").
  /// 4. The posts, in one cache-first read: a REPOST id counts its original; ids that are missing, hidden, by an author
  ///    who blocks the caller or whom the caller may not see (a protected author the caller does not follow), and the
  ///    caller's own posts are dropped silently. A viewer who blocks the author (the post still opens for them) is
  ///    counted, never identified.
  /// 5. One GetAll of users/{uid}/impressions/{postId}_{yyyymmdd} (IST day) for what is left; for each absent doc, in
  ///    one batch: Create the impression {postId, day, createdAt, expireAt = createdAt + 48 h} and increment one of 10
  ///    shard docs posts/{id}/viewShards/{n}. The impression doc is the dedupe record (a concurrent duplicate loses its
  ///    Create and commits nothing). A rollup folds the shards into posts/{id}.viewCount.
  /// Idempotency (the like rule): keyed by (caller, post, IST day); the key is validated but not stored.
  /// Worst case: the post read (cache-first, 0-2 batch reads of up to 50) + 50 reads + 100 writes (plus one small
  /// rollup marker per post and instance every 5 minutes). Hot-post shard contention after the bounded retry =>
  /// UNAVAILABLE with retry_after: the client drops the batch.
  $async.Future<RecordImpressionsResponse> recordImpressions(
          $pb.ClientContext? ctx, RecordImpressionsRequest request) =>
      _client.invoke<RecordImpressionsResponse>(ctx, 'EngagementService',
          'RecordImpressions', request, RecordImpressionsResponse());
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
