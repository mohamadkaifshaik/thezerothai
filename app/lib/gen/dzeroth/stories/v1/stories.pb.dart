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

import 'package:fixnum/fixnum.dart' as $fixnum;
import 'package:protobuf/protobuf.dart' as $pb;
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as $0;

import '../../common/v1/common.pb.dart' as $1;
import 'stories.pbenum.dart';

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

export 'stories.pbenum.dart';

/// The published note shown under a post. It never says who wrote it: the sheet does, when its author asked for it.
class LeadNote extends $pb.GeneratedMessage {
  factory LeadNote({
    $core.String? nodeId,
    $core.String? summary,
    $core.String? sourceDomain,
    StoryReason? reason,
    $core.String? answerPostId,
  }) {
    final result = LeadNote._();
    if (nodeId != null) result.nodeId = nodeId;
    if (summary != null) result.summary = summary;
    if (sourceDomain != null) result.sourceDomain = sourceDomain;
    if (reason != null) result.reason = reason;
    if (answerPostId != null) result.answerPostId = answerPostId;
    return result;
  }

  LeadNote._();

  factory LeadNote.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      LeadNote()..mergeFromBuffer(data, registry);
  factory LeadNote.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      LeadNote()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'LeadNote',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.stories.v1'),
      createEmptyInstance: LeadNote.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'nodeId')
    ..aOS(2, _omitFieldNames ? '' : 'summary')
    ..aOS(3, _omitFieldNames ? '' : 'sourceDomain')
    ..aE<StoryReason>(4, _omitFieldNames ? '' : 'reason',
        enumValues: StoryReason.values)
    ..aOS(5, _omitFieldNames ? '' : 'answerPostId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  LeadNote clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  LeadNote copyWith(void Function(LeadNote) updates) =>
      super.copyWith((message) => updates(message as LeadNote)) as LeadNote;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use LeadNote() / LeadNote.new instead')
  static LeadNote create() => LeadNote._();
  static $pb.GeneratedMessage $_createMessage() => LeadNote._();
  @$core.override
  LeadNote createEmptyInstance() => LeadNote._();
  @$core.pragma('dart2js:noInline')
  static LeadNote getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<LeadNote>(LeadNote.$_createMessage);
  static LeadNote? _defaultInstance;

  /// 19-digit Snowflake.
  @$pb.TagNumber(1)
  $core.String get nodeId => $_getSZ(0);
  @$pb.TagNumber(1)
  set nodeId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasNodeId() => $_has(0);
  @$pb.TagNumber(1)
  void clearNodeId() => $_clearField(1);

  /// At most 280 code points, plain text. Empty with an answer_post_id.
  @$pb.TagNumber(2)
  $core.String get summary => $_getSZ(1);
  @$pb.TagNumber(2)
  set summary($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasSummary() => $_has(1);
  @$pb.TagNumber(2)
  void clearSummary() => $_clearField(2);

  /// The registrable root domain of its source link, as StoryNode.source_domain; empty without one.
  @$pb.TagNumber(3)
  $core.String get sourceDomain => $_getSZ(2);
  @$pb.TagNumber(3)
  set sourceDomain($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasSourceDomain() => $_has(2);
  @$pb.TagNumber(3)
  void clearSourceDomain() => $_clearField(3);

  @$pb.TagNumber(4)
  StoryReason get reason => $_getN(3);
  @$pb.TagNumber(4)
  set reason(StoryReason value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasReason() => $_has(3);
  @$pb.TagNumber(4)
  void clearReason() => $_clearField(4);

  /// As StoryNode.answer_post_id.
  @$pb.TagNumber(5)
  $core.String get answerPostId => $_getSZ(4);
  @$pb.TagNumber(5)
  set answerPostId($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasAnswerPostId() => $_has(4);
  @$pb.TagNumber(5)
  void clearAnswerPostId() => $_clearField(5);
}

/// The lightweight story every feed carries (dzeroth.posts.v1.Post.story). It carries one note at most, lead_note.
class StorySummary extends $pb.GeneratedMessage {
  factory StorySummary({
    $core.String? storyId,
    $core.String? title,
    StoryStatus? status,
    StoryType? storyType,
    $core.int? publishedNodeCount,
    $core.bool? isMisleading,
    $core.int? pendingNodeCount,
    LeadNote? leadNote,
  }) {
    final result = StorySummary._();
    if (storyId != null) result.storyId = storyId;
    if (title != null) result.title = title;
    if (status != null) result.status = status;
    if (storyType != null) result.storyType = storyType;
    if (publishedNodeCount != null)
      result.publishedNodeCount = publishedNodeCount;
    if (isMisleading != null) result.isMisleading = isMisleading;
    if (pendingNodeCount != null) result.pendingNodeCount = pendingNodeCount;
    if (leadNote != null) result.leadNote = leadNote;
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
    ..aI(7, _omitFieldNames ? '' : 'pendingNodeCount')
    ..aOM<LeadNote>(8, _omitFieldNames ? '' : 'leadNote',
        subBuilder: LeadNote.$_createMessage)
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

  /// Notes still in review (a frozen one is not counted). While nothing is published, clients draw the line that invites
  /// people to rate them, only for accounts old enough to rate (7 days).
  @$pb.TagNumber(7)
  $core.int get pendingNodeCount => $_getIZ(6);
  @$pb.TagNumber(7)
  set pendingNodeCount($core.int value) => $_setSignedInt32(6, value);
  @$pb.TagNumber(7)
  $core.bool hasPendingNodeCount() => $_has(6);
  @$pb.TagNumber(7)
  void clearPendingNodeCount() => $_clearField(7);

  /// The PUBLISHED note with the most helpful votes. Unset while there is none, on a SCAM_WARNING story, and on one whose
  /// notes were all published before the field existed (until the next vote on one of them).
  @$pb.TagNumber(8)
  LeadNote get leadNote => $_getN(7);
  @$pb.TagNumber(8)
  set leadNote(LeadNote value) => $_setField(8, value);
  @$pb.TagNumber(8)
  $core.bool hasLeadNote() => $_has(7);
  @$pb.TagNumber(8)
  void clearLeadNote() => $_clearField(8);
  @$pb.TagNumber(8)
  LeadNote ensureLeadNote() => $_ensure(7);
}

/// One piece of context. Nodes are anonymous unless their author chose to show their name (author).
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
    StoryReason? reason,
    $1.AuthorSnapshot? author,
    ContributorTier? authorTier,
    $core.String? answerPostId,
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
    if (reason != null) result.reason = reason;
    if (author != null) result.author = author;
    if (authorTier != null) result.authorTier = authorTier;
    if (answerPostId != null) result.answerPostId = answerPostId;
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
    ..aE<StoryReason>(14, _omitFieldNames ? '' : 'reason',
        enumValues: StoryReason.values)
    ..aOM<$1.AuthorSnapshot>(15, _omitFieldNames ? '' : 'author',
        subBuilder: $1.AuthorSnapshot.$_createMessage)
    ..aE<ContributorTier>(16, _omitFieldNames ? '' : 'authorTier',
        enumValues: ContributorTier.values)
    ..aOS(17, _omitFieldNames ? '' : 'answerPostId')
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

  /// At most 280 code points, plain text. Empty with an answer_post_id, except for the node's own author.
  @$pb.TagNumber(3)
  $core.String get summary => $_getSZ(2);
  @$pb.TagNumber(3)
  set summary($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasSummary() => $_has(2);
  @$pb.TagNumber(3)
  void clearSummary() => $_clearField(3);

  /// An absolute http or https URL, checked by the server; empty when the note has no source link.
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

  @$pb.TagNumber(14)
  StoryReason get reason => $_getN(13);
  @$pb.TagNumber(14)
  set reason(StoryReason value) => $_setField(14, value);
  @$pb.TagNumber(14)
  $core.bool hasReason() => $_has(13);
  @$pb.TagNumber(14)
  void clearReason() => $_clearField(14);

  /// The author, only on a PUBLISHED note whose author chose to show their name and whom the caller may see. Never on a
  /// note still in review, so nobody rates a person.
  @$pb.TagNumber(15)
  $1.AuthorSnapshot get author => $_getN(14);
  @$pb.TagNumber(15)
  set author($1.AuthorSnapshot value) => $_setField(15, value);
  @$pb.TagNumber(15)
  $core.bool hasAuthor() => $_has(14);
  @$pb.TagNumber(15)
  void clearAuthor() => $_clearField(15);
  @$pb.TagNumber(15)
  $1.AuthorSnapshot ensureAuthor() => $_ensure(14);

  /// The author's public tier, set only with author and while FEATURE_STORY_REWARDS is on for the caller.
  @$pb.TagNumber(16)
  ContributorTier get authorTier => $_getN(15);
  @$pb.TagNumber(16)
  set authorTier(ContributorTier value) => $_setField(16, value);
  @$pb.TagNumber(16)
  $core.bool hasAuthorTier() => $_has(15);
  @$pb.TagNumber(16)
  void clearAuthorTier() => $_clearField(16);

  /// The note is a post: a quote of the story's post that its author published as the full story
  /// (CreatePostRequest.full_story_reason), a 19-digit Snowflake; empty for a written note. Clients read it with GetPost,
  /// so it shows only to someone who may see it, as it is now, and its author and words are never copied here. Its author
  /// is public from the start, author (above) still only once it is published. Deleting the post removes the note.
  @$pb.TagNumber(17)
  $core.String get answerPostId => $_getSZ(16);
  @$pb.TagNumber(17)
  set answerPostId($core.String value) => $_setString(16, value);
  @$pb.TagNumber(17)
  $core.bool hasAnswerPostId() => $_has(16);
  @$pb.TagNumber(17)
  void clearAnswerPostId() => $_clearField(17);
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
    StoryReason? reason,
    $core.bool? showAuthor,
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
    if (reason != null) result.reason = reason;
    if (showAuthor != null) result.showAuthor = showAuthor;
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
    ..aE<StoryReason>(9, _omitFieldNames ? '' : 'reason',
        enumValues: StoryReason.values)
    ..aOB(10, _omitFieldNames ? '' : 'showAuthor')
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

  /// The new story's title, 1-160 code points. When the post has no story and story_id is empty it may be left empty with a
  /// reason: the server names the story after it.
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

  /// Optional. A note without one needs more helpful votes to publish and earns fewer points.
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

  @$pb.TagNumber(9)
  StoryReason get reason => $_getN(8);
  @$pb.TagNumber(9)
  set reason(StoryReason value) => $_setField(9, value);
  @$pb.TagNumber(9)
  $core.bool hasReason() => $_has(8);
  @$pb.TagNumber(9)
  void clearReason() => $_clearField(9);

  /// Show the caller's name on the note once it is published. Default false: the note is anonymous.
  @$pb.TagNumber(10)
  $core.bool get showAuthor => $_getBF(9);
  @$pb.TagNumber(10)
  set showAuthor($core.bool value) => $_setBool(9, value);
  @$pb.TagNumber(10)
  $core.bool hasShowAuthor() => $_has(9);
  @$pb.TagNumber(10)
  void clearShowAuthor() => $_clearField(10);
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

class GetContributorStatsRequest extends $pb.GeneratedMessage {
  factory GetContributorStatsRequest({
    $core.String? userId,
  }) {
    final result = GetContributorStatsRequest._();
    if (userId != null) result.userId = userId;
    return result;
  }

  GetContributorStatsRequest._();

  factory GetContributorStatsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetContributorStatsRequest()..mergeFromBuffer(data, registry);
  factory GetContributorStatsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetContributorStatsRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetContributorStatsRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.stories.v1'),
      createEmptyInstance: GetContributorStatsRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'userId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetContributorStatsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetContributorStatsRequest copyWith(
          void Function(GetContributorStatsRequest) updates) =>
      super.copyWith(
              (message) => updates(message as GetContributorStatsRequest))
          as GetContributorStatsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GetContributorStatsRequest() / GetContributorStatsRequest.new instead')
  static GetContributorStatsRequest create() => GetContributorStatsRequest._();
  static $pb.GeneratedMessage $_createMessage() =>
      GetContributorStatsRequest._();
  @$core.override
  GetContributorStatsRequest createEmptyInstance() =>
      GetContributorStatsRequest._();
  @$core.pragma('dart2js:noInline')
  static GetContributorStatsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetContributorStatsRequest>(
          GetContributorStatsRequest.$_createMessage);
  static GetContributorStatsRequest? _defaultInstance;

  /// Empty for the caller.
  @$pb.TagNumber(1)
  $core.String get userId => $_getSZ(0);
  @$pb.TagNumber(1)
  set userId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasUserId() => $_has(0);
  @$pb.TagNumber(1)
  void clearUserId() => $_clearField(1);
}

class GetContributorStatsResponse extends $pb.GeneratedMessage {
  factory GetContributorStatsResponse({
    ContributorStats? stats,
  }) {
    final result = GetContributorStatsResponse._();
    if (stats != null) result.stats = stats;
    return result;
  }

  GetContributorStatsResponse._();

  factory GetContributorStatsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetContributorStatsResponse()..mergeFromBuffer(data, registry);
  factory GetContributorStatsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetContributorStatsResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetContributorStatsResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.stories.v1'),
      createEmptyInstance: GetContributorStatsResponse.$_createMessage)
    ..aOM<ContributorStats>(1, _omitFieldNames ? '' : 'stats',
        subBuilder: ContributorStats.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetContributorStatsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetContributorStatsResponse copyWith(
          void Function(GetContributorStatsResponse) updates) =>
      super.copyWith(
              (message) => updates(message as GetContributorStatsResponse))
          as GetContributorStatsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GetContributorStatsResponse() / GetContributorStatsResponse.new instead')
  static GetContributorStatsResponse create() =>
      GetContributorStatsResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      GetContributorStatsResponse._();
  @$core.override
  GetContributorStatsResponse createEmptyInstance() =>
      GetContributorStatsResponse._();
  @$core.pragma('dart2js:noInline')
  static GetContributorStatsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetContributorStatsResponse>(
          GetContributorStatsResponse.$_createMessage);
  static GetContributorStatsResponse? _defaultInstance;

  @$pb.TagNumber(1)
  ContributorStats get stats => $_getN(0);
  @$pb.TagNumber(1)
  set stats(ContributorStats value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasStats() => $_has(0);
  @$pb.TagNumber(1)
  void clearStats() => $_clearField(1);
  @$pb.TagNumber(1)
  ContributorStats ensureStats() => $_ensure(0);
}

class ContributorStats extends $pb.GeneratedMessage {
  factory ContributorStats({
    $core.int? helpfulCount,
    $core.int? ratedCount,
    $core.int? accuracyPercent,
    $fixnum.Int64? contextPoints,
    $fixnum.Int64? peopleHelped,
    ContributorTier? tier,
    ContributorTier? nextTier,
    $core.int? nextTierHelpfulCount,
    $core.int? nextTierAccuracyPercent,
    $core.bool? tierPaused,
    $core.bool? hasNotes,
  }) {
    final result = ContributorStats._();
    if (helpfulCount != null) result.helpfulCount = helpfulCount;
    if (ratedCount != null) result.ratedCount = ratedCount;
    if (accuracyPercent != null) result.accuracyPercent = accuracyPercent;
    if (contextPoints != null) result.contextPoints = contextPoints;
    if (peopleHelped != null) result.peopleHelped = peopleHelped;
    if (tier != null) result.tier = tier;
    if (nextTier != null) result.nextTier = nextTier;
    if (nextTierHelpfulCount != null)
      result.nextTierHelpfulCount = nextTierHelpfulCount;
    if (nextTierAccuracyPercent != null)
      result.nextTierAccuracyPercent = nextTierAccuracyPercent;
    if (tierPaused != null) result.tierPaused = tierPaused;
    if (hasNotes != null) result.hasNotes = hasNotes;
    return result;
  }

  ContributorStats._();

  factory ContributorStats.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ContributorStats()..mergeFromBuffer(data, registry);
  factory ContributorStats.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ContributorStats()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ContributorStats',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.stories.v1'),
      createEmptyInstance: ContributorStats.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'helpfulCount')
    ..aI(2, _omitFieldNames ? '' : 'ratedCount')
    ..aI(3, _omitFieldNames ? '' : 'accuracyPercent')
    ..aInt64(4, _omitFieldNames ? '' : 'contextPoints')
    ..aInt64(5, _omitFieldNames ? '' : 'peopleHelped')
    ..aE<ContributorTier>(6, _omitFieldNames ? '' : 'tier',
        enumValues: ContributorTier.values)
    ..aE<ContributorTier>(7, _omitFieldNames ? '' : 'nextTier',
        enumValues: ContributorTier.values)
    ..aI(8, _omitFieldNames ? '' : 'nextTierHelpfulCount')
    ..aI(9, _omitFieldNames ? '' : 'nextTierAccuracyPercent')
    ..aOB(10, _omitFieldNames ? '' : 'tierPaused')
    ..aOB(11, _omitFieldNames ? '' : 'hasNotes')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ContributorStats clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ContributorStats copyWith(void Function(ContributorStats) updates) =>
      super.copyWith((message) => updates(message as ContributorStats))
          as ContributorStats;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ContributorStats() / ContributorStats.new instead')
  static ContributorStats create() => ContributorStats._();
  static $pb.GeneratedMessage $_createMessage() => ContributorStats._();
  @$core.override
  ContributorStats createEmptyInstance() => ContributorStats._();
  @$core.pragma('dart2js:noInline')
  static ContributorStats getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ContributorStats>(
          ContributorStats.$_createMessage);
  static ContributorStats? _defaultInstance;

  /// Notes that are published now.
  @$pb.TagNumber(1)
  $core.int get helpfulCount => $_getIZ(0);
  @$pb.TagNumber(1)
  set helpfulCount($core.int value) => $_setSignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasHelpfulCount() => $_has(0);
  @$pb.TagNumber(1)
  void clearHelpfulCount() => $_clearField(1);

  /// helpful_count plus the notes that were dismissed or rejected.
  @$pb.TagNumber(2)
  $core.int get ratedCount => $_getIZ(1);
  @$pb.TagNumber(2)
  set ratedCount($core.int value) => $_setSignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasRatedCount() => $_has(1);
  @$pb.TagNumber(2)
  void clearRatedCount() => $_clearField(2);

  /// 0-100, rounded down. Set once rated_count >= 5.
  @$pb.TagNumber(3)
  $core.int get accuracyPercent => $_getIZ(2);
  @$pb.TagNumber(3)
  set accuracyPercent($core.int value) => $_setSignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasAccuracyPercent() => $_has(2);
  @$pb.TagNumber(3)
  void clearAccuracyPercent() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get contextPoints => $_getI64(3);
  @$pb.TagNumber(4)
  set contextPoints($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasContextPoints() => $_has(3);
  @$pb.TagNumber(4)
  void clearContextPoints() => $_clearField(4);

  /// About how many people opened a timeline that shows one of these notes. It never goes down.
  @$pb.TagNumber(5)
  $fixnum.Int64 get peopleHelped => $_getI64(4);
  @$pb.TagNumber(5)
  set peopleHelped($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasPeopleHelped() => $_has(4);
  @$pb.TagNumber(5)
  void clearPeopleHelped() => $_clearField(5);

  @$pb.TagNumber(6)
  ContributorTier get tier => $_getN(5);
  @$pb.TagNumber(6)
  set tier(ContributorTier value) => $_setField(6, value);
  @$pb.TagNumber(6)
  $core.bool hasTier() => $_has(5);
  @$pb.TagNumber(6)
  void clearTier() => $_clearField(6);

  /// The rest is set only in the caller's own answer.
  ///
  /// The next tier and what it takes; UNSPECIFIED at the top.
  @$pb.TagNumber(7)
  ContributorTier get nextTier => $_getN(6);
  @$pb.TagNumber(7)
  set nextTier(ContributorTier value) => $_setField(7, value);
  @$pb.TagNumber(7)
  $core.bool hasNextTier() => $_has(6);
  @$pb.TagNumber(7)
  void clearNextTier() => $_clearField(7);

  @$pb.TagNumber(8)
  $core.int get nextTierHelpfulCount => $_getIZ(7);
  @$pb.TagNumber(8)
  set nextTierHelpfulCount($core.int value) => $_setSignedInt32(7, value);
  @$pb.TagNumber(8)
  $core.bool hasNextTierHelpfulCount() => $_has(7);
  @$pb.TagNumber(8)
  void clearNextTierHelpfulCount() => $_clearField(8);

  @$pb.TagNumber(9)
  $core.int get nextTierAccuracyPercent => $_getIZ(8);
  @$pb.TagNumber(9)
  set nextTierAccuracyPercent($core.int value) => $_setSignedInt32(8, value);
  @$pb.TagNumber(9)
  $core.bool hasNextTierAccuracyPercent() => $_has(8);
  @$pb.TagNumber(9)
  void clearNextTierAccuracyPercent() => $_clearField(9);

  /// Fewer than 60 % of the last 10 rated notes were helpful: the tier cannot rise for now.
  @$pb.TagNumber(10)
  $core.bool get tierPaused => $_getBF(9);
  @$pb.TagNumber(10)
  set tierPaused($core.bool value) => $_setBool(9, value);
  @$pb.TagNumber(10)
  $core.bool hasTierPaused() => $_has(9);
  @$pb.TagNumber(10)
  void clearTierPaused() => $_clearField(10);

  /// Notes of any status the caller added.
  @$pb.TagNumber(11)
  $core.bool get hasNotes => $_getBF(10);
  @$pb.TagNumber(11)
  set hasNotes($core.bool value) => $_setBool(10, value);
  @$pb.TagNumber(11)
  $core.bool hasHasNotes() => $_has(10);
  @$pb.TagNumber(11)
  void clearHasNotes() => $_clearField(11);
}

class ListMyStoryNodesRequest extends $pb.GeneratedMessage {
  factory ListMyStoryNodesRequest({
    $core.int? pageSize,
    $core.String? pageToken,
  }) {
    final result = ListMyStoryNodesRequest._();
    if (pageSize != null) result.pageSize = pageSize;
    if (pageToken != null) result.pageToken = pageToken;
    return result;
  }

  ListMyStoryNodesRequest._();

  factory ListMyStoryNodesRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListMyStoryNodesRequest()..mergeFromBuffer(data, registry);
  factory ListMyStoryNodesRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListMyStoryNodesRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListMyStoryNodesRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.stories.v1'),
      createEmptyInstance: ListMyStoryNodesRequest.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'pageSize')
    ..aOS(2, _omitFieldNames ? '' : 'pageToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListMyStoryNodesRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListMyStoryNodesRequest copyWith(
          void Function(ListMyStoryNodesRequest) updates) =>
      super.copyWith((message) => updates(message as ListMyStoryNodesRequest))
          as ListMyStoryNodesRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListMyStoryNodesRequest() / ListMyStoryNodesRequest.new instead')
  static ListMyStoryNodesRequest create() => ListMyStoryNodesRequest._();
  static $pb.GeneratedMessage $_createMessage() => ListMyStoryNodesRequest._();
  @$core.override
  ListMyStoryNodesRequest createEmptyInstance() => ListMyStoryNodesRequest._();
  @$core.pragma('dart2js:noInline')
  static ListMyStoryNodesRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListMyStoryNodesRequest>(
          ListMyStoryNodesRequest.$_createMessage);
  static ListMyStoryNodesRequest? _defaultInstance;

  /// 0 => 20; max 50 (clamped).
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

class MyStoryNode extends $pb.GeneratedMessage {
  factory MyStoryNode({
    StoryNode? node,
    $core.String? postId,
    $core.int? contextPoints,
    $core.bool? showsAuthor,
  }) {
    final result = MyStoryNode._();
    if (node != null) result.node = node;
    if (postId != null) result.postId = postId;
    if (contextPoints != null) result.contextPoints = contextPoints;
    if (showsAuthor != null) result.showsAuthor = showsAuthor;
    return result;
  }

  MyStoryNode._();

  factory MyStoryNode.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MyStoryNode()..mergeFromBuffer(data, registry);
  factory MyStoryNode.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MyStoryNode()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MyStoryNode',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.stories.v1'),
      createEmptyInstance: MyStoryNode.$_createMessage)
    ..aOM<StoryNode>(1, _omitFieldNames ? '' : 'node',
        subBuilder: StoryNode.$_createMessage)
    ..aOS(2, _omitFieldNames ? '' : 'postId')
    ..aI(3, _omitFieldNames ? '' : 'contextPoints')
    ..aOB(4, _omitFieldNames ? '' : 'showsAuthor')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MyStoryNode clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MyStoryNode copyWith(void Function(MyStoryNode) updates) =>
      super.copyWith((message) => updates(message as MyStoryNode))
          as MyStoryNode;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use MyStoryNode() / MyStoryNode.new instead')
  static MyStoryNode create() => MyStoryNode._();
  static $pb.GeneratedMessage $_createMessage() => MyStoryNode._();
  @$core.override
  MyStoryNode createEmptyInstance() => MyStoryNode._();
  @$core.pragma('dart2js:noInline')
  static MyStoryNode getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<MyStoryNode>(
          MyStoryNode.$_createMessage);
  static MyStoryNode? _defaultInstance;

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

  /// The post the note was added from (it may be gone).
  @$pb.TagNumber(2)
  $core.String get postId => $_getSZ(1);
  @$pb.TagNumber(2)
  set postId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPostId() => $_has(1);
  @$pb.TagNumber(2)
  void clearPostId() => $_clearField(2);

  /// The context points the note holds now.
  @$pb.TagNumber(3)
  $core.int get contextPoints => $_getIZ(2);
  @$pb.TagNumber(3)
  set contextPoints($core.int value) => $_setSignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasContextPoints() => $_has(2);
  @$pb.TagNumber(3)
  void clearContextPoints() => $_clearField(3);

  /// The author's name shows on the note while it is published.
  @$pb.TagNumber(4)
  $core.bool get showsAuthor => $_getBF(3);
  @$pb.TagNumber(4)
  set showsAuthor($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasShowsAuthor() => $_has(3);
  @$pb.TagNumber(4)
  void clearShowsAuthor() => $_clearField(4);
}

class ListMyStoryNodesResponse extends $pb.GeneratedMessage {
  factory ListMyStoryNodesResponse({
    $core.Iterable<MyStoryNode>? nodes,
    $core.String? nextPageToken,
  }) {
    final result = ListMyStoryNodesResponse._();
    if (nodes != null) result.nodes.addAll(nodes);
    if (nextPageToken != null) result.nextPageToken = nextPageToken;
    return result;
  }

  ListMyStoryNodesResponse._();

  factory ListMyStoryNodesResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListMyStoryNodesResponse()..mergeFromBuffer(data, registry);
  factory ListMyStoryNodesResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListMyStoryNodesResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListMyStoryNodesResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.stories.v1'),
      createEmptyInstance: ListMyStoryNodesResponse.$_createMessage)
    ..pPM<MyStoryNode>(1, _omitFieldNames ? '' : 'nodes',
        subBuilder: MyStoryNode.$_createMessage)
    ..aOS(2, _omitFieldNames ? '' : 'nextPageToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListMyStoryNodesResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListMyStoryNodesResponse copyWith(
          void Function(ListMyStoryNodesResponse) updates) =>
      super.copyWith((message) => updates(message as ListMyStoryNodesResponse))
          as ListMyStoryNodesResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListMyStoryNodesResponse() / ListMyStoryNodesResponse.new instead')
  static ListMyStoryNodesResponse create() => ListMyStoryNodesResponse._();
  static $pb.GeneratedMessage $_createMessage() => ListMyStoryNodesResponse._();
  @$core.override
  ListMyStoryNodesResponse createEmptyInstance() =>
      ListMyStoryNodesResponse._();
  @$core.pragma('dart2js:noInline')
  static ListMyStoryNodesResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListMyStoryNodesResponse>(
          ListMyStoryNodesResponse.$_createMessage);
  static ListMyStoryNodesResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<MyStoryNode> get nodes => $_getList(0);

  /// "" => no older notes.
  @$pb.TagNumber(2)
  $core.String get nextPageToken => $_getSZ(1);
  @$pb.TagNumber(2)
  set nextPageToken($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasNextPageToken() => $_has(1);
  @$pb.TagNumber(2)
  void clearNextPageToken() => $_clearField(2);
}

class RecordStoryReadRequest extends $pb.GeneratedMessage {
  factory RecordStoryReadRequest({
    $core.String? storyId,
    $core.String? postId,
  }) {
    final result = RecordStoryReadRequest._();
    if (storyId != null) result.storyId = storyId;
    if (postId != null) result.postId = postId;
    return result;
  }

  RecordStoryReadRequest._();

  factory RecordStoryReadRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RecordStoryReadRequest()..mergeFromBuffer(data, registry);
  factory RecordStoryReadRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RecordStoryReadRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RecordStoryReadRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.stories.v1'),
      createEmptyInstance: RecordStoryReadRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'storyId')
    ..aOS(2, _omitFieldNames ? '' : 'postId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RecordStoryReadRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RecordStoryReadRequest copyWith(
          void Function(RecordStoryReadRequest) updates) =>
      super.copyWith((message) => updates(message as RecordStoryReadRequest))
          as RecordStoryReadRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use RecordStoryReadRequest() / RecordStoryReadRequest.new instead')
  static RecordStoryReadRequest create() => RecordStoryReadRequest._();
  static $pb.GeneratedMessage $_createMessage() => RecordStoryReadRequest._();
  @$core.override
  RecordStoryReadRequest createEmptyInstance() => RecordStoryReadRequest._();
  @$core.pragma('dart2js:noInline')
  static RecordStoryReadRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RecordStoryReadRequest>(
          RecordStoryReadRequest.$_createMessage);
  static RecordStoryReadRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get storyId => $_getSZ(0);
  @$pb.TagNumber(1)
  set storyId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasStoryId() => $_has(0);
  @$pb.TagNumber(1)
  void clearStoryId() => $_clearField(1);

  /// The post the reader opened the story from (as GetStoryRequest.post_id). Required.
  @$pb.TagNumber(2)
  $core.String get postId => $_getSZ(1);
  @$pb.TagNumber(2)
  set postId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPostId() => $_has(1);
  @$pb.TagNumber(2)
  void clearPostId() => $_clearField(2);
}

class RecordStoryReadResponse extends $pb.GeneratedMessage {
  factory RecordStoryReadResponse() => RecordStoryReadResponse._();

  RecordStoryReadResponse._();

  factory RecordStoryReadResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RecordStoryReadResponse()..mergeFromBuffer(data, registry);
  factory RecordStoryReadResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RecordStoryReadResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RecordStoryReadResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.stories.v1'),
      createEmptyInstance: RecordStoryReadResponse.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RecordStoryReadResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RecordStoryReadResponse copyWith(
          void Function(RecordStoryReadResponse) updates) =>
      super.copyWith((message) => updates(message as RecordStoryReadResponse))
          as RecordStoryReadResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use RecordStoryReadResponse() / RecordStoryReadResponse.new instead')
  static RecordStoryReadResponse create() => RecordStoryReadResponse._();
  static $pb.GeneratedMessage $_createMessage() => RecordStoryReadResponse._();
  @$core.override
  RecordStoryReadResponse createEmptyInstance() => RecordStoryReadResponse._();
  @$core.pragma('dart2js:noInline')
  static RecordStoryReadResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RecordStoryReadResponse>(
          RecordStoryReadResponse.$_createMessage);
  static RecordStoryReadResponse? _defaultInstance;
}

class ListNotesToRateRequest extends $pb.GeneratedMessage {
  factory ListNotesToRateRequest({
    $core.int? pageSize,
    $core.String? pageToken,
  }) {
    final result = ListNotesToRateRequest._();
    if (pageSize != null) result.pageSize = pageSize;
    if (pageToken != null) result.pageToken = pageToken;
    return result;
  }

  ListNotesToRateRequest._();

  factory ListNotesToRateRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListNotesToRateRequest()..mergeFromBuffer(data, registry);
  factory ListNotesToRateRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListNotesToRateRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListNotesToRateRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.stories.v1'),
      createEmptyInstance: ListNotesToRateRequest.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'pageSize')
    ..aOS(2, _omitFieldNames ? '' : 'pageToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListNotesToRateRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListNotesToRateRequest copyWith(
          void Function(ListNotesToRateRequest) updates) =>
      super.copyWith((message) => updates(message as ListNotesToRateRequest))
          as ListNotesToRateRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListNotesToRateRequest() / ListNotesToRateRequest.new instead')
  static ListNotesToRateRequest create() => ListNotesToRateRequest._();
  static $pb.GeneratedMessage $_createMessage() => ListNotesToRateRequest._();
  @$core.override
  ListNotesToRateRequest createEmptyInstance() => ListNotesToRateRequest._();
  @$core.pragma('dart2js:noInline')
  static ListNotesToRateRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListNotesToRateRequest>(
          ListNotesToRateRequest.$_createMessage);
  static ListNotesToRateRequest? _defaultInstance;

  /// 0 => 20; max 30 (clamped).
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

/// A note to rate with enough of its post to judge it.
class NoteToRate extends $pb.GeneratedMessage {
  factory NoteToRate({
    StoryNode? node,
    $core.String? storyId,
    $core.String? postId,
    $1.AuthorSnapshot? postAuthor,
    $core.String? postText,
    $core.int? postMediaCount,
  }) {
    final result = NoteToRate._();
    if (node != null) result.node = node;
    if (storyId != null) result.storyId = storyId;
    if (postId != null) result.postId = postId;
    if (postAuthor != null) result.postAuthor = postAuthor;
    if (postText != null) result.postText = postText;
    if (postMediaCount != null) result.postMediaCount = postMediaCount;
    return result;
  }

  NoteToRate._();

  factory NoteToRate.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      NoteToRate()..mergeFromBuffer(data, registry);
  factory NoteToRate.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      NoteToRate()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'NoteToRate',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.stories.v1'),
      createEmptyInstance: NoteToRate.$_createMessage)
    ..aOM<StoryNode>(1, _omitFieldNames ? '' : 'node',
        subBuilder: StoryNode.$_createMessage)
    ..aOS(2, _omitFieldNames ? '' : 'storyId')
    ..aOS(3, _omitFieldNames ? '' : 'postId')
    ..aOM<$1.AuthorSnapshot>(4, _omitFieldNames ? '' : 'postAuthor',
        subBuilder: $1.AuthorSnapshot.$_createMessage)
    ..aOS(5, _omitFieldNames ? '' : 'postText')
    ..aI(6, _omitFieldNames ? '' : 'postMediaCount')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  NoteToRate clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  NoteToRate copyWith(void Function(NoteToRate) updates) =>
      super.copyWith((message) => updates(message as NoteToRate)) as NoteToRate;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use NoteToRate() / NoteToRate.new instead')
  static NoteToRate create() => NoteToRate._();
  static $pb.GeneratedMessage $_createMessage() => NoteToRate._();
  @$core.override
  NoteToRate createEmptyInstance() => NoteToRate._();
  @$core.pragma('dart2js:noInline')
  static NoteToRate getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<NoteToRate>(NoteToRate.$_createMessage);
  static NoteToRate? _defaultInstance;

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
  $core.String get storyId => $_getSZ(1);
  @$pb.TagNumber(2)
  set storyId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasStoryId() => $_has(1);
  @$pb.TagNumber(2)
  void clearStoryId() => $_clearField(2);

  /// The post the note was added from: what VoteStoryNode, ReportStoryNode and GetStory take.
  @$pb.TagNumber(3)
  $core.String get postId => $_getSZ(2);
  @$pb.TagNumber(3)
  set postId($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasPostId() => $_has(2);
  @$pb.TagNumber(3)
  void clearPostId() => $_clearField(3);

  @$pb.TagNumber(4)
  $1.AuthorSnapshot get postAuthor => $_getN(3);
  @$pb.TagNumber(4)
  set postAuthor($1.AuthorSnapshot value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasPostAuthor() => $_has(3);
  @$pb.TagNumber(4)
  void clearPostAuthor() => $_clearField(4);
  @$pb.TagNumber(4)
  $1.AuthorSnapshot ensurePostAuthor() => $_ensure(3);

  /// The post's text, as it is; empty for a post of only media.
  @$pb.TagNumber(5)
  $core.String get postText => $_getSZ(4);
  @$pb.TagNumber(5)
  set postText($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasPostText() => $_has(4);
  @$pb.TagNumber(5)
  void clearPostText() => $_clearField(5);

  /// How many photos or videos the post has.
  @$pb.TagNumber(6)
  $core.int get postMediaCount => $_getIZ(5);
  @$pb.TagNumber(6)
  set postMediaCount($core.int value) => $_setSignedInt32(5, value);
  @$pb.TagNumber(6)
  $core.bool hasPostMediaCount() => $_has(5);
  @$pb.TagNumber(6)
  void clearPostMediaCount() => $_clearField(6);
}

class ListNotesToRateResponse extends $pb.GeneratedMessage {
  factory ListNotesToRateResponse({
    $core.Iterable<NoteToRate>? notes,
    $core.String? nextPageToken,
  }) {
    final result = ListNotesToRateResponse._();
    if (notes != null) result.notes.addAll(notes);
    if (nextPageToken != null) result.nextPageToken = nextPageToken;
    return result;
  }

  ListNotesToRateResponse._();

  factory ListNotesToRateResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListNotesToRateResponse()..mergeFromBuffer(data, registry);
  factory ListNotesToRateResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListNotesToRateResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListNotesToRateResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.stories.v1'),
      createEmptyInstance: ListNotesToRateResponse.$_createMessage)
    ..pPM<NoteToRate>(1, _omitFieldNames ? '' : 'notes',
        subBuilder: NoteToRate.$_createMessage)
    ..aOS(2, _omitFieldNames ? '' : 'nextPageToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListNotesToRateResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListNotesToRateResponse copyWith(
          void Function(ListNotesToRateResponse) updates) =>
      super.copyWith((message) => updates(message as ListNotesToRateResponse))
          as ListNotesToRateResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListNotesToRateResponse() / ListNotesToRateResponse.new instead')
  static ListNotesToRateResponse create() => ListNotesToRateResponse._();
  static $pb.GeneratedMessage $_createMessage() => ListNotesToRateResponse._();
  @$core.override
  ListNotesToRateResponse createEmptyInstance() => ListNotesToRateResponse._();
  @$core.pragma('dart2js:noInline')
  static ListNotesToRateResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListNotesToRateResponse>(
          ListNotesToRateResponse.$_createMessage);
  static ListNotesToRateResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<NoteToRate> get notes => $_getList(0);

  /// "" => no more notes.
  @$pb.TagNumber(2)
  $core.String get nextPageToken => $_getSZ(1);
  @$pb.TagNumber(2)
  set nextPageToken($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasNextPageToken() => $_has(1);
  @$pb.TagNumber(2)
  void clearNextPageToken() => $_clearField(2);
}

/// Full Story: shared, sourced notes attached to posts that need context. Each says what came before or after the post
/// (phase, which clients keep but no longer draw as a timeline) and why it was added (reason).
/// Many posts of the same incident (re-uploads, cropped clips) point at one story, so the context is written once.
///
/// Invisible by default. A post carries no story until someone adds context to it. Once it does,
/// dzeroth.posts.v1.Post.story carries the StorySummary. Under the post clients draw lead_note, the most helpful PUBLISHED
/// node, and before anything is published one line that invites people to rate the pending ones (pending_node_count > 0),
/// never their words; until then the title is sent empty. Feeds never read nodes: the story keeps a copy of its lead
/// note, and Post.story is read for a whole page in one batch. Nodes are read only by GetStory, when the reader opens the
/// Full Story sheet, and by ListNotesToRate.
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
/// Community review (the state machine, decided in one Firestore transaction per vote or report). Ratings alone settle
/// every node: no state waits for an operator, who may still step in.
/// - A node is a written note (AddStoryNode) or a post that answers the story's post (CreatePostRequest.full_story_reason);
///   the rules are the same. An account adds at most one answer to a story, beside its notes.
/// - A new node is PENDING. Any signed-in account may vote on another account's pending or published node: HELPFUL,
///   UNHELPFUL or NO_CONTEXT_NEEDED, one vote per account per node (a new vote replaces the old one).
/// - Promotion: a PENDING node with a source link, helpful_count >= 3 and helpful / (helpful + unhelpful) >= 0.75, its
///   counted helpful votes from at least 2 networks, becomes PUBLISHED, and the story's published_node_count goes up by
///   one. A node without a source link needs more: 5 votes, 0.8 and 3 networks. A node that reports would already
///   freeze waits until its helpful votes outweigh them, and a node of a SCAM_WARNING story is never published by votes.
/// - Withdrawal: a PUBLISHED node with unhelpful_count >= 3, and at least as many unhelpful votes as helpful ones, goes
///   back to PENDING. It can be published again by the promotion rule, or dismissed.
/// - Dismissal: a PENDING node with at least 3 votes against it (NO_CONTEXT_NEEDED or UNHELPFUL), and those at least two
///   thirds of all its votes, becomes REJECTED (trolls on harmless posts). So does one with at least 3 reports from 2
///   networks that has more reports than helpful votes. REJECTED is final and is never returned by GetStory.
/// - Reports: one report per account per node. A PUBLISHED node with report_count >= 3 is frozen back to PENDING, the
///   story's published_node_count goes down by one, and the story becomes DISPUTED. It stays DISPUTED until the node is
///   published again (its helpful votes outweigh its reports), dismissed, or has had no vote for 7 days, which rejects it.
/// - Story status after a promotion: VERIFIED once it has a published AFTER node that says how it ended (its reason is
///   LATER_UPDATE or unset), DEVELOPING otherwise.
///
/// Contributor recognition (FEATURE_STORY_REWARDS, wire name "story_rewards", off by default): a note earns context points
/// only while it is PUBLISHED (10, or 15 with a source link), never for being submitted, and loses them when reports freeze
/// it or an operator rejects it. Tiers need both a number of published notes and an accuracy. GetContributorStats,
/// ListMyStoryNodes and RecordStoryRead answer FEATURE_DISABLED (feature=story_rewards) while it is off for the caller.
///
/// Scam, fake promo and phishing protection: operators mark a story SCAM_WARNING with the links it is about (stored as
/// normalized keys: host and parent domains, and host + path, without scheme, www., query or fragment, so ?utm_ tracking
/// variants match). A post created with a matching link in its text is linked to that story at creation (no later scan),
/// shows the red pill at once and is left out of Explore's Viral and Recommended sources.
class StoryServiceApi {
  final $pb.RpcClient _client;

  StoryServiceApi(this._client);

  /// The story, its PUBLISHED nodes (by phase, then helpful_count descending) and its PENDING nodes (newest first), each
  /// with the caller's own vote. NOT_FOUND for a story that does not exist, or when post_id is
  /// not visible to the caller or does not belong to the story. At most 100 nodes of each status are returned.
  $async.Future<GetStoryResponse> getStory(
          $pb.ClientContext? ctx, GetStoryRequest request) =>
      _client.invoke<GetStoryResponse>(
          ctx, 'StoryService', 'GetStory', request, GetStoryResponse());

  /// Adds one PENDING node to the story of post_id. When the post has no story yet, the call links it: to a new story
  /// named title, or, for the post's own author only, to story_id (an existing story of the same incident; never a
  /// SCAM_WARNING story, which only operators link). The link and the node are written in one transaction.
  ///
  /// Errors: VALIDATION for a bad field (field = "summary" (15-280 code points), "source_url" (empty, or an absolute http
  /// or https URL, at most 2048 bytes), "title" (1-160 code points, required when a new story is created without a reason), "phase", "story_id",
  /// "post_id"); NOT_FOUND when the post is not visible to the caller or story_id does not exist; FAILED_PRECONDITION with
  /// metadata["reason"] = "account_too_new" (accounts younger than 7 days that are not verified),
  /// "story_mismatch" (the post already belongs to another story), "link_not_allowed" (story_id on a post the caller did
  /// not write, or a SCAM_WARNING story), "story_locked" (the post's story is a SCAM_WARNING: it takes no community
  /// context), "post_kind" (a REPOST row: add context to the
  /// original), "already_added" (the caller already has a node in this phase of this story; in AFTER, one that says how it ended
  /// and one that does not), "daily_limit" (the account's recent notes were mostly not helpful, so it may add 5 a day),
  /// "story_full" (100 nodes),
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
  /// Only earned votes move the counters: an account older than 7 days with a verified email or a Google or Apple sign-in,
  /// not muted, the first counted vote on the node from its device, and one of the first 3 counted votes on the node from
  /// its network (/24 IPv4, /48 IPv6). A vote must also cost its caster something: HELPFUL does not count from an account
  /// that follows the node's author, and a vote against does not count from the post's author or one of their followers
  /// (their HELPFUL does: they speak against their own side). Every other vote is recorded and answered the same way (the
  /// caller's own vote is reflected in the counts the caller sees), so an excluded voter cannot tell. 15 or more accounts
  /// voting helpful within 2 minutes on a PENDING node, or a whole quorum within 2 minutes, hold it as FLAGGED_FOR_REVIEW
  /// for an hour; then the same rules settle it.
  $async.Future<VoteStoryNodeResponse> voteStoryNode(
          $pb.ClientContext? ctx, VoteStoryNodeRequest request) =>
      _client.invoke<VoteStoryNodeResponse>(ctx, 'StoryService',
          'VoteStoryNode', request, VoteStoryNodeResponse());

  /// Reports a node as wrong or abusive. One report per account per node (a repeat is a no-op, as is a report on a
  /// REJECTED node). Applies the freeze and dismissal rules. A report counts under the same earned-vote rule as a vote, and
  /// never from a follower of the post's author (so reports cannot mass-remove a debunk); every other report is recorded and answered the same way. FAILED_PRECONDITION reason "own_node" for the caller's own node;
  /// NOT_FOUND for an unknown node, or when post_id is not visible to the caller or does not belong to the node's story.
  /// Reported nodes are listed for operators (opsctl story queue).
  $async.Future<ReportStoryNodeResponse> reportStoryNode(
          $pb.ClientContext? ctx, ReportStoryNodeRequest request) =>
      _client.invoke<ReportStoryNodeResponse>(ctx, 'StoryService',
          'ReportStoryNode', request, ReportStoryNodeResponse());

  /// An account's Full Story impact. The caller's own answer counts every note they wrote. Another account's counts only
  /// the notes it chose to put its name on, so a public number never hints at who wrote an anonymous note; it is empty
  /// for an account that has none, does not exist, or is blocked in either direction.
  $async.Future<GetContributorStatsResponse> getContributorStats(
          $pb.ClientContext? ctx, GetContributorStatsRequest request) =>
      _client.invoke<GetContributorStatsResponse>(ctx, 'StoryService',
          'GetContributorStats', request, GetContributorStatsResponse());

  /// The caller's own notes, newest first, in every status (REJECTED ones included).
  $async.Future<ListMyStoryNodesResponse> listMyStoryNodes(
          $pb.ClientContext? ctx, ListMyStoryNodesRequest request) =>
      _client.invoke<ListMyStoryNodesResponse>(ctx, 'StoryService',
          'ListMyStoryNodes', request, ListMyStoryNodesResponse());

  /// Records that the caller was shown a story's published timeline ("people helped" of its notes' authors). Best effort:
  /// a repeat by the same account within a day usually counts once, the authors of its notes never count, and nothing about
  /// who read what is stored. NOT_FOUND as GetStory.
  $async.Future<RecordStoryReadResponse> recordStoryRead(
          $pb.ClientContext? ctx, RecordStoryReadRequest request) =>
      _client.invoke<RecordStoryReadResponse>(ctx, 'StoryService',
          'RecordStoryRead', request, RecordStoryReadResponse());

  /// PENDING notes the caller can rate, newest first: on posts the caller may see, not the caller's own, and none the
  /// caller has already rated or reported. Empty for an account whose vote would not count yet (younger than 7 days or
  /// without a verified contact). A page can hold fewer notes than page_size while next_page_token is set. VALIDATION for
  /// a bad page_token.
  $async.Future<ListNotesToRateResponse> listNotesToRate(
          $pb.ClientContext? ctx, ListNotesToRateRequest request) =>
      _client.invoke<ListNotesToRateResponse>(ctx, 'StoryService',
          'ListNotesToRate', request, ListNotesToRateResponse());
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
