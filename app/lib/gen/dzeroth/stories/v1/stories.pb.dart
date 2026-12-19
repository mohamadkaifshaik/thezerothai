// This is a generated file - do not edit.
//
// Generated from dzeroth/stories/v1/stories.proto.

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
    as $0;

import 'stories.pbenum.dart';

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

export 'stories.pbenum.dart';

/// The lightweight story every feed carries (dzeroth.posts.v1.Post.story). Never carries nodes.
class StorySummary extends $pb.GeneratedMessage {
  factory StorySummary({
    $core.String? storyId,
    $core.String? title,
    StoryStatus? status,
    StoryType? storyType,
    $core.int? publishedNodeCount,
    $core.bool? isMisleading,
  }) {
    final result = StorySummary._();
    if (storyId != null) result.storyId = storyId;
    if (title != null) result.title = title;
    if (status != null) result.status = status;
    if (storyType != null) result.storyType = storyType;
    if (publishedNodeCount != null)
      result.publishedNodeCount = publishedNodeCount;
    if (isMisleading != null) result.isMisleading = isMisleading;
    return result;
  }

  StorySummary._();

  factory StorySummary.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      StorySummary()..mergeFromBuffer(data, registry);
  factory StorySummary.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      StorySummary()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'StorySummary',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.stories.v1'),
      createEmptyInstance: StorySummary.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'storyId')
    ..aOS(2, _omitFieldNames ? '' : 'title')
    ..aE<StoryStatus>(3, _omitFieldNames ? '' : 'status',
        enumValues: StoryStatus.values)
    ..aE<StoryType>(4, _omitFieldNames ? '' : 'storyType',
        enumValues: StoryType.values)
    ..aI(5, _omitFieldNames ? '' : 'publishedNodeCount')
    ..aOB(6, _omitFieldNames ? '' : 'isMisleading')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  StorySummary clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  StorySummary copyWith(void Function(StorySummary) updates) =>
      super.copyWith((message) => updates(message as StorySummary))
          as StorySummary;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use StorySummary() / StorySummary.new instead')
  static StorySummary create() => StorySummary._();
  static $pb.GeneratedMessage $_createMessage() => StorySummary._();
  @$core.override
  StorySummary createEmptyInstance() => StorySummary._();
  @$core.pragma('dart2js:noInline')
  static StorySummary getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<StorySummary>(
          StorySummary.$_createMessage);
  static StorySummary? _defaultInstance;

  /// 19-digit Snowflake.
  @$pb.TagNumber(1)
  $core.String get storyId => $_getSZ(0);
  @$pb.TagNumber(1)
  set storyId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasStoryId() => $_has(0);
  @$pb.TagNumber(1)
  void clearStoryId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get title => $_getSZ(1);
  @$pb.TagNumber(2)
  set title($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasTitle() => $_has(1);
  @$pb.TagNumber(2)
  void clearTitle() => $_clearField(2);

  @$pb.TagNumber(3)
  StoryStatus get status => $_getN(2);
  @$pb.TagNumber(3)
  set status(StoryStatus value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasStatus() => $_has(2);
  @$pb.TagNumber(3)
  void clearStatus() => $_clearField(3);

  @$pb.TagNumber(4)
  StoryType get storyType => $_getN(3);
  @$pb.TagNumber(4)
  set storyType(StoryType value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasStoryType() => $_has(3);
  @$pb.TagNumber(4)
  void clearStoryType() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.int get publishedNodeCount => $_getIZ(4);
  @$pb.TagNumber(5)
  set publishedNodeCount($core.int value) => $_setSignedInt32(4, value);
  @$pb.TagNumber(5)
  $core.bool hasPublishedNodeCount() => $_has(4);
  @$pb.TagNumber(5)
  void clearPublishedNodeCount() => $_clearField(5);

  /// Set by operators for rage-bait, and always true for a SCAM_WARNING story; such posts are left out of Explore's Viral
  /// and Recommended sources (followers still see them).
  @$pb.TagNumber(6)
  $core.bool get isMisleading => $_getBF(5);
  @$pb.TagNumber(6)
  set isMisleading($core.bool value) => $_setBool(5, value);
  @$pb.TagNumber(6)
  $core.bool hasIsMisleading() => $_has(5);
  @$pb.TagNumber(6)
  void clearIsMisleading() => $_clearField(6);
}

/// One sourced piece of context. Nodes are anonymous on the wire: the author is never named.
class StoryNode extends $pb.GeneratedMessage {
  factory StoryNode({
    $core.String? nodeId,
    StoryPhase? phase,
    $core.String? summary,
    $core.String? sourceUrl,
    StoryNodeStatus? status,
    $core.int? helpfulCount,
    $core.int? unhelpfulCount,
    $core.int? noContextNeededCount,
    $0.Timestamp? createdAt,
    $core.bool? authoredByViewer,
    StoryVote? viewerVote,
    $core.bool? reportedByViewer,
    $core.String? sourceDomain,
  }) {
    final result = StoryNode._();
    if (nodeId != null) result.nodeId = nodeId;
    if (phase != null) result.phase = phase;
    if (summary != null) result.summary = summary;
    if (sourceUrl != null) result.sourceUrl = sourceUrl;
    if (status != null) result.status = status;
    if (helpfulCount != null) result.helpfulCount = helpfulCount;
    if (unhelpfulCount != null) result.unhelpfulCount = unhelpfulCount;
    if (noContextNeededCount != null)
      result.noContextNeededCount = noContextNeededCount;
    if (createdAt != null) result.createdAt = createdAt;
    if (authoredByViewer != null) result.authoredByViewer = authoredByViewer;
    if (viewerVote != null) result.viewerVote = viewerVote;
    if (reportedByViewer != null) result.reportedByViewer = reportedByViewer;
    if (sourceDomain != null) result.sourceDomain = sourceDomain;
    return result;
  }

  StoryNode._();

  factory StoryNode.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      StoryNode()..mergeFromBuffer(data, registry);
  factory StoryNode.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      StoryNode()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'StoryNode',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.stories.v1'),
      createEmptyInstance: StoryNode.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'nodeId')
    ..aE<StoryPhase>(2, _omitFieldNames ? '' : 'phase',
        enumValues: StoryPhase.values)
    ..aOS(3, _omitFieldNames ? '' : 'summary')
    ..aOS(4, _omitFieldNames ? '' : 'sourceUrl')
    ..aE<StoryNodeStatus>(5, _omitFieldNames ? '' : 'status',
        enumValues: StoryNodeStatus.values)
    ..aI(6, _omitFieldNames ? '' : 'helpfulCount')
    ..aI(7, _omitFieldNames ? '' : 'unhelpfulCount')
    ..aI(8, _omitFieldNames ? '' : 'noContextNeededCount')
    ..aOM<$0.Timestamp>(9, _omitFieldNames ? '' : 'createdAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..aOB(10, _omitFieldNames ? '' : 'authoredByViewer')
    ..aE<StoryVote>(11, _omitFieldNames ? '' : 'viewerVote',
        enumValues: StoryVote.values)
    ..aOB(12, _omitFieldNames ? '' : 'reportedByViewer')
    ..aOS(13, _omitFieldNames ? '' : 'sourceDomain')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  StoryNode clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  StoryNode copyWith(void Function(StoryNode) updates) =>
      super.copyWith((message) => updates(message as StoryNode)) as StoryNode;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use StoryNode() / StoryNode.new instead')
  static StoryNode create() => StoryNode._();
  static $pb.GeneratedMessage $_createMessage() => StoryNode._();
  @$core.override
  StoryNode createEmptyInstance() => StoryNode._();
  @$core.pragma('dart2js:noInline')
  static StoryNode getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<StoryNode>(StoryNode.$_createMessage);
  static StoryNode? _defaultInstance;

  /// 19-digit Snowflake.
  @$pb.TagNumber(1)
  $core.String get nodeId => $_getSZ(0);
  @$pb.TagNumber(1)
  set nodeId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasNodeId() => $_has(0);
  @$pb.TagNumber(1)
  void clearNodeId() => $_clearField(1);

  @$pb.TagNumber(2)
  StoryPhase get phase => $_getN(1);
  @$pb.TagNumber(2)
  set phase(StoryPhase value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasPhase() => $_has(1);
  @$pb.TagNumber(2)
  void clearPhase() => $_clearField(2);

  /// 1-280 code points, plain text.
  @$pb.TagNumber(3)
  $core.String get summary => $_getSZ(2);
  @$pb.TagNumber(3)
  set summary($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasSummary() => $_has(2);
  @$pb.TagNumber(3)
  void clearSummary() => $_clearField(3);

  /// An absolute http or https URL, checked by the server.
  @$pb.TagNumber(4)
  $core.String get sourceUrl => $_getSZ(3);
  @$pb.TagNumber(4)
  set sourceUrl($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasSourceUrl() => $_has(3);
  @$pb.TagNumber(4)
  void clearSourceUrl() => $_clearField(4);

  @$pb.TagNumber(5)
  StoryNodeStatus get status => $_getN(4);
  @$pb.TagNumber(5)
  set status(StoryNodeStatus value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasStatus() => $_has(4);
  @$pb.TagNumber(5)
  void clearStatus() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.int get helpfulCount => $_getIZ(5);
  @$pb.TagNumber(6)
  set helpfulCount($core.int value) => $_setSignedInt32(5, value);
  @$pb.TagNumber(6)
  $core.bool hasHelpfulCount() => $_has(5);
  @$pb.TagNumber(6)
  void clearHelpfulCount() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.int get unhelpfulCount => $_getIZ(6);
  @$pb.TagNumber(7)
  set unhelpfulCount($core.int value) => $_setSignedInt32(6, value);
  @$pb.TagNumber(7)
  $core.bool hasUnhelpfulCount() => $_has(6);
  @$pb.TagNumber(7)
  void clearUnhelpfulCount() => $_clearField(7);

  @$pb.TagNumber(8)
  $core.int get noContextNeededCount => $_getIZ(7);
  @$pb.TagNumber(8)
  set noContextNeededCount($core.int value) => $_setSignedInt32(7, value);
  @$pb.TagNumber(8)
  $core.bool hasNoContextNeededCount() => $_has(7);
  @$pb.TagNumber(8)
  void clearNoContextNeededCount() => $_clearField(8);

  @$pb.TagNumber(9)
  $0.Timestamp get createdAt => $_getN(8);
  @$pb.TagNumber(9)
  set createdAt($0.Timestamp value) => $_setField(9, value);
  @$pb.TagNumber(9)
  $core.bool hasCreatedAt() => $_has(8);
  @$pb.TagNumber(9)
  void clearCreatedAt() => $_clearField(9);
  @$pb.TagNumber(9)
  $0.Timestamp ensureCreatedAt() => $_ensure(8);

  /// The caller wrote this node (no vote buttons for it).
  @$pb.TagNumber(10)
  $core.bool get authoredByViewer => $_getBF(9);
  @$pb.TagNumber(10)
  set authoredByViewer($core.bool value) => $_setBool(9, value);
  @$pb.TagNumber(10)
  $core.bool hasAuthoredByViewer() => $_has(9);
  @$pb.TagNumber(10)
  void clearAuthoredByViewer() => $_clearField(10);

  /// The caller's own vote on this node, UNSPECIFIED when none.
  @$pb.TagNumber(11)
  StoryVote get viewerVote => $_getN(10);
  @$pb.TagNumber(11)
  set viewerVote(StoryVote value) => $_setField(11, value);
  @$pb.TagNumber(11)
  $core.bool hasViewerVote() => $_has(10);
  @$pb.TagNumber(11)
  void clearViewerVote() => $_clearField(11);

  /// The caller reported this node.
  @$pb.TagNumber(12)
  $core.bool get reportedByViewer => $_getBF(11);
  @$pb.TagNumber(12)
  set reportedByViewer($core.bool value) => $_setBool(11, value);
  @$pb.TagNumber(12)
  $core.bool hasReportedByViewer() => $_has(11);
  @$pb.TagNumber(12)
  void clearReportedByViewer() => $_clearField(12);

  /// source_domain is the registrable root domain of source_url (for example "reuters.com" for
  /// https://www.reuters.com/world/...), shown on every source chip so a look-alike domain is visible.
  @$pb.TagNumber(13)
  $core.String get sourceDomain => $_getSZ(12);
  @$pb.TagNumber(13)
  set sourceDomain($core.String value) => $_setString(12, value);
  @$pb.TagNumber(13)
  $core.bool hasSourceDomain() => $_has(12);
  @$pb.TagNumber(13)
  void clearSourceDomain() => $_clearField(13);
}

class Story extends $pb.GeneratedMessage {
  factory Story({
    StorySummary? summary,
    $0.Timestamp? createdAt,
    $0.Timestamp? updatedAt,
  }) {
    final result = Story._();
    if (summary != null) result.summary = summary;
    if (createdAt != null) result.createdAt = createdAt;
    if (updatedAt != null) result.updatedAt = updatedAt;
    return result;
  }

  Story._();

  factory Story.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Story()..mergeFromBuffer(data, registry);
  factory Story.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Story()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Story',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.stories.v1'),
      createEmptyInstance: Story.$_createMessage)
    ..aOM<StorySummary>(1, _omitFieldNames ? '' : 'summary',
        subBuilder: StorySummary.$_createMessage)
    ..aOM<$0.Timestamp>(2, _omitFieldNames ? '' : 'createdAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..aOM<$0.Timestamp>(3, _omitFieldNames ? '' : 'updatedAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Story clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Story copyWith(void Function(Story) updates) =>
      super.copyWith((message) => updates(message as Story)) as Story;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Story() / Story.new instead')
  static Story create() => Story._();
  static $pb.GeneratedMessage $_createMessage() => Story._();
  @$core.override
  Story createEmptyInstance() => Story._();
  @$core.pragma('dart2js:noInline')
  static Story getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Story>(Story.$_createMessage);
  static Story? _defaultInstance;

  @$pb.TagNumber(1)
  StorySummary get summary => $_getN(0);
  @$pb.TagNumber(1)
  set summary(StorySummary value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasSummary() => $_has(0);
  @$pb.TagNumber(1)
  void clearSummary() => $_clearField(1);
  @$pb.TagNumber(1)
  StorySummary ensureSummary() => $_ensure(0);

  @$pb.TagNumber(2)
  $0.Timestamp get createdAt => $_getN(1);
  @$pb.TagNumber(2)
  set createdAt($0.Timestamp value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasCreatedAt() => $_has(1);
  @$pb.TagNumber(2)
  void clearCreatedAt() => $_clearField(2);
  @$pb.TagNumber(2)
  $0.Timestamp ensureCreatedAt() => $_ensure(1);

  @$pb.TagNumber(3)
  $0.Timestamp get updatedAt => $_getN(2);
  @$pb.TagNumber(3)
  set updatedAt($0.Timestamp value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasUpdatedAt() => $_has(2);
  @$pb.TagNumber(3)
  void clearUpdatedAt() => $_clearField(3);
  @$pb.TagNumber(3)
  $0.Timestamp ensureUpdatedAt() => $_ensure(2);
}

class GetStoryRequest extends $pb.GeneratedMessage {
  factory GetStoryRequest({
    $core.String? storyId,
    $core.String? postId,
  }) {
    final result = GetStoryRequest._();
    if (storyId != null) result.storyId = storyId;
    if (postId != null) result.postId = postId;
    return result;
  }

  GetStoryRequest._();

  factory GetStoryRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetStoryRequest()..mergeFromBuffer(data, registry);
  factory GetStoryRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetStoryRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetStoryRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.stories.v1'),
      createEmptyInstance: GetStoryRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'storyId')
    ..aOS(2, _omitFieldNames ? '' : 'postId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetStoryRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetStoryRequest copyWith(void Function(GetStoryRequest) updates) =>
      super.copyWith((message) => updates(message as GetStoryRequest))
          as GetStoryRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use GetStoryRequest() / GetStoryRequest.new instead')
  static GetStoryRequest create() => GetStoryRequest._();
  static $pb.GeneratedMessage $_createMessage() => GetStoryRequest._();
  @$core.override
  GetStoryRequest createEmptyInstance() => GetStoryRequest._();
  @$core.pragma('dart2js:noInline')
  static GetStoryRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<GetStoryRequest>(
          GetStoryRequest.$_createMessage);
  static GetStoryRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get storyId => $_getSZ(0);
  @$pb.TagNumber(1)
  set storyId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasStoryId() => $_has(0);
  @$pb.TagNumber(1)
  void clearStoryId() => $_clearField(1);

  /// The post the reader opened the story from (19-digit Snowflake; for a REPOST row, the original's id). Required.
  @$pb.TagNumber(2)
  $core.String get postId => $_getSZ(1);
  @$pb.TagNumber(2)
  set postId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPostId() => $_has(1);
  @$pb.TagNumber(2)
  void clearPostId() => $_clearField(2);
}

class GetStoryResponse extends $pb.GeneratedMessage {
  factory GetStoryResponse({
    Story? story,
    $core.Iterable<StoryNode>? published,
    $core.Iterable<StoryNode>? pending,
  }) {
    final result = GetStoryResponse._();
    if (story != null) result.story = story;
    if (published != null) result.published.addAll(published);
    if (pending != null) result.pending.addAll(pending);
    return result;
  }

  GetStoryResponse._();

  factory GetStoryResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetStoryResponse()..mergeFromBuffer(data, registry);
  factory GetStoryResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetStoryResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetStoryResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.stories.v1'),
      createEmptyInstance: GetStoryResponse.$_createMessage)
    ..aOM<Story>(1, _omitFieldNames ? '' : 'story',
        subBuilder: Story.$_createMessage)
    ..pPM<StoryNode>(2, _omitFieldNames ? '' : 'published',
        subBuilder: StoryNode.$_createMessage)
    ..pPM<StoryNode>(3, _omitFieldNames ? '' : 'pending',
        subBuilder: StoryNode.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetStoryResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetStoryResponse copyWith(void Function(GetStoryResponse) updates) =>
      super.copyWith((message) => updates(message as GetStoryResponse))
          as GetStoryResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use GetStoryResponse() / GetStoryResponse.new instead')
  static GetStoryResponse create() => GetStoryResponse._();
  static $pb.GeneratedMessage $_createMessage() => GetStoryResponse._();
  @$core.override
  GetStoryResponse createEmptyInstance() => GetStoryResponse._();
  @$core.pragma('dart2js:noInline')
  static GetStoryResponse getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<GetStoryResponse>(
          GetStoryResponse.$_createMessage);
  static GetStoryResponse? _defaultInstance;

  @$pb.TagNumber(1)
  Story get story => $_getN(0);
  @$pb.TagNumber(1)
  set story(Story value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasStory() => $_has(0);
  @$pb.TagNumber(1)
  void clearStory() => $_clearField(1);
  @$pb.TagNumber(1)
  Story ensureStory() => $_ensure(0);

  @$pb.TagNumber(2)
  $pb.PbList<StoryNode> get published => $_getList(1);

  @$pb.TagNumber(3)
  $pb.PbList<StoryNode> get pending => $_getList(2);
}

class AddStoryNodeRequest extends $pb.GeneratedMessage {
  factory AddStoryNodeRequest({
    $core.String? postId,
    $core.String? storyId,
    $core.String? title,
    StoryType? storyType,
    StoryPhase? phase,
    $core.String? summary,
    $core.String? sourceUrl,
    $core.String? idempotencyKey,
  }) {
    final result = AddStoryNodeRequest._();
    if (postId != null) result.postId = postId;
    if (storyId != null) result.storyId = storyId;
    if (title != null) result.title = title;
    if (storyType != null) result.storyType = storyType;
    if (phase != null) result.phase = phase;
    if (summary != null) result.summary = summary;
    if (sourceUrl != null) result.sourceUrl = sourceUrl;
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    return result;
  }

  AddStoryNodeRequest._();

  factory AddStoryNodeRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AddStoryNodeRequest()..mergeFromBuffer(data, registry);
  factory AddStoryNodeRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AddStoryNodeRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AddStoryNodeRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.stories.v1'),
      createEmptyInstance: AddStoryNodeRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'postId')
    ..aOS(2, _omitFieldNames ? '' : 'storyId')
    ..aOS(3, _omitFieldNames ? '' : 'title')
    ..aE<StoryType>(4, _omitFieldNames ? '' : 'storyType',
        enumValues: StoryType.values)
    ..aE<StoryPhase>(5, _omitFieldNames ? '' : 'phase',
        enumValues: StoryPhase.values)
    ..aOS(6, _omitFieldNames ? '' : 'summary')
    ..aOS(7, _omitFieldNames ? '' : 'sourceUrl')
    ..aOS(8, _omitFieldNames ? '' : 'idempotencyKey')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AddStoryNodeRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AddStoryNodeRequest copyWith(void Function(AddStoryNodeRequest) updates) =>
      super.copyWith((message) => updates(message as AddStoryNodeRequest))
          as AddStoryNodeRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use AddStoryNodeRequest() / AddStoryNodeRequest.new instead')
  static AddStoryNodeRequest create() => AddStoryNodeRequest._();
  static $pb.GeneratedMessage $_createMessage() => AddStoryNodeRequest._();
  @$core.override
  AddStoryNodeRequest createEmptyInstance() => AddStoryNodeRequest._();
  @$core.pragma('dart2js:noInline')
  static AddStoryNodeRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<AddStoryNodeRequest>(
          AddStoryNodeRequest.$_createMessage);
  static AddStoryNodeRequest? _defaultInstance;

  /// The post the context is added from (19-digit Snowflake). A REPOST row is refused: send the original's id.
  @$pb.TagNumber(1)
  $core.String get postId => $_getSZ(0);
  @$pb.TagNumber(1)
  set postId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPostId() => $_has(0);
  @$pb.TagNumber(1)
  void clearPostId() => $_clearField(1);

  /// An existing story to link the post to (the same incident). When the post already has a story, story_id must be empty
  /// or that story's id ("story_mismatch" otherwise).
  @$pb.TagNumber(2)
  $core.String get storyId => $_getSZ(1);
  @$pb.TagNumber(2)
  set storyId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasStoryId() => $_has(1);
  @$pb.TagNumber(2)
  void clearStoryId() => $_clearField(2);

  /// The new story's title, 1-160 code points. Required when the post has no story and story_id is empty.
  @$pb.TagNumber(3)
  $core.String get title => $_getSZ(2);
  @$pb.TagNumber(3)
  set title($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasTitle() => $_has(2);
  @$pb.TagNumber(3)
  void clearTitle() => $_clearField(3);

  /// The new story's type; UNSPECIFIED is EVENT. Only read when a new story is created.
  @$pb.TagNumber(4)
  StoryType get storyType => $_getN(3);
  @$pb.TagNumber(4)
  set storyType(StoryType value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasStoryType() => $_has(3);
  @$pb.TagNumber(4)
  void clearStoryType() => $_clearField(4);

  @$pb.TagNumber(5)
  StoryPhase get phase => $_getN(4);
  @$pb.TagNumber(5)
  set phase(StoryPhase value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasPhase() => $_has(4);
  @$pb.TagNumber(5)
  void clearPhase() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.String get summary => $_getSZ(5);
  @$pb.TagNumber(6)
  set summary($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasSummary() => $_has(5);
  @$pb.TagNumber(6)
  void clearSummary() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.String get sourceUrl => $_getSZ(6);
  @$pb.TagNumber(7)
  set sourceUrl($core.String value) => $_setString(6, value);
  @$pb.TagNumber(7)
  $core.bool hasSourceUrl() => $_has(6);
  @$pb.TagNumber(7)
  void clearSourceUrl() => $_clearField(7);

  @$pb.TagNumber(8)
  $core.String get idempotencyKey => $_getSZ(7);
  @$pb.TagNumber(8)
  set idempotencyKey($core.String value) => $_setString(7, value);
  @$pb.TagNumber(8)
  $core.bool hasIdempotencyKey() => $_has(7);
  @$pb.TagNumber(8)
  void clearIdempotencyKey() => $_clearField(8);
}

class AddStoryNodeResponse extends $pb.GeneratedMessage {
  factory AddStoryNodeResponse({
    StorySummary? story,
    StoryNode? node,
  }) {
    final result = AddStoryNodeResponse._();
    if (story != null) result.story = story;
    if (node != null) result.node = node;
    return result;
  }

  AddStoryNodeResponse._();

  factory AddStoryNodeResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AddStoryNodeResponse()..mergeFromBuffer(data, registry);
  factory AddStoryNodeResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AddStoryNodeResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AddStoryNodeResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.stories.v1'),
      createEmptyInstance: AddStoryNodeResponse.$_createMessage)
    ..aOM<StorySummary>(1, _omitFieldNames ? '' : 'story',
        subBuilder: StorySummary.$_createMessage)
    ..aOM<StoryNode>(2, _omitFieldNames ? '' : 'node',
        subBuilder: StoryNode.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AddStoryNodeResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AddStoryNodeResponse copyWith(void Function(AddStoryNodeResponse) updates) =>
      super.copyWith((message) => updates(message as AddStoryNodeResponse))
          as AddStoryNodeResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use AddStoryNodeResponse() / AddStoryNodeResponse.new instead')
  static AddStoryNodeResponse create() => AddStoryNodeResponse._();
  static $pb.GeneratedMessage $_createMessage() => AddStoryNodeResponse._();
  @$core.override
  AddStoryNodeResponse createEmptyInstance() => AddStoryNodeResponse._();
  @$core.pragma('dart2js:noInline')
  static AddStoryNodeResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<AddStoryNodeResponse>(
          AddStoryNodeResponse.$_createMessage);
  static AddStoryNodeResponse? _defaultInstance;

  @$pb.TagNumber(1)
  StorySummary get story => $_getN(0);
  @$pb.TagNumber(1)
  set story(StorySummary value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasStory() => $_has(0);
  @$pb.TagNumber(1)
  void clearStory() => $_clearField(1);
  @$pb.TagNumber(1)
  StorySummary ensureStory() => $_ensure(0);

  @$pb.TagNumber(2)
  StoryNode get node => $_getN(1);
  @$pb.TagNumber(2)
  set node(StoryNode value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasNode() => $_has(1);
  @$pb.TagNumber(2)
  void clearNode() => $_clearField(2);
  @$pb.TagNumber(2)
  StoryNode ensureNode() => $_ensure(1);
}

class VoteStoryNodeRequest extends $pb.GeneratedMessage {
  factory VoteStoryNodeRequest({
    $core.String? nodeId,
    StoryVote? vote,
    $core.String? idempotencyKey,
    $core.String? deviceToken,
    $core.String? postId,
  }) {
    final result = VoteStoryNodeRequest._();
    if (nodeId != null) result.nodeId = nodeId;
    if (vote != null) result.vote = vote;
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (deviceToken != null) result.deviceToken = deviceToken;
    if (postId != null) result.postId = postId;
    return result;
  }

  VoteStoryNodeRequest._();

  factory VoteStoryNodeRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      VoteStoryNodeRequest()..mergeFromBuffer(data, registry);
  factory VoteStoryNodeRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      VoteStoryNodeRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'VoteStoryNodeRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.stories.v1'),
      createEmptyInstance: VoteStoryNodeRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'nodeId')
    ..aE<StoryVote>(2, _omitFieldNames ? '' : 'vote',
        enumValues: StoryVote.values)
    ..aOS(3, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(4, _omitFieldNames ? '' : 'deviceToken')
    ..aOS(5, _omitFieldNames ? '' : 'postId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  VoteStoryNodeRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  VoteStoryNodeRequest copyWith(void Function(VoteStoryNodeRequest) updates) =>
      super.copyWith((message) => updates(message as VoteStoryNodeRequest))
          as VoteStoryNodeRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use VoteStoryNodeRequest() / VoteStoryNodeRequest.new instead')
  static VoteStoryNodeRequest create() => VoteStoryNodeRequest._();
  static $pb.GeneratedMessage $_createMessage() => VoteStoryNodeRequest._();
  @$core.override
  VoteStoryNodeRequest createEmptyInstance() => VoteStoryNodeRequest._();
  @$core.pragma('dart2js:noInline')
  static VoteStoryNodeRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<VoteStoryNodeRequest>(
          VoteStoryNodeRequest.$_createMessage);
  static VoteStoryNodeRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get nodeId => $_getSZ(0);
  @$pb.TagNumber(1)
  set nodeId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasNodeId() => $_has(0);
  @$pb.TagNumber(1)
  void clearNodeId() => $_clearField(1);

  @$pb.TagNumber(2)
  StoryVote get vote => $_getN(1);
  @$pb.TagNumber(2)
  set vote(StoryVote value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasVote() => $_has(1);
  @$pb.TagNumber(2)
  void clearVote() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get idempotencyKey => $_getSZ(2);
  @$pb.TagNumber(3)
  set idempotencyKey($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasIdempotencyKey() => $_has(2);
  @$pb.TagNumber(3)
  void clearIdempotencyKey() => $_clearField(3);

  /// device_token is the app's random per-install token (at most 128 bytes, optional). The server keeps only a keyed hash
  /// of it per node, to count at most one vote per device on a node; it is never stored or logged as sent.
  @$pb.TagNumber(4)
  $core.String get deviceToken => $_getSZ(3);
  @$pb.TagNumber(4)
  set deviceToken($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasDeviceToken() => $_has(3);
  @$pb.TagNumber(4)
  void clearDeviceToken() => $_clearField(4);

  /// The post the reader opened the story from (as GetStoryRequest.post_id). Required.
  @$pb.TagNumber(5)
  $core.String get postId => $_getSZ(4);
  @$pb.TagNumber(5)
  set postId($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasPostId() => $_has(4);
  @$pb.TagNumber(5)
  void clearPostId() => $_clearField(5);
}

class VoteStoryNodeResponse extends $pb.GeneratedMessage {
  factory VoteStoryNodeResponse({
    StoryNode? node,
    StorySummary? story,
  }) {
    final result = VoteStoryNodeResponse._();
    if (node != null) result.node = node;
    if (story != null) result.story = story;
    return result;
  }

  VoteStoryNodeResponse._();

  factory VoteStoryNodeResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      VoteStoryNodeResponse()..mergeFromBuffer(data, registry);
  factory VoteStoryNodeResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      VoteStoryNodeResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'VoteStoryNodeResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.stories.v1'),
      createEmptyInstance: VoteStoryNodeResponse.$_createMessage)
    ..aOM<StoryNode>(1, _omitFieldNames ? '' : 'node',
        subBuilder: StoryNode.$_createMessage)
    ..aOM<StorySummary>(2, _omitFieldNames ? '' : 'story',
        subBuilder: StorySummary.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  VoteStoryNodeResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  VoteStoryNodeResponse copyWith(
          void Function(VoteStoryNodeResponse) updates) =>
      super.copyWith((message) => updates(message as VoteStoryNodeResponse))
          as VoteStoryNodeResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use VoteStoryNodeResponse() / VoteStoryNodeResponse.new instead')
  static VoteStoryNodeResponse create() => VoteStoryNodeResponse._();
  static $pb.GeneratedMessage $_createMessage() => VoteStoryNodeResponse._();
  @$core.override
  VoteStoryNodeResponse createEmptyInstance() => VoteStoryNodeResponse._();
  @$core.pragma('dart2js:noInline')
  static VoteStoryNodeResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<VoteStoryNodeResponse>(
          VoteStoryNodeResponse.$_createMessage);
  static VoteStoryNodeResponse? _defaultInstance;

  @$pb.TagNumber(1)
  StoryNode get node => $_getN(0);
  @$pb.TagNumber(1)
  set node(StoryNode value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasNode() => $_has(0);
  @$pb.TagNumber(1)
  void clearNode() => $_clearField(1);
  @$pb.TagNumber(1)
  StoryNode ensureNode() => $_ensure(0);

  @$pb.TagNumber(2)
  StorySummary get story => $_getN(1);
  @$pb.TagNumber(2)
  set story(StorySummary value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasStory() => $_has(1);
  @$pb.TagNumber(2)
  void clearStory() => $_clearField(2);
  @$pb.TagNumber(2)
  StorySummary ensureStory() => $_ensure(1);
}

class ReportStoryNodeRequest extends $pb.GeneratedMessage {
  factory ReportStoryNodeRequest({
    $core.String? nodeId,
    $core.String? idempotencyKey,
    $core.String? deviceToken,
    $core.String? postId,
  }) {
    final result = ReportStoryNodeRequest._();
    if (nodeId != null) result.nodeId = nodeId;
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (deviceToken != null) result.deviceToken = deviceToken;
    if (postId != null) result.postId = postId;
    return result;
  }

  ReportStoryNodeRequest._();

  factory ReportStoryNodeRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ReportStoryNodeRequest()..mergeFromBuffer(data, registry);
  factory ReportStoryNodeRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ReportStoryNodeRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ReportStoryNodeRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.stories.v1'),
      createEmptyInstance: ReportStoryNodeRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'nodeId')
    ..aOS(2, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(3, _omitFieldNames ? '' : 'deviceToken')
    ..aOS(4, _omitFieldNames ? '' : 'postId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ReportStoryNodeRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ReportStoryNodeRequest copyWith(
          void Function(ReportStoryNodeRequest) updates) =>
      super.copyWith((message) => updates(message as ReportStoryNodeRequest))
          as ReportStoryNodeRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ReportStoryNodeRequest() / ReportStoryNodeRequest.new instead')
  static ReportStoryNodeRequest create() => ReportStoryNodeRequest._();
  static $pb.GeneratedMessage $_createMessage() => ReportStoryNodeRequest._();
  @$core.override
  ReportStoryNodeRequest createEmptyInstance() => ReportStoryNodeRequest._();
  @$core.pragma('dart2js:noInline')
  static ReportStoryNodeRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ReportStoryNodeRequest>(
          ReportStoryNodeRequest.$_createMessage);
  static ReportStoryNodeRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get nodeId => $_getSZ(0);
  @$pb.TagNumber(1)
  set nodeId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasNodeId() => $_has(0);
  @$pb.TagNumber(1)
  void clearNodeId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get idempotencyKey => $_getSZ(1);
  @$pb.TagNumber(2)
  set idempotencyKey($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasIdempotencyKey() => $_has(1);
  @$pb.TagNumber(2)
  void clearIdempotencyKey() => $_clearField(2);

  /// device_token is the same per-install token as VoteStoryNodeRequest.device_token (optional, hashed per node).
  @$pb.TagNumber(3)
  $core.String get deviceToken => $_getSZ(2);
  @$pb.TagNumber(3)
  set deviceToken($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasDeviceToken() => $_has(2);
  @$pb.TagNumber(3)
  void clearDeviceToken() => $_clearField(3);

  /// The post the reader opened the story from (as GetStoryRequest.post_id). Required.
  @$pb.TagNumber(4)
  $core.String get postId => $_getSZ(3);
  @$pb.TagNumber(4)
  set postId($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasPostId() => $_has(3);
  @$pb.TagNumber(4)
  void clearPostId() => $_clearField(4);
}

class ReportStoryNodeResponse extends $pb.GeneratedMessage {
  factory ReportStoryNodeResponse() => ReportStoryNodeResponse._();

  ReportStoryNodeResponse._();

  factory ReportStoryNodeResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ReportStoryNodeResponse()..mergeFromBuffer(data, registry);
  factory ReportStoryNodeResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ReportStoryNodeResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ReportStoryNodeResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.stories.v1'),
      createEmptyInstance: ReportStoryNodeResponse.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ReportStoryNodeResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ReportStoryNodeResponse copyWith(
          void Function(ReportStoryNodeResponse) updates) =>
      super.copyWith((message) => updates(message as ReportStoryNodeResponse))
          as ReportStoryNodeResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ReportStoryNodeResponse() / ReportStoryNodeResponse.new instead')
  static ReportStoryNodeResponse create() => ReportStoryNodeResponse._();
  static $pb.GeneratedMessage $_createMessage() => ReportStoryNodeResponse._();
  @$core.override
  ReportStoryNodeResponse createEmptyInstance() => ReportStoryNodeResponse._();
  @$core.pragma('dart2js:noInline')
  static ReportStoryNodeResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ReportStoryNodeResponse>(
          ReportStoryNodeResponse.$_createMessage);
  static ReportStoryNodeResponse? _defaultInstance;
}

/// Full Story: a shared, sourced three-act timeline (Before -> this post -> After) attached to posts that need context.
/// Many posts of the same incident (re-uploads, cropped clips) point at one story, so the context is written once.
///
/// Invisible by default. A post carries no story until someone adds context to it. Once it does,
/// dzeroth.posts.v1.Post.story carries the StorySummary, but clients draw the pill only once the story has at least one
/// PUBLISHED node (published_node_count > 0) or is SCAM_WARNING; until then the title is sent empty and the story is
/// reached from the post's menu, so the community can rate its pending context. Feeds never read nodes: Post.story is
/// read for a whole page in one batch. Nodes are read only by GetStory, when the reader opens the Full Story sheet.
///
/// Every RPC acts on a story through a post the caller can see (post_id): NOT_FOUND, the same bytes, when the post is
/// not visible to the caller (missing, deleted, withheld, a block in either direction, followers-only, a community the
/// caller may not read) or does not belong to the story.
///
/// Feature flag: FEATURE_FULL_STORY (wire name "full_story"), off by default in every environment. Every RPC answers
/// FEATURE_DISABLED (feature=full_story) while it is off for the caller, before any read; Post.story is stripped from every
/// surface while it is globally off (the kill switch). Clients show the pill, the sheet and the "Add Missing Context"
/// row only when GetMe.enabled_features lists "full_story".
///
/// Community review (the state machine, decided in one Firestore transaction per vote or report):
/// - A new node is PENDING. Any signed-in account may vote on another account's pending or published node: HELPFUL,
///   UNHELPFUL or NO_CONTEXT_NEEDED, one vote per account per node (a new vote replaces the old one).
/// - Promotion: a PENDING node with helpful_count >= 5 and helpful / (helpful + unhelpful) >= 0.75, its counted helpful
///   votes from at least 3 networks, becomes PUBLISHED, and the story's published_node_count goes up by one. A node
///   that reports would already freeze is held as FLAGGED_FOR_REVIEW instead, and a node of a SCAM_WARNING story is never
///   published by votes.
/// - Dismissal: a PENDING node with no_context_needed_count >= 3, and no-context votes at least two thirds of the
///   helpful and no-context votes together, becomes REJECTED (trolls on harmless posts). REJECTED is final and is never
///   returned by GetStory.
/// - Reports: one report per account per node. A PUBLISHED node with report_count >= 3 is frozen back to PENDING, the
///   story's published_node_count goes down by one, and the story becomes DISPUTED. It stays DISPUTED while any frozen
///   node waits for an operator.
/// - Story status after a promotion: VERIFIED once it has a published AFTER node (the outcome is known), DEVELOPING
///   otherwise.
///
/// Scam, fake promo and phishing protection: operators mark a story SCAM_WARNING with the links it is about (stored as
/// normalized keys: host and parent domains, and host + path, without scheme, www., query or fragment, so ?utm_ tracking
/// variants match). A post created with a matching link in its text is linked to that story at creation (no later scan),
/// shows the red pill at once and is left out of Explore's Viral and Recommended sources.
class StoryServiceApi {
  final $pb.RpcClient _client;

  StoryServiceApi(this._client);

  /// The story, its PUBLISHED nodes (by phase, then helpful_count descending) and its PENDING nodes (the Pending Review
  /// tab, newest first), each with the caller's own vote. NOT_FOUND for a story that does not exist, or when post_id is
  /// not visible to the caller or does not belong to the story. At most 100 nodes of each status are returned.
  $async.Future<GetStoryResponse> getStory(
          $pb.ClientContext? ctx, GetStoryRequest request) =>
      _client.invoke<GetStoryResponse>(
          ctx, 'StoryService', 'GetStory', request, GetStoryResponse());

  /// Adds one PENDING node to the story of post_id. When the post has no story yet, the call links it: to a new story
  /// named title, or, for the post's own author only, to story_id (an existing story of the same incident; never a
  /// SCAM_WARNING story, which only operators link). The link and the node are written in one transaction.
  ///
  /// Errors: VALIDATION for a bad field (field = "summary" (1-280 code points), "source_url" (an absolute http or https
  /// URL, at most 2048 bytes), "title" (1-160 code points, required when a new story is created), "phase", "story_id",
  /// "post_id"); NOT_FOUND when the post is not visible to the caller or story_id does not exist; FAILED_PRECONDITION with
  /// metadata["reason"] = "account_too_new" (accounts younger than 7 days that are not verified),
  /// "story_mismatch" (the post already belongs to another story), "link_not_allowed" (story_id on a post the caller did
  /// not write, or a SCAM_WARNING story), "story_locked" (the post's story is a SCAM_WARNING: it takes no community
  /// context), "post_kind" (a REPOST row: add context to the
  /// original), "already_added" (the caller already has a node in this phase of this story), "story_full" (100 nodes),
  /// "circular_source" (source_url is on the same root domain as a link in the post itself) or "source_too_new" (the
  /// source's root domain was registered less than 90 days ago, by its registry's RDAP record; a failed lookup allows it),
  /// "url_shortener" (source_url, or the page it redirects to, is a known link shortener) or "source_redirects" (more
  /// than 3 redirects, or a redirect that leaves the public web), "source_unreachable" (the site could not be reached
  /// within 3 seconds) or "scam_source" (the link, or the page it lands on, is flagged by a SCAM_WARNING story). The
  /// source is followed through its redirects (3 at most, 3 seconds) and the node stores the final page, which the
  /// circular-source, scam and domain-age rules judge.
  /// A replay of the same request with the same idempotency_key answers the node it created.
  $async.Future<AddStoryNodeResponse> addStoryNode(
          $pb.ClientContext? ctx, AddStoryNodeRequest request) =>
      _client.invoke<AddStoryNodeResponse>(
          ctx, 'StoryService', 'AddStoryNode', request, AddStoryNodeResponse());

  /// Records the caller's vote on a node (an upsert: a new vote replaces the caller's previous one) and applies the
  /// promotion and dismissal rules. FAILED_PRECONDITION reason "own_node" for the caller's own node, "node_closed" for a
  /// REJECTED node; NOT_FOUND for an unknown node, or when post_id is not visible to the caller or does not belong to the
  /// node's story.
  ///
  /// Only earned votes move the counters: an account older than 30 days with a verified email or a Google or Apple sign-in,
  /// not muted, not following the node's author or the post's author, the first counted vote on the node from its
  /// device, and one of the first 3 counted votes on the node from its network (/24 IPv4, /48 IPv6). Every other vote is
  /// recorded and answered the same way (the caller's own vote is reflected in the counts the caller sees), so an
  /// excluded voter cannot tell. 15 or more accounts voting helpful within 2 minutes on a PENDING node hold it as
  /// FLAGGED_FOR_REVIEW instead of promoting it (an account switching its vote back and forth counts once).
  ///
  /// Dismissal needs no_context_needed_count >= 3 and at least two thirds of the helpful and no-context votes together,
  /// so a few accounts cannot dismiss context the community finds helpful.
  $async.Future<VoteStoryNodeResponse> voteStoryNode(
          $pb.ClientContext? ctx, VoteStoryNodeRequest request) =>
      _client.invoke<VoteStoryNodeResponse>(ctx, 'StoryService',
          'VoteStoryNode', request, VoteStoryNodeResponse());

  /// Reports a node as wrong or abusive. One report per account per node (a repeat is a no-op, as is a report on a
  /// REJECTED node). Applies the freeze rule: a node frozen by reports is not promoted again by votes. A report counts
  /// toward the freeze under the same earned-vote rule as a vote (so reports cannot mass-remove a debunk); every other
  /// report is recorded and answered the same way. FAILED_PRECONDITION reason "own_node" for the caller's own node;
  /// NOT_FOUND for an unknown node, or when post_id is not visible to the caller or does not belong to the node's story.
  /// Reported nodes are listed for operators (opsctl story queue).
  $async.Future<ReportStoryNodeResponse> reportStoryNode(
          $pb.ClientContext? ctx, ReportStoryNodeRequest request) =>
      _client.invoke<ReportStoryNodeResponse>(ctx, 'StoryService',
          'ReportStoryNode', request, ReportStoryNodeResponse());
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
