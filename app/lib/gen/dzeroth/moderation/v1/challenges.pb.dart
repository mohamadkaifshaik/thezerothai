// This is a generated file - do not edit.
//
// Generated from dzeroth/moderation/v1/challenges.proto.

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

import '../../posts/v1/posts.pbenum.dart' as $1;
import 'challenges.pbenum.dart';

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

export 'challenges.pbenum.dart';

class Challenge extends $pb.GeneratedMessage {
  factory Challenge({
    $core.String? challengeId,
    $core.String? postId,
    $1.ContentLabel? currentLabel,
    $1.ContentLabel? proposedLabel,
    $core.Iterable<$core.String>? evidenceLinks,
    ChallengeStatus? status,
    ChallengeStage? stage,
    $core.String? authorResponse,
    $core.int? upholdVotes,
    $core.int? rejectVotes,
    $0.Timestamp? createdAt,
    $0.Timestamp? updatedAt,
  }) {
    final result = Challenge._();
    if (challengeId != null) result.challengeId = challengeId;
    if (postId != null) result.postId = postId;
    if (currentLabel != null) result.currentLabel = currentLabel;
    if (proposedLabel != null) result.proposedLabel = proposedLabel;
    if (evidenceLinks != null) result.evidenceLinks.addAll(evidenceLinks);
    if (status != null) result.status = status;
    if (stage != null) result.stage = stage;
    if (authorResponse != null) result.authorResponse = authorResponse;
    if (upholdVotes != null) result.upholdVotes = upholdVotes;
    if (rejectVotes != null) result.rejectVotes = rejectVotes;
    if (createdAt != null) result.createdAt = createdAt;
    if (updatedAt != null) result.updatedAt = updatedAt;
    return result;
  }

  Challenge._();

  factory Challenge.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Challenge()..mergeFromBuffer(data, registry);
  factory Challenge.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Challenge()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Challenge',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: Challenge.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'challengeId')
    ..aOS(2, _omitFieldNames ? '' : 'postId')
    ..aE<$1.ContentLabel>(3, _omitFieldNames ? '' : 'currentLabel',
        enumValues: $1.ContentLabel.values)
    ..aE<$1.ContentLabel>(4, _omitFieldNames ? '' : 'proposedLabel',
        enumValues: $1.ContentLabel.values)
    ..pPS(5, _omitFieldNames ? '' : 'evidenceLinks')
    ..aE<ChallengeStatus>(6, _omitFieldNames ? '' : 'status',
        enumValues: ChallengeStatus.values)
    ..aE<ChallengeStage>(7, _omitFieldNames ? '' : 'stage',
        enumValues: ChallengeStage.values)
    ..aOS(8, _omitFieldNames ? '' : 'authorResponse')
    ..aI(9, _omitFieldNames ? '' : 'upholdVotes')
    ..aI(10, _omitFieldNames ? '' : 'rejectVotes')
    ..aOM<$0.Timestamp>(11, _omitFieldNames ? '' : 'createdAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..aOM<$0.Timestamp>(12, _omitFieldNames ? '' : 'updatedAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Challenge clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Challenge copyWith(void Function(Challenge) updates) =>
      super.copyWith((message) => updates(message as Challenge)) as Challenge;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Challenge() / Challenge.new instead')
  static Challenge create() => Challenge._();
  static $pb.GeneratedMessage $_createMessage() => Challenge._();
  @$core.override
  Challenge createEmptyInstance() => Challenge._();
  @$core.pragma('dart2js:noInline')
  static Challenge getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Challenge>(Challenge.$_createMessage);
  static Challenge? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get challengeId => $_getSZ(0);
  @$pb.TagNumber(1)
  set challengeId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasChallengeId() => $_has(0);
  @$pb.TagNumber(1)
  void clearChallengeId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get postId => $_getSZ(1);
  @$pb.TagNumber(2)
  set postId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPostId() => $_has(1);
  @$pb.TagNumber(2)
  void clearPostId() => $_clearField(2);

  @$pb.TagNumber(3)
  $1.ContentLabel get currentLabel => $_getN(2);
  @$pb.TagNumber(3)
  set currentLabel($1.ContentLabel value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasCurrentLabel() => $_has(2);
  @$pb.TagNumber(3)
  void clearCurrentLabel() => $_clearField(3);

  @$pb.TagNumber(4)
  $1.ContentLabel get proposedLabel => $_getN(3);
  @$pb.TagNumber(4)
  set proposedLabel($1.ContentLabel value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasProposedLabel() => $_has(3);
  @$pb.TagNumber(4)
  void clearProposedLabel() => $_clearField(4);

  @$pb.TagNumber(5)
  $pb.PbList<$core.String> get evidenceLinks => $_getList(4);

  @$pb.TagNumber(6)
  ChallengeStatus get status => $_getN(5);
  @$pb.TagNumber(6)
  set status(ChallengeStatus value) => $_setField(6, value);
  @$pb.TagNumber(6)
  $core.bool hasStatus() => $_has(5);
  @$pb.TagNumber(6)
  void clearStatus() => $_clearField(6);

  @$pb.TagNumber(7)
  ChallengeStage get stage => $_getN(6);
  @$pb.TagNumber(7)
  set stage(ChallengeStage value) => $_setField(7, value);
  @$pb.TagNumber(7)
  $core.bool hasStage() => $_has(6);
  @$pb.TagNumber(7)
  void clearStage() => $_clearField(7);

  @$pb.TagNumber(8)
  $core.String get authorResponse => $_getSZ(7);
  @$pb.TagNumber(8)
  set authorResponse($core.String value) => $_setString(7, value);
  @$pb.TagNumber(8)
  $core.bool hasAuthorResponse() => $_has(7);
  @$pb.TagNumber(8)
  void clearAuthorResponse() => $_clearField(8);

  @$pb.TagNumber(9)
  $core.int get upholdVotes => $_getIZ(8);
  @$pb.TagNumber(9)
  set upholdVotes($core.int value) => $_setSignedInt32(8, value);
  @$pb.TagNumber(9)
  $core.bool hasUpholdVotes() => $_has(8);
  @$pb.TagNumber(9)
  void clearUpholdVotes() => $_clearField(9);

  @$pb.TagNumber(10)
  $core.int get rejectVotes => $_getIZ(9);
  @$pb.TagNumber(10)
  set rejectVotes($core.int value) => $_setSignedInt32(9, value);
  @$pb.TagNumber(10)
  $core.bool hasRejectVotes() => $_has(9);
  @$pb.TagNumber(10)
  void clearRejectVotes() => $_clearField(10);

  @$pb.TagNumber(11)
  $0.Timestamp get createdAt => $_getN(10);
  @$pb.TagNumber(11)
  set createdAt($0.Timestamp value) => $_setField(11, value);
  @$pb.TagNumber(11)
  $core.bool hasCreatedAt() => $_has(10);
  @$pb.TagNumber(11)
  void clearCreatedAt() => $_clearField(11);
  @$pb.TagNumber(11)
  $0.Timestamp ensureCreatedAt() => $_ensure(10);

  @$pb.TagNumber(12)
  $0.Timestamp get updatedAt => $_getN(11);
  @$pb.TagNumber(12)
  set updatedAt($0.Timestamp value) => $_setField(12, value);
  @$pb.TagNumber(12)
  $core.bool hasUpdatedAt() => $_has(11);
  @$pb.TagNumber(12)
  void clearUpdatedAt() => $_clearField(12);
  @$pb.TagNumber(12)
  $0.Timestamp ensureUpdatedAt() => $_ensure(11);
}

class ModLogEntry extends $pb.GeneratedMessage {
  factory ModLogEntry({
    $core.String? entryId,
    ModLogKind? kind,
    $core.String? summary,
    $0.Timestamp? createdAt,
    $1.ContentLabel? label,
    $core.bool? labelChanged,
    ModLogDecider? decidedBy,
    $core.int? upholdVotes,
    $core.int? rejectVotes,
    $core.String? text,
  }) {
    final result = ModLogEntry._();
    if (entryId != null) result.entryId = entryId;
    if (kind != null) result.kind = kind;
    if (summary != null) result.summary = summary;
    if (createdAt != null) result.createdAt = createdAt;
    if (label != null) result.label = label;
    if (labelChanged != null) result.labelChanged = labelChanged;
    if (decidedBy != null) result.decidedBy = decidedBy;
    if (upholdVotes != null) result.upholdVotes = upholdVotes;
    if (rejectVotes != null) result.rejectVotes = rejectVotes;
    if (text != null) result.text = text;
    return result;
  }

  ModLogEntry._();

  factory ModLogEntry.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ModLogEntry()..mergeFromBuffer(data, registry);
  factory ModLogEntry.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ModLogEntry()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ModLogEntry',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: ModLogEntry.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'entryId')
    ..aE<ModLogKind>(2, _omitFieldNames ? '' : 'kind',
        enumValues: ModLogKind.values)
    ..aOS(3, _omitFieldNames ? '' : 'summary')
    ..aOM<$0.Timestamp>(4, _omitFieldNames ? '' : 'createdAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..aE<$1.ContentLabel>(5, _omitFieldNames ? '' : 'label',
        enumValues: $1.ContentLabel.values)
    ..aOB(6, _omitFieldNames ? '' : 'labelChanged')
    ..aE<ModLogDecider>(7, _omitFieldNames ? '' : 'decidedBy',
        enumValues: ModLogDecider.values)
    ..aI(8, _omitFieldNames ? '' : 'upholdVotes')
    ..aI(9, _omitFieldNames ? '' : 'rejectVotes')
    ..aOS(10, _omitFieldNames ? '' : 'text')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ModLogEntry clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ModLogEntry copyWith(void Function(ModLogEntry) updates) =>
      super.copyWith((message) => updates(message as ModLogEntry))
          as ModLogEntry;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ModLogEntry() / ModLogEntry.new instead')
  static ModLogEntry create() => ModLogEntry._();
  static $pb.GeneratedMessage $_createMessage() => ModLogEntry._();
  @$core.override
  ModLogEntry createEmptyInstance() => ModLogEntry._();
  @$core.pragma('dart2js:noInline')
  static ModLogEntry getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ModLogEntry>(
          ModLogEntry.$_createMessage);
  static ModLogEntry? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get entryId => $_getSZ(0);
  @$pb.TagNumber(1)
  set entryId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasEntryId() => $_has(0);
  @$pb.TagNumber(1)
  void clearEntryId() => $_clearField(1);

  @$pb.TagNumber(2)
  ModLogKind get kind => $_getN(1);
  @$pb.TagNumber(2)
  set kind(ModLogKind value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasKind() => $_has(1);
  @$pb.TagNumber(2)
  void clearKind() => $_clearField(2);

  /// The entry in one English line, for a client that does not read the fields below.
  @$pb.TagNumber(3)
  $core.String get summary => $_getSZ(2);
  @$pb.TagNumber(3)
  set summary($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasSummary() => $_has(2);
  @$pb.TagNumber(3)
  void clearSummary() => $_clearField(3);

  @$pb.TagNumber(4)
  $0.Timestamp get createdAt => $_getN(3);
  @$pb.TagNumber(4)
  set createdAt($0.Timestamp value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasCreatedAt() => $_has(3);
  @$pb.TagNumber(4)
  void clearCreatedAt() => $_clearField(4);
  @$pb.TagNumber(4)
  $0.Timestamp ensureCreatedAt() => $_ensure(3);

  /// CHALLENGE_OPENED: the label asked for. CHALLENGE_RESOLVED: the label the post has now. UNSPECIFIED on an entry
  /// written before these fields: only summary says what happened.
  @$pb.TagNumber(5)
  $1.ContentLabel get label => $_getN(4);
  @$pb.TagNumber(5)
  set label($1.ContentLabel value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasLabel() => $_has(4);
  @$pb.TagNumber(5)
  void clearLabel() => $_clearField(5);

  /// CHALLENGE_RESOLVED: whether the label changed, who decided, and the readers' votes when they did.
  @$pb.TagNumber(6)
  $core.bool get labelChanged => $_getBF(5);
  @$pb.TagNumber(6)
  set labelChanged($core.bool value) => $_setBool(5, value);
  @$pb.TagNumber(6)
  $core.bool hasLabelChanged() => $_has(5);
  @$pb.TagNumber(6)
  void clearLabelChanged() => $_clearField(6);

  @$pb.TagNumber(7)
  ModLogDecider get decidedBy => $_getN(6);
  @$pb.TagNumber(7)
  set decidedBy(ModLogDecider value) => $_setField(7, value);
  @$pb.TagNumber(7)
  $core.bool hasDecidedBy() => $_has(6);
  @$pb.TagNumber(7)
  void clearDecidedBy() => $_clearField(7);

  @$pb.TagNumber(8)
  $core.int get upholdVotes => $_getIZ(7);
  @$pb.TagNumber(8)
  set upholdVotes($core.int value) => $_setSignedInt32(7, value);
  @$pb.TagNumber(8)
  $core.bool hasUpholdVotes() => $_has(7);
  @$pb.TagNumber(8)
  void clearUpholdVotes() => $_clearField(8);

  @$pb.TagNumber(9)
  $core.int get rejectVotes => $_getIZ(8);
  @$pb.TagNumber(9)
  set rejectVotes($core.int value) => $_setSignedInt32(8, value);
  @$pb.TagNumber(9)
  $core.bool hasRejectVotes() => $_has(8);
  @$pb.TagNumber(9)
  void clearRejectVotes() => $_clearField(9);

  /// AUTHOR_REPLIED: the author's own public words. "" when they added none.
  @$pb.TagNumber(10)
  $core.String get text => $_getSZ(9);
  @$pb.TagNumber(10)
  set text($core.String value) => $_setString(9, value);
  @$pb.TagNumber(10)
  $core.bool hasText() => $_has(9);
  @$pb.TagNumber(10)
  void clearText() => $_clearField(10);
}

class CreateChallengeRequest extends $pb.GeneratedMessage {
  factory CreateChallengeRequest({
    $core.String? idempotencyKey,
    $core.String? postId,
    $1.ContentLabel? proposedLabel,
    $core.Iterable<$core.String>? evidenceLinks,
  }) {
    final result = CreateChallengeRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (postId != null) result.postId = postId;
    if (proposedLabel != null) result.proposedLabel = proposedLabel;
    if (evidenceLinks != null) result.evidenceLinks.addAll(evidenceLinks);
    return result;
  }

  CreateChallengeRequest._();

  factory CreateChallengeRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CreateChallengeRequest()..mergeFromBuffer(data, registry);
  factory CreateChallengeRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CreateChallengeRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CreateChallengeRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: CreateChallengeRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'postId')
    ..aE<$1.ContentLabel>(3, _omitFieldNames ? '' : 'proposedLabel',
        enumValues: $1.ContentLabel.values)
    ..pPS(4, _omitFieldNames ? '' : 'evidenceLinks')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreateChallengeRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreateChallengeRequest copyWith(
          void Function(CreateChallengeRequest) updates) =>
      super.copyWith((message) => updates(message as CreateChallengeRequest))
          as CreateChallengeRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use CreateChallengeRequest() / CreateChallengeRequest.new instead')
  static CreateChallengeRequest create() => CreateChallengeRequest._();
  static $pb.GeneratedMessage $_createMessage() => CreateChallengeRequest._();
  @$core.override
  CreateChallengeRequest createEmptyInstance() => CreateChallengeRequest._();
  @$core.pragma('dart2js:noInline')
  static CreateChallengeRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CreateChallengeRequest>(
          CreateChallengeRequest.$_createMessage);
  static CreateChallengeRequest? _defaultInstance;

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

  @$pb.TagNumber(3)
  $1.ContentLabel get proposedLabel => $_getN(2);
  @$pb.TagNumber(3)
  set proposedLabel($1.ContentLabel value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasProposedLabel() => $_has(2);
  @$pb.TagNumber(3)
  void clearProposedLabel() => $_clearField(3);

  /// 1 to 3 absolute http(s) URLs supporting the proposed classification.
  @$pb.TagNumber(4)
  $pb.PbList<$core.String> get evidenceLinks => $_getList(3);
}

class CreateChallengeResponse extends $pb.GeneratedMessage {
  factory CreateChallengeResponse({
    Challenge? challenge,
  }) {
    final result = CreateChallengeResponse._();
    if (challenge != null) result.challenge = challenge;
    return result;
  }

  CreateChallengeResponse._();

  factory CreateChallengeResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CreateChallengeResponse()..mergeFromBuffer(data, registry);
  factory CreateChallengeResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CreateChallengeResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CreateChallengeResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: CreateChallengeResponse.$_createMessage)
    ..aOM<Challenge>(1, _omitFieldNames ? '' : 'challenge',
        subBuilder: Challenge.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreateChallengeResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreateChallengeResponse copyWith(
          void Function(CreateChallengeResponse) updates) =>
      super.copyWith((message) => updates(message as CreateChallengeResponse))
          as CreateChallengeResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use CreateChallengeResponse() / CreateChallengeResponse.new instead')
  static CreateChallengeResponse create() => CreateChallengeResponse._();
  static $pb.GeneratedMessage $_createMessage() => CreateChallengeResponse._();
  @$core.override
  CreateChallengeResponse createEmptyInstance() => CreateChallengeResponse._();
  @$core.pragma('dart2js:noInline')
  static CreateChallengeResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CreateChallengeResponse>(
          CreateChallengeResponse.$_createMessage);
  static CreateChallengeResponse? _defaultInstance;

  @$pb.TagNumber(1)
  Challenge get challenge => $_getN(0);
  @$pb.TagNumber(1)
  set challenge(Challenge value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasChallenge() => $_has(0);
  @$pb.TagNumber(1)
  void clearChallenge() => $_clearField(1);
  @$pb.TagNumber(1)
  Challenge ensureChallenge() => $_ensure(0);
}

class RespondToChallengeRequest extends $pb.GeneratedMessage {
  factory RespondToChallengeRequest({
    $core.String? idempotencyKey,
    $core.String? challengeId,
    $core.bool? acceptProposedLabel,
    $core.String? responseNote,
  }) {
    final result = RespondToChallengeRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (challengeId != null) result.challengeId = challengeId;
    if (acceptProposedLabel != null)
      result.acceptProposedLabel = acceptProposedLabel;
    if (responseNote != null) result.responseNote = responseNote;
    return result;
  }

  RespondToChallengeRequest._();

  factory RespondToChallengeRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RespondToChallengeRequest()..mergeFromBuffer(data, registry);
  factory RespondToChallengeRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RespondToChallengeRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RespondToChallengeRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: RespondToChallengeRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'challengeId')
    ..aOB(3, _omitFieldNames ? '' : 'acceptProposedLabel')
    ..aOS(4, _omitFieldNames ? '' : 'responseNote')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RespondToChallengeRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RespondToChallengeRequest copyWith(
          void Function(RespondToChallengeRequest) updates) =>
      super.copyWith((message) => updates(message as RespondToChallengeRequest))
          as RespondToChallengeRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use RespondToChallengeRequest() / RespondToChallengeRequest.new instead')
  static RespondToChallengeRequest create() => RespondToChallengeRequest._();
  static $pb.GeneratedMessage $_createMessage() =>
      RespondToChallengeRequest._();
  @$core.override
  RespondToChallengeRequest createEmptyInstance() =>
      RespondToChallengeRequest._();
  @$core.pragma('dart2js:noInline')
  static RespondToChallengeRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RespondToChallengeRequest>(
          RespondToChallengeRequest.$_createMessage);
  static RespondToChallengeRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get challengeId => $_getSZ(1);
  @$pb.TagNumber(2)
  set challengeId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasChallengeId() => $_has(1);
  @$pb.TagNumber(2)
  void clearChallengeId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.bool get acceptProposedLabel => $_getBF(2);
  @$pb.TagNumber(3)
  set acceptProposedLabel($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasAcceptProposedLabel() => $_has(2);
  @$pb.TagNumber(3)
  void clearAcceptProposedLabel() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get responseNote => $_getSZ(3);
  @$pb.TagNumber(4)
  set responseNote($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasResponseNote() => $_has(3);
  @$pb.TagNumber(4)
  void clearResponseNote() => $_clearField(4);
}

class RespondToChallengeResponse extends $pb.GeneratedMessage {
  factory RespondToChallengeResponse({
    Challenge? challenge,
  }) {
    final result = RespondToChallengeResponse._();
    if (challenge != null) result.challenge = challenge;
    return result;
  }

  RespondToChallengeResponse._();

  factory RespondToChallengeResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RespondToChallengeResponse()..mergeFromBuffer(data, registry);
  factory RespondToChallengeResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RespondToChallengeResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RespondToChallengeResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: RespondToChallengeResponse.$_createMessage)
    ..aOM<Challenge>(1, _omitFieldNames ? '' : 'challenge',
        subBuilder: Challenge.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RespondToChallengeResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RespondToChallengeResponse copyWith(
          void Function(RespondToChallengeResponse) updates) =>
      super.copyWith(
              (message) => updates(message as RespondToChallengeResponse))
          as RespondToChallengeResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use RespondToChallengeResponse() / RespondToChallengeResponse.new instead')
  static RespondToChallengeResponse create() => RespondToChallengeResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      RespondToChallengeResponse._();
  @$core.override
  RespondToChallengeResponse createEmptyInstance() =>
      RespondToChallengeResponse._();
  @$core.pragma('dart2js:noInline')
  static RespondToChallengeResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RespondToChallengeResponse>(
          RespondToChallengeResponse.$_createMessage);
  static RespondToChallengeResponse? _defaultInstance;

  @$pb.TagNumber(1)
  Challenge get challenge => $_getN(0);
  @$pb.TagNumber(1)
  set challenge(Challenge value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasChallenge() => $_has(0);
  @$pb.TagNumber(1)
  void clearChallenge() => $_clearField(1);
  @$pb.TagNumber(1)
  Challenge ensureChallenge() => $_ensure(0);
}

class VoteChallengeRequest extends $pb.GeneratedMessage {
  factory VoteChallengeRequest({
    $core.String? idempotencyKey,
    $core.String? challengeId,
    ChallengeVoteValue? vote,
  }) {
    final result = VoteChallengeRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (challengeId != null) result.challengeId = challengeId;
    if (vote != null) result.vote = vote;
    return result;
  }

  VoteChallengeRequest._();

  factory VoteChallengeRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      VoteChallengeRequest()..mergeFromBuffer(data, registry);
  factory VoteChallengeRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      VoteChallengeRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'VoteChallengeRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: VoteChallengeRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'challengeId')
    ..aE<ChallengeVoteValue>(3, _omitFieldNames ? '' : 'vote',
        enumValues: ChallengeVoteValue.values)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  VoteChallengeRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  VoteChallengeRequest copyWith(void Function(VoteChallengeRequest) updates) =>
      super.copyWith((message) => updates(message as VoteChallengeRequest))
          as VoteChallengeRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use VoteChallengeRequest() / VoteChallengeRequest.new instead')
  static VoteChallengeRequest create() => VoteChallengeRequest._();
  static $pb.GeneratedMessage $_createMessage() => VoteChallengeRequest._();
  @$core.override
  VoteChallengeRequest createEmptyInstance() => VoteChallengeRequest._();
  @$core.pragma('dart2js:noInline')
  static VoteChallengeRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<VoteChallengeRequest>(
          VoteChallengeRequest.$_createMessage);
  static VoteChallengeRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get challengeId => $_getSZ(1);
  @$pb.TagNumber(2)
  set challengeId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasChallengeId() => $_has(1);
  @$pb.TagNumber(2)
  void clearChallengeId() => $_clearField(2);

  @$pb.TagNumber(3)
  ChallengeVoteValue get vote => $_getN(2);
  @$pb.TagNumber(3)
  set vote(ChallengeVoteValue value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasVote() => $_has(2);
  @$pb.TagNumber(3)
  void clearVote() => $_clearField(3);
}

class VoteChallengeResponse extends $pb.GeneratedMessage {
  factory VoteChallengeResponse({
    Challenge? challenge,
  }) {
    final result = VoteChallengeResponse._();
    if (challenge != null) result.challenge = challenge;
    return result;
  }

  VoteChallengeResponse._();

  factory VoteChallengeResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      VoteChallengeResponse()..mergeFromBuffer(data, registry);
  factory VoteChallengeResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      VoteChallengeResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'VoteChallengeResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: VoteChallengeResponse.$_createMessage)
    ..aOM<Challenge>(1, _omitFieldNames ? '' : 'challenge',
        subBuilder: Challenge.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  VoteChallengeResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  VoteChallengeResponse copyWith(
          void Function(VoteChallengeResponse) updates) =>
      super.copyWith((message) => updates(message as VoteChallengeResponse))
          as VoteChallengeResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use VoteChallengeResponse() / VoteChallengeResponse.new instead')
  static VoteChallengeResponse create() => VoteChallengeResponse._();
  static $pb.GeneratedMessage $_createMessage() => VoteChallengeResponse._();
  @$core.override
  VoteChallengeResponse createEmptyInstance() => VoteChallengeResponse._();
  @$core.pragma('dart2js:noInline')
  static VoteChallengeResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<VoteChallengeResponse>(
          VoteChallengeResponse.$_createMessage);
  static VoteChallengeResponse? _defaultInstance;

  @$pb.TagNumber(1)
  Challenge get challenge => $_getN(0);
  @$pb.TagNumber(1)
  set challenge(Challenge value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasChallenge() => $_has(0);
  @$pb.TagNumber(1)
  void clearChallenge() => $_clearField(1);
  @$pb.TagNumber(1)
  Challenge ensureChallenge() => $_ensure(0);
}

class GetPostModLogRequest extends $pb.GeneratedMessage {
  factory GetPostModLogRequest({
    $core.String? postId,
    $core.int? pageSize,
    $core.String? pageToken,
  }) {
    final result = GetPostModLogRequest._();
    if (postId != null) result.postId = postId;
    if (pageSize != null) result.pageSize = pageSize;
    if (pageToken != null) result.pageToken = pageToken;
    return result;
  }

  GetPostModLogRequest._();

  factory GetPostModLogRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetPostModLogRequest()..mergeFromBuffer(data, registry);
  factory GetPostModLogRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetPostModLogRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetPostModLogRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: GetPostModLogRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'postId')
    ..aI(2, _omitFieldNames ? '' : 'pageSize')
    ..aOS(3, _omitFieldNames ? '' : 'pageToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetPostModLogRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetPostModLogRequest copyWith(void Function(GetPostModLogRequest) updates) =>
      super.copyWith((message) => updates(message as GetPostModLogRequest))
          as GetPostModLogRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GetPostModLogRequest() / GetPostModLogRequest.new instead')
  static GetPostModLogRequest create() => GetPostModLogRequest._();
  static $pb.GeneratedMessage $_createMessage() => GetPostModLogRequest._();
  @$core.override
  GetPostModLogRequest createEmptyInstance() => GetPostModLogRequest._();
  @$core.pragma('dart2js:noInline')
  static GetPostModLogRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetPostModLogRequest>(
          GetPostModLogRequest.$_createMessage);
  static GetPostModLogRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get postId => $_getSZ(0);
  @$pb.TagNumber(1)
  set postId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPostId() => $_has(0);
  @$pb.TagNumber(1)
  void clearPostId() => $_clearField(1);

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

class GetPostModLogResponse extends $pb.GeneratedMessage {
  factory GetPostModLogResponse({
    $core.Iterable<ModLogEntry>? entries,
    $core.String? nextPageToken,
    Challenge? activeChallenge,
  }) {
    final result = GetPostModLogResponse._();
    if (entries != null) result.entries.addAll(entries);
    if (nextPageToken != null) result.nextPageToken = nextPageToken;
    if (activeChallenge != null) result.activeChallenge = activeChallenge;
    return result;
  }

  GetPostModLogResponse._();

  factory GetPostModLogResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetPostModLogResponse()..mergeFromBuffer(data, registry);
  factory GetPostModLogResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetPostModLogResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetPostModLogResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: GetPostModLogResponse.$_createMessage)
    ..pPM<ModLogEntry>(1, _omitFieldNames ? '' : 'entries',
        subBuilder: ModLogEntry.$_createMessage)
    ..aOS(2, _omitFieldNames ? '' : 'nextPageToken')
    ..aOM<Challenge>(3, _omitFieldNames ? '' : 'activeChallenge',
        subBuilder: Challenge.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetPostModLogResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetPostModLogResponse copyWith(
          void Function(GetPostModLogResponse) updates) =>
      super.copyWith((message) => updates(message as GetPostModLogResponse))
          as GetPostModLogResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GetPostModLogResponse() / GetPostModLogResponse.new instead')
  static GetPostModLogResponse create() => GetPostModLogResponse._();
  static $pb.GeneratedMessage $_createMessage() => GetPostModLogResponse._();
  @$core.override
  GetPostModLogResponse createEmptyInstance() => GetPostModLogResponse._();
  @$core.pragma('dart2js:noInline')
  static GetPostModLogResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetPostModLogResponse>(
          GetPostModLogResponse.$_createMessage);
  static GetPostModLogResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<ModLogEntry> get entries => $_getList(0);

  @$pb.TagNumber(2)
  $core.String get nextPageToken => $_getSZ(1);
  @$pb.TagNumber(2)
  set nextPageToken($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasNextPageToken() => $_has(1);
  @$pb.TagNumber(2)
  void clearNextPageToken() => $_clearField(2);

  @$pb.TagNumber(3)
  Challenge get activeChallenge => $_getN(2);
  @$pb.TagNumber(3)
  set activeChallenge(Challenge value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasActiveChallenge() => $_has(2);
  @$pb.TagNumber(3)
  void clearActiveChallenge() => $_clearField(3);
  @$pb.TagNumber(3)
  Challenge ensureActiveChallenge() => $_ensure(2);
}

class ListPendingChallengesRequest extends $pb.GeneratedMessage {
  factory ListPendingChallengesRequest({
    $core.int? pageSize,
  }) {
    final result = ListPendingChallengesRequest._();
    if (pageSize != null) result.pageSize = pageSize;
    return result;
  }

  ListPendingChallengesRequest._();

  factory ListPendingChallengesRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListPendingChallengesRequest()..mergeFromBuffer(data, registry);
  factory ListPendingChallengesRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListPendingChallengesRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListPendingChallengesRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: ListPendingChallengesRequest.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'pageSize')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListPendingChallengesRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListPendingChallengesRequest copyWith(
          void Function(ListPendingChallengesRequest) updates) =>
      super.copyWith(
              (message) => updates(message as ListPendingChallengesRequest))
          as ListPendingChallengesRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListPendingChallengesRequest() / ListPendingChallengesRequest.new instead')
  static ListPendingChallengesRequest create() =>
      ListPendingChallengesRequest._();
  static $pb.GeneratedMessage $_createMessage() =>
      ListPendingChallengesRequest._();
  @$core.override
  ListPendingChallengesRequest createEmptyInstance() =>
      ListPendingChallengesRequest._();
  @$core.pragma('dart2js:noInline')
  static ListPendingChallengesRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListPendingChallengesRequest>(
          ListPendingChallengesRequest.$_createMessage);
  static ListPendingChallengesRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.int get pageSize => $_getIZ(0);
  @$pb.TagNumber(1)
  set pageSize($core.int value) => $_setSignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPageSize() => $_has(0);
  @$pb.TagNumber(1)
  void clearPageSize() => $_clearField(1);
}

class ListPendingChallengesResponse extends $pb.GeneratedMessage {
  factory ListPendingChallengesResponse({
    $core.Iterable<Challenge>? challenges,
  }) {
    final result = ListPendingChallengesResponse._();
    if (challenges != null) result.challenges.addAll(challenges);
    return result;
  }

  ListPendingChallengesResponse._();

  factory ListPendingChallengesResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListPendingChallengesResponse()..mergeFromBuffer(data, registry);
  factory ListPendingChallengesResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListPendingChallengesResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListPendingChallengesResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: ListPendingChallengesResponse.$_createMessage)
    ..pPM<Challenge>(1, _omitFieldNames ? '' : 'challenges',
        subBuilder: Challenge.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListPendingChallengesResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListPendingChallengesResponse copyWith(
          void Function(ListPendingChallengesResponse) updates) =>
      super.copyWith(
              (message) => updates(message as ListPendingChallengesResponse))
          as ListPendingChallengesResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListPendingChallengesResponse() / ListPendingChallengesResponse.new instead')
  static ListPendingChallengesResponse create() =>
      ListPendingChallengesResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      ListPendingChallengesResponse._();
  @$core.override
  ListPendingChallengesResponse createEmptyInstance() =>
      ListPendingChallengesResponse._();
  @$core.pragma('dart2js:noInline')
  static ListPendingChallengesResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListPendingChallengesResponse>(
          ListPendingChallengesResponse.$_createMessage);
  static ListPendingChallengesResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<Challenge> get challenges => $_getList(0);
}

class ChallengeServiceApi {
  final $pb.RpcClient _client;

  ChallengeServiceApi(this._client);

  /// Open a classification challenge on a visible post (FEATURE_CONTENT_CHALLENGES).
  /// Rate limited to 2 challenges/day per user and at most 1 active challenge per post.
  $async.Future<CreateChallengeResponse> createChallenge(
          $pb.ClientContext? ctx, CreateChallengeRequest request) =>
      _client.invoke<CreateChallengeResponse>(ctx, 'ChallengeService',
          'CreateChallenge', request, CreateChallengeResponse());

  /// Post author responds during AUTHOR_RESPONSE: accepting proposed_label upholds immediately;
  /// disputing advances the challenge to PEER_VALIDATION.
  $async.Future<RespondToChallengeResponse> respondToChallenge(
          $pb.ClientContext? ctx, RespondToChallengeRequest request) =>
      _client.invoke<RespondToChallengeResponse>(ctx, 'ChallengeService',
          'RespondToChallenge', request, RespondToChallengeResponse());

  /// Sampled high-reliability peer reviewer votes during PEER_VALIDATION.
  /// Quorum (3 votes) either resolves on >= 2/3 consensus or escalates to OPERATOR_REVIEW.
  $async.Future<VoteChallengeResponse> voteChallenge(
          $pb.ClientContext? ctx, VoteChallengeRequest request) =>
      _client.invoke<VoteChallengeResponse>(ctx, 'ChallengeService',
          'VoteChallenge', request, VoteChallengeResponse());

  /// User-visible open moderation log for one post (reports summary, challenges, labels, outcomes).
  /// Sanitized: never exposes reporter, challenger, or voter UIDs.
  $async.Future<GetPostModLogResponse> getPostModLog(
          $pb.ClientContext? ctx, GetPostModLogRequest request) =>
      _client.invoke<GetPostModLogResponse>(ctx, 'ChallengeService',
          'GetPostModLog', request, GetPostModLogResponse());

  /// Pending PEER_VALIDATION challenges assigned to the caller.
  $async.Future<ListPendingChallengesResponse> listPendingChallenges(
          $pb.ClientContext? ctx, ListPendingChallengesRequest request) =>
      _client.invoke<ListPendingChallengesResponse>(ctx, 'ChallengeService',
          'ListPendingChallenges', request, ListPendingChallengesResponse());
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
