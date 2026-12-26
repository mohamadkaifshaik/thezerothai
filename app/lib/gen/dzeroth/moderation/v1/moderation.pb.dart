// This is a generated file - do not edit.
//
// Generated from dzeroth/moderation/v1/moderation.proto.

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

import 'moderation.pbenum.dart';

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

export 'moderation.pbenum.dart';

class ReportContentRequest extends $pb.GeneratedMessage {
  factory ReportContentRequest({
    $core.String? idempotencyKey,
    ReportTargetType? targetType,
    $core.String? targetId,
    ReportReason? reason,
    $core.String? note,
    $core.List<$core.int>? messagePayload,
    $core.String? deviceToken,
    $core.Iterable<ReportedMessageEdit>? messageEdits,
  }) {
    final result = ReportContentRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (targetType != null) result.targetType = targetType;
    if (targetId != null) result.targetId = targetId;
    if (reason != null) result.reason = reason;
    if (note != null) result.note = note;
    if (messagePayload != null) result.messagePayload = messagePayload;
    if (deviceToken != null) result.deviceToken = deviceToken;
    if (messageEdits != null) result.messageEdits.addAll(messageEdits);
    return result;
  }

  ReportContentRequest._();

  factory ReportContentRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ReportContentRequest()..mergeFromBuffer(data, registry);
  factory ReportContentRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ReportContentRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ReportContentRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: ReportContentRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aE<ReportTargetType>(2, _omitFieldNames ? '' : 'targetType',
        enumValues: ReportTargetType.values)
    ..aOS(3, _omitFieldNames ? '' : 'targetId')
    ..aE<ReportReason>(4, _omitFieldNames ? '' : 'reason',
        enumValues: ReportReason.values)
    ..aOS(5, _omitFieldNames ? '' : 'note')
    ..a<$core.List<$core.int>>(
        6, _omitFieldNames ? '' : 'messagePayload', $pb.PbFieldType.OY)
    ..aOS(7, _omitFieldNames ? '' : 'deviceToken')
    ..pPM<ReportedMessageEdit>(8, _omitFieldNames ? '' : 'messageEdits',
        subBuilder: ReportedMessageEdit.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ReportContentRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ReportContentRequest copyWith(void Function(ReportContentRequest) updates) =>
      super.copyWith((message) => updates(message as ReportContentRequest))
          as ReportContentRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ReportContentRequest() / ReportContentRequest.new instead')
  static ReportContentRequest create() => ReportContentRequest._();
  static $pb.GeneratedMessage $_createMessage() => ReportContentRequest._();
  @$core.override
  ReportContentRequest createEmptyInstance() => ReportContentRequest._();
  @$core.pragma('dart2js:noInline')
  static ReportContentRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ReportContentRequest>(
          ReportContentRequest.$_createMessage);
  static ReportContentRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  @$pb.TagNumber(2)
  ReportTargetType get targetType => $_getN(1);
  @$pb.TagNumber(2)
  set targetType(ReportTargetType value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasTargetType() => $_has(1);
  @$pb.TagNumber(2)
  void clearTargetType() => $_clearField(2);

  /// A user id only for REPORT_TARGET_TYPE_ACCOUNT (see the enum for every other shape), hence CONDITIONAL.
  @$pb.TagNumber(3)
  $core.String get targetId => $_getSZ(2);
  @$pb.TagNumber(3)
  set targetId($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasTargetId() => $_has(2);
  @$pb.TagNumber(3)
  void clearTargetId() => $_clearField(3);

  @$pb.TagNumber(4)
  ReportReason get reason => $_getN(3);
  @$pb.TagNumber(4)
  set reason(ReportReason value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasReason() => $_has(3);
  @$pb.TagNumber(4)
  void clearReason() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get note => $_getSZ(4);
  @$pb.TagNumber(5)
  set note($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasNote() => $_has(4);
  @$pb.TagNumber(5)
  void clearNote() => $_clearField(5);

  /// REPORT_TARGET_TYPE_MESSAGE of an end-to-end encrypted message only: the exact dzeroth.messaging.v1.MessageContent
  /// bytes the reporter's device decrypted from that message (the bytes as decrypted, never re-serialized: protobuf
  /// encoding is not canonical). Required for an encrypted message, 1-8192 bytes; must be empty for every other target,
  /// a plaintext message included; else INVALID_ARGUMENT + VALIDATION metadata["field"] = "message_payload". Bytes that
  /// are not well-formed protobuf wire data are accepted only when they match the commitment (the evidence is then
  /// marked undecodable and no text is stored), else the same VALIDATION; invalid UTF-8 in text is replaced by U+FFFD.
  /// Every other MESSAGE rule is unchanged (a participant
  /// reports the peer's VISIBLE message; FEATURE_MESSAGING not globally off; the reports quota). FEATURE_E2EE_DM is not
  /// needed.
  /// Verification: the server computes SHA-256 over the 12 ASCII bytes "dz-report-v1" (no terminator) followed by these
  /// bytes, and compares it in constant time with the message's stored report_commitment (messaging.v1
  /// Message.report_commitment). Equal => the evidence is marked verified: a moderator knows this is what the sender
  /// sent. Different, or the commitment is already gone (removed 30 days after the send) => the report is still
  /// accepted, marked unverified (supplied by the reporter). The answer is the same success in both cases.
  /// Evidence: the payload's text and shared_post_id are kept in the report evidence with the existing retention, so a
  /// reported encrypted message is readable by the operator; report_key is never stored. This is the only place the
  /// server reads message content of an encrypted conversation, and only what the reporter discloses.
  @$pb.TagNumber(6)
  $core.List<$core.int> get messagePayload => $_getN(5);
  @$pb.TagNumber(6)
  set messagePayload($core.List<$core.int> value) => $_setBytes(5, value);
  @$pb.TagNumber(6)
  $core.bool hasMessagePayload() => $_has(5);
  @$pb.TagNumber(6)
  void clearMessagePayload() => $_clearField(6);

  /// Optional client install token (<= 128 printable chars), hashed server-side via keyed HMAC for
  /// anti-brigading cluster detection (FEATURE_REPORT_INTEGRITY). Never stored raw.
  @$pb.TagNumber(7)
  $core.String get deviceToken => $_getSZ(6);
  @$pb.TagNumber(7)
  set deviceToken($core.String value) => $_setString(6, value);
  @$pb.TagNumber(7)
  $core.bool hasDeviceToken() => $_has(6);
  @$pb.TagNumber(7)
  void clearDeviceToken() => $_clearField(7);

  /// REPORT_TARGET_TYPE_MESSAGE and REPORT_TARGET_TYPE_GROUP_MESSAGE of an end-to-end encrypted message only: the edits of
  /// that message the reporter's device holds, oldest first, at most 5. message_payload is then the message as it was
  /// first sent, so neither the first text nor a later one can be hidden by another edit. Each message_id is 32
  /// lower-case hex, distinct and not the reported message's; each payload is 1-8192 bytes; anything else, or any edit
  /// for another target or for a plaintext message, => VALIDATION metadata["field"] = "message_edits".
  /// Each edit is checked against the commitment of its own control message, exactly as message_payload is, and carries
  /// its own verdict. An entry that is not an edit of the reported message by the same sender is left out of the
  /// evidence; it never refuses the report (the bytes are the sender's, so they must not make a message unreportable).
  @$pb.TagNumber(8)
  $pb.PbList<ReportedMessageEdit> get messageEdits => $_getList(7);
}

/// One encrypted edit the reporter discloses.
class ReportedMessageEdit extends $pb.GeneratedMessage {
  factory ReportedMessageEdit({
    $core.String? messageId,
    $core.List<$core.int>? payload,
  }) {
    final result = ReportedMessageEdit._();
    if (messageId != null) result.messageId = messageId;
    if (payload != null) result.payload = payload;
    return result;
  }

  ReportedMessageEdit._();

  factory ReportedMessageEdit.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ReportedMessageEdit()..mergeFromBuffer(data, registry);
  factory ReportedMessageEdit.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ReportedMessageEdit()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ReportedMessageEdit',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: ReportedMessageEdit.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'messageId')
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'payload', $pb.PbFieldType.OY)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ReportedMessageEdit clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ReportedMessageEdit copyWith(void Function(ReportedMessageEdit) updates) =>
      super.copyWith((message) => updates(message as ReportedMessageEdit))
          as ReportedMessageEdit;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use ReportedMessageEdit() / ReportedMessageEdit.new instead')
  static ReportedMessageEdit create() => ReportedMessageEdit._();
  static $pb.GeneratedMessage $_createMessage() => ReportedMessageEdit._();
  @$core.override
  ReportedMessageEdit createEmptyInstance() => ReportedMessageEdit._();
  @$core.pragma('dart2js:noInline')
  static ReportedMessageEdit getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ReportedMessageEdit>(
          ReportedMessageEdit.$_createMessage);
  static ReportedMessageEdit? _defaultInstance;

  /// The id of the control message that carried the edit.
  @$pb.TagNumber(1)
  $core.String get messageId => $_getSZ(0);
  @$pb.TagNumber(1)
  set messageId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasMessageId() => $_has(0);
  @$pb.TagNumber(1)
  void clearMessageId() => $_clearField(1);

  /// The exact dzeroth.messaging.v1.MessageContent bytes the reporter's device decrypted from it.
  @$pb.TagNumber(2)
  $core.List<$core.int> get payload => $_getN(1);
  @$pb.TagNumber(2)
  set payload($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPayload() => $_has(1);
  @$pb.TagNumber(2)
  void clearPayload() => $_clearField(2);
}

class ReportContentResponse extends $pb.GeneratedMessage {
  factory ReportContentResponse({
    $core.String? reportId,
    $core.bool? alreadyReported,
  }) {
    final result = ReportContentResponse._();
    if (reportId != null) result.reportId = reportId;
    if (alreadyReported != null) result.alreadyReported = alreadyReported;
    return result;
  }

  ReportContentResponse._();

  factory ReportContentResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ReportContentResponse()..mergeFromBuffer(data, registry);
  factory ReportContentResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ReportContentResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ReportContentResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: ReportContentResponse.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'reportId')
    ..aOB(2, _omitFieldNames ? '' : 'alreadyReported')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ReportContentResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ReportContentResponse copyWith(
          void Function(ReportContentResponse) updates) =>
      super.copyWith((message) => updates(message as ReportContentResponse))
          as ReportContentResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ReportContentResponse() / ReportContentResponse.new instead')
  static ReportContentResponse create() => ReportContentResponse._();
  static $pb.GeneratedMessage $_createMessage() => ReportContentResponse._();
  @$core.override
  ReportContentResponse createEmptyInstance() => ReportContentResponse._();
  @$core.pragma('dart2js:noInline')
  static ReportContentResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ReportContentResponse>(
          ReportContentResponse.$_createMessage);
  static ReportContentResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get reportId => $_getSZ(0);
  @$pb.TagNumber(1)
  set reportId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasReportId() => $_has(0);
  @$pb.TagNumber(1)
  void clearReportId() => $_clearField(1);

  /// True when this reporter had already reported this target; nothing was written.
  @$pb.TagNumber(2)
  $core.bool get alreadyReported => $_getBF(1);
  @$pb.TagNumber(2)
  set alreadyReported($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasAlreadyReported() => $_has(1);
  @$pb.TagNumber(2)
  void clearAlreadyReported() => $_clearField(2);
}

class ReasonCount extends $pb.GeneratedMessage {
  factory ReasonCount({
    ReportReason? reason,
    $core.int? count,
  }) {
    final result = ReasonCount._();
    if (reason != null) result.reason = reason;
    if (count != null) result.count = count;
    return result;
  }

  ReasonCount._();

  factory ReasonCount.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ReasonCount()..mergeFromBuffer(data, registry);
  factory ReasonCount.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ReasonCount()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ReasonCount',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: ReasonCount.$_createMessage)
    ..aE<ReportReason>(1, _omitFieldNames ? '' : 'reason',
        enumValues: ReportReason.values)
    ..aI(2, _omitFieldNames ? '' : 'count')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ReasonCount clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ReasonCount copyWith(void Function(ReasonCount) updates) =>
      super.copyWith((message) => updates(message as ReasonCount))
          as ReasonCount;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ReasonCount() / ReasonCount.new instead')
  static ReasonCount create() => ReasonCount._();
  static $pb.GeneratedMessage $_createMessage() => ReasonCount._();
  @$core.override
  ReasonCount createEmptyInstance() => ReasonCount._();
  @$core.pragma('dart2js:noInline')
  static ReasonCount getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ReasonCount>(
          ReasonCount.$_createMessage);
  static ReasonCount? _defaultInstance;

  @$pb.TagNumber(1)
  ReportReason get reason => $_getN(0);
  @$pb.TagNumber(1)
  set reason(ReportReason value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasReason() => $_has(0);
  @$pb.TagNumber(1)
  void clearReason() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.int get count => $_getIZ(1);
  @$pb.TagNumber(2)
  set count($core.int value) => $_setSignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasCount() => $_has(1);
  @$pb.TagNumber(2)
  void clearCount() => $_clearField(2);
}

class ModerationCase extends $pb.GeneratedMessage {
  factory ModerationCase({
    $core.String? caseId,
    ReportTargetType? targetType,
    $core.String? targetId,
    $core.String? targetOwnerId,
    CaseState? state,
    CaseSeverity? severity,
    $fixnum.Int64? priority,
    $core.int? reporterCount,
    $core.double? weightedReporters,
    $core.Iterable<ReasonCount>? reasons,
    $0.Timestamp? firstReportedAt,
    $0.Timestamp? lastReportedAt,
    $core.String? claimedBy,
    $0.Timestamp? claimExpiresAt,
    $fixnum.Int64? version,
    CaseAction? resolution,
    $core.String? ruleCode,
    $0.Timestamp? resolvedAt,
    $core.bool? preservationHold,
    $core.Iterable<$core.String>? linkFlags,
    ReportClusterSummary? cluster,
  }) {
    final result = ModerationCase._();
    if (caseId != null) result.caseId = caseId;
    if (targetType != null) result.targetType = targetType;
    if (targetId != null) result.targetId = targetId;
    if (targetOwnerId != null) result.targetOwnerId = targetOwnerId;
    if (state != null) result.state = state;
    if (severity != null) result.severity = severity;
    if (priority != null) result.priority = priority;
    if (reporterCount != null) result.reporterCount = reporterCount;
    if (weightedReporters != null) result.weightedReporters = weightedReporters;
    if (reasons != null) result.reasons.addAll(reasons);
    if (firstReportedAt != null) result.firstReportedAt = firstReportedAt;
    if (lastReportedAt != null) result.lastReportedAt = lastReportedAt;
    if (claimedBy != null) result.claimedBy = claimedBy;
    if (claimExpiresAt != null) result.claimExpiresAt = claimExpiresAt;
    if (version != null) result.version = version;
    if (resolution != null) result.resolution = resolution;
    if (ruleCode != null) result.ruleCode = ruleCode;
    if (resolvedAt != null) result.resolvedAt = resolvedAt;
    if (preservationHold != null) result.preservationHold = preservationHold;
    if (linkFlags != null) result.linkFlags.addAll(linkFlags);
    if (cluster != null) result.cluster = cluster;
    return result;
  }

  ModerationCase._();

  factory ModerationCase.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ModerationCase()..mergeFromBuffer(data, registry);
  factory ModerationCase.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ModerationCase()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ModerationCase',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: ModerationCase.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'caseId')
    ..aE<ReportTargetType>(2, _omitFieldNames ? '' : 'targetType',
        enumValues: ReportTargetType.values)
    ..aOS(3, _omitFieldNames ? '' : 'targetId')
    ..aOS(4, _omitFieldNames ? '' : 'targetOwnerId')
    ..aE<CaseState>(5, _omitFieldNames ? '' : 'state',
        enumValues: CaseState.values)
    ..aE<CaseSeverity>(6, _omitFieldNames ? '' : 'severity',
        enumValues: CaseSeverity.values)
    ..aInt64(7, _omitFieldNames ? '' : 'priority')
    ..aI(8, _omitFieldNames ? '' : 'reporterCount')
    ..aD(9, _omitFieldNames ? '' : 'weightedReporters')
    ..pPM<ReasonCount>(10, _omitFieldNames ? '' : 'reasons',
        subBuilder: ReasonCount.$_createMessage)
    ..aOM<$0.Timestamp>(11, _omitFieldNames ? '' : 'firstReportedAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..aOM<$0.Timestamp>(12, _omitFieldNames ? '' : 'lastReportedAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..aOS(13, _omitFieldNames ? '' : 'claimedBy')
    ..aOM<$0.Timestamp>(14, _omitFieldNames ? '' : 'claimExpiresAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..aInt64(15, _omitFieldNames ? '' : 'version')
    ..aE<CaseAction>(16, _omitFieldNames ? '' : 'resolution',
        enumValues: CaseAction.values)
    ..aOS(17, _omitFieldNames ? '' : 'ruleCode')
    ..aOM<$0.Timestamp>(18, _omitFieldNames ? '' : 'resolvedAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..aOB(19, _omitFieldNames ? '' : 'preservationHold')
    ..pPS(20, _omitFieldNames ? '' : 'linkFlags')
    ..aOM<ReportClusterSummary>(21, _omitFieldNames ? '' : 'cluster',
        subBuilder: ReportClusterSummary.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ModerationCase clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ModerationCase copyWith(void Function(ModerationCase) updates) =>
      super.copyWith((message) => updates(message as ModerationCase))
          as ModerationCase;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ModerationCase() / ModerationCase.new instead')
  static ModerationCase create() => ModerationCase._();
  static $pb.GeneratedMessage $_createMessage() => ModerationCase._();
  @$core.override
  ModerationCase createEmptyInstance() => ModerationCase._();
  @$core.pragma('dart2js:noInline')
  static ModerationCase getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ModerationCase>(
          ModerationCase.$_createMessage);
  static ModerationCase? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get caseId => $_getSZ(0);
  @$pb.TagNumber(1)
  set caseId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasCaseId() => $_has(0);
  @$pb.TagNumber(1)
  void clearCaseId() => $_clearField(1);

  @$pb.TagNumber(2)
  ReportTargetType get targetType => $_getN(1);
  @$pb.TagNumber(2)
  set targetType(ReportTargetType value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasTargetType() => $_has(1);
  @$pb.TagNumber(2)
  void clearTargetType() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get targetId => $_getSZ(2);
  @$pb.TagNumber(3)
  set targetId($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasTargetId() => $_has(2);
  @$pb.TagNumber(3)
  void clearTargetId() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get targetOwnerId => $_getSZ(3);
  @$pb.TagNumber(4)
  set targetOwnerId($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasTargetOwnerId() => $_has(3);
  @$pb.TagNumber(4)
  void clearTargetOwnerId() => $_clearField(4);

  @$pb.TagNumber(5)
  CaseState get state => $_getN(4);
  @$pb.TagNumber(5)
  set state(CaseState value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasState() => $_has(4);
  @$pb.TagNumber(5)
  void clearState() => $_clearField(5);

  @$pb.TagNumber(6)
  CaseSeverity get severity => $_getN(5);
  @$pb.TagNumber(6)
  set severity(CaseSeverity value) => $_setField(6, value);
  @$pb.TagNumber(6)
  $core.bool hasSeverity() => $_has(5);
  @$pb.TagNumber(6)
  void clearSeverity() => $_clearField(6);

  /// Higher first. Derived from severity and the weighted reporter count; never set by a client.
  @$pb.TagNumber(7)
  $fixnum.Int64 get priority => $_getI64(6);
  @$pb.TagNumber(7)
  set priority($fixnum.Int64 value) => $_setInt64(6, value);
  @$pb.TagNumber(7)
  $core.bool hasPriority() => $_has(6);
  @$pb.TagNumber(7)
  void clearPriority() => $_clearField(7);

  /// Distinct reporters, and their sum of trust weights (1 established, 0.5 under a week, 0.2 under a day).
  @$pb.TagNumber(8)
  $core.int get reporterCount => $_getIZ(7);
  @$pb.TagNumber(8)
  set reporterCount($core.int value) => $_setSignedInt32(7, value);
  @$pb.TagNumber(8)
  $core.bool hasReporterCount() => $_has(7);
  @$pb.TagNumber(8)
  void clearReporterCount() => $_clearField(8);

  @$pb.TagNumber(9)
  $core.double get weightedReporters => $_getN(8);
  @$pb.TagNumber(9)
  set weightedReporters($core.double value) => $_setDouble(8, value);
  @$pb.TagNumber(9)
  $core.bool hasWeightedReporters() => $_has(8);
  @$pb.TagNumber(9)
  void clearWeightedReporters() => $_clearField(9);

  @$pb.TagNumber(10)
  $pb.PbList<ReasonCount> get reasons => $_getList(9);

  @$pb.TagNumber(11)
  $0.Timestamp get firstReportedAt => $_getN(10);
  @$pb.TagNumber(11)
  set firstReportedAt($0.Timestamp value) => $_setField(11, value);
  @$pb.TagNumber(11)
  $core.bool hasFirstReportedAt() => $_has(10);
  @$pb.TagNumber(11)
  void clearFirstReportedAt() => $_clearField(11);
  @$pb.TagNumber(11)
  $0.Timestamp ensureFirstReportedAt() => $_ensure(10);

  @$pb.TagNumber(12)
  $0.Timestamp get lastReportedAt => $_getN(11);
  @$pb.TagNumber(12)
  set lastReportedAt($0.Timestamp value) => $_setField(12, value);
  @$pb.TagNumber(12)
  $core.bool hasLastReportedAt() => $_has(11);
  @$pb.TagNumber(12)
  void clearLastReportedAt() => $_clearField(12);
  @$pb.TagNumber(12)
  $0.Timestamp ensureLastReportedAt() => $_ensure(11);

  /// Set while IN_REVIEW with a live lease.
  @$pb.TagNumber(13)
  $core.String get claimedBy => $_getSZ(12);
  @$pb.TagNumber(13)
  set claimedBy($core.String value) => $_setString(12, value);
  @$pb.TagNumber(13)
  $core.bool hasClaimedBy() => $_has(12);
  @$pb.TagNumber(13)
  void clearClaimedBy() => $_clearField(13);

  @$pb.TagNumber(14)
  $0.Timestamp get claimExpiresAt => $_getN(13);
  @$pb.TagNumber(14)
  set claimExpiresAt($0.Timestamp value) => $_setField(14, value);
  @$pb.TagNumber(14)
  $core.bool hasClaimExpiresAt() => $_has(13);
  @$pb.TagNumber(14)
  void clearClaimExpiresAt() => $_clearField(14);
  @$pb.TagNumber(14)
  $0.Timestamp ensureClaimExpiresAt() => $_ensure(13);

  /// Optimistic-lock version; send it back as expected_version.
  @$pb.TagNumber(15)
  $fixnum.Int64 get version => $_getI64(14);
  @$pb.TagNumber(15)
  set version($fixnum.Int64 value) => $_setInt64(14, value);
  @$pb.TagNumber(15)
  $core.bool hasVersion() => $_has(14);
  @$pb.TagNumber(15)
  void clearVersion() => $_clearField(15);

  @$pb.TagNumber(16)
  CaseAction get resolution => $_getN(15);
  @$pb.TagNumber(16)
  set resolution(CaseAction value) => $_setField(16, value);
  @$pb.TagNumber(16)
  $core.bool hasResolution() => $_has(15);
  @$pb.TagNumber(16)
  void clearResolution() => $_clearField(16);

  @$pb.TagNumber(17)
  $core.String get ruleCode => $_getSZ(16);
  @$pb.TagNumber(17)
  set ruleCode($core.String value) => $_setString(16, value);
  @$pb.TagNumber(17)
  $core.bool hasRuleCode() => $_has(16);
  @$pb.TagNumber(17)
  void clearRuleCode() => $_clearField(17);

  @$pb.TagNumber(18)
  $0.Timestamp get resolvedAt => $_getN(17);
  @$pb.TagNumber(18)
  set resolvedAt($0.Timestamp value) => $_setField(18, value);
  @$pb.TagNumber(18)
  $core.bool hasResolvedAt() => $_has(17);
  @$pb.TagNumber(18)
  void clearResolvedAt() => $_clearField(18);
  @$pb.TagNumber(18)
  $0.Timestamp ensureResolvedAt() => $_ensure(17);

  /// Preservation hold (a CHILD_SAFETY report, or placed by an ADMIN): nothing of the case expires and account deletion
  /// of the target keeps it. Released only by an ADMIN (opsctl reports release-hold).
  @$pb.TagNumber(19)
  $core.bool get preservationHold => $_getBF(18);
  @$pb.TagNumber(19)
  set preservationHold($core.bool value) => $_setBool(18, value);
  @$pb.TagNumber(19)
  $core.bool hasPreservationHold() => $_has(18);
  @$pb.TagNumber(19)
  void clearPreservationHold() => $_clearField(19);

  /// Server-computed phishing/spam signals of the links in the reported snapshots (SHORTENER, IP_HOST, PUNYCODE,
  /// USERINFO, LOOKALIKE, RISKY_TLD, CREDENTIAL_BAIT, MANY_LINKS), sorted; never from a client.
  @$pb.TagNumber(20)
  $pb.PbList<$core.String> get linkFlags => $_getList(19);

  /// Anti-brigading cluster summary computed from reports on this target (FEATURE_REPORT_INTEGRITY).
  @$pb.TagNumber(21)
  ReportClusterSummary get cluster => $_getN(20);
  @$pb.TagNumber(21)
  set cluster(ReportClusterSummary value) => $_setField(21, value);
  @$pb.TagNumber(21)
  $core.bool hasCluster() => $_has(20);
  @$pb.TagNumber(21)
  void clearCluster() => $_clearField(21);
  @$pb.TagNumber(21)
  ReportClusterSummary ensureCluster() => $_ensure(20);
}

class ReportClusterSummary extends $pb.GeneratedMessage {
  factory ReportClusterSummary({
    $core.int? uniqueDevices,
    $core.int? uniqueSubnets,
    $core.int? burstCount5m,
    $core.int? youngAccountCount,
    $0.Timestamp? lastBurstAt,
    $core.bool? lockedDown,
  }) {
    final result = ReportClusterSummary._();
    if (uniqueDevices != null) result.uniqueDevices = uniqueDevices;
    if (uniqueSubnets != null) result.uniqueSubnets = uniqueSubnets;
    if (burstCount5m != null) result.burstCount5m = burstCount5m;
    if (youngAccountCount != null) result.youngAccountCount = youngAccountCount;
    if (lastBurstAt != null) result.lastBurstAt = lastBurstAt;
    if (lockedDown != null) result.lockedDown = lockedDown;
    return result;
  }

  ReportClusterSummary._();

  factory ReportClusterSummary.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ReportClusterSummary()..mergeFromBuffer(data, registry);
  factory ReportClusterSummary.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ReportClusterSummary()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ReportClusterSummary',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: ReportClusterSummary.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'uniqueDevices')
    ..aI(2, _omitFieldNames ? '' : 'uniqueSubnets')
    ..aI(3, _omitFieldNames ? '' : 'burstCount5m', protoName: 'burst_count_5m')
    ..aI(4, _omitFieldNames ? '' : 'youngAccountCount')
    ..aOM<$0.Timestamp>(5, _omitFieldNames ? '' : 'lastBurstAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..aOB(6, _omitFieldNames ? '' : 'lockedDown')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ReportClusterSummary clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ReportClusterSummary copyWith(void Function(ReportClusterSummary) updates) =>
      super.copyWith((message) => updates(message as ReportClusterSummary))
          as ReportClusterSummary;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ReportClusterSummary() / ReportClusterSummary.new instead')
  static ReportClusterSummary create() => ReportClusterSummary._();
  static $pb.GeneratedMessage $_createMessage() => ReportClusterSummary._();
  @$core.override
  ReportClusterSummary createEmptyInstance() => ReportClusterSummary._();
  @$core.pragma('dart2js:noInline')
  static ReportClusterSummary getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ReportClusterSummary>(
          ReportClusterSummary.$_createMessage);
  static ReportClusterSummary? _defaultInstance;

  @$pb.TagNumber(1)
  $core.int get uniqueDevices => $_getIZ(0);
  @$pb.TagNumber(1)
  set uniqueDevices($core.int value) => $_setSignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasUniqueDevices() => $_has(0);
  @$pb.TagNumber(1)
  void clearUniqueDevices() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.int get uniqueSubnets => $_getIZ(1);
  @$pb.TagNumber(2)
  set uniqueSubnets($core.int value) => $_setSignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasUniqueSubnets() => $_has(1);
  @$pb.TagNumber(2)
  void clearUniqueSubnets() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.int get burstCount5m => $_getIZ(2);
  @$pb.TagNumber(3)
  set burstCount5m($core.int value) => $_setSignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasBurstCount5m() => $_has(2);
  @$pb.TagNumber(3)
  void clearBurstCount5m() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.int get youngAccountCount => $_getIZ(3);
  @$pb.TagNumber(4)
  set youngAccountCount($core.int value) => $_setSignedInt32(3, value);
  @$pb.TagNumber(4)
  $core.bool hasYoungAccountCount() => $_has(3);
  @$pb.TagNumber(4)
  void clearYoungAccountCount() => $_clearField(4);

  @$pb.TagNumber(5)
  $0.Timestamp get lastBurstAt => $_getN(4);
  @$pb.TagNumber(5)
  set lastBurstAt($0.Timestamp value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasLastBurstAt() => $_has(4);
  @$pb.TagNumber(5)
  void clearLastBurstAt() => $_clearField(5);
  @$pb.TagNumber(5)
  $0.Timestamp ensureLastBurstAt() => $_ensure(4);

  @$pb.TagNumber(6)
  $core.bool get lockedDown => $_getBF(5);
  @$pb.TagNumber(6)
  set lockedDown($core.bool value) => $_setBool(5, value);
  @$pb.TagNumber(6)
  $core.bool hasLockedDown() => $_has(5);
  @$pb.TagNumber(6)
  void clearLockedDown() => $_clearField(6);
}

class CaseReport extends $pb.GeneratedMessage {
  factory CaseReport({
    $core.String? reportId,
    ReportReason? reason,
    $core.String? note,
    $0.Timestamp? createdAt,
    ReporterAge? reporterAge,
    $core.String? reporterId,
    $core.bool? open,
  }) {
    final result = CaseReport._();
    if (reportId != null) result.reportId = reportId;
    if (reason != null) result.reason = reason;
    if (note != null) result.note = note;
    if (createdAt != null) result.createdAt = createdAt;
    if (reporterAge != null) result.reporterAge = reporterAge;
    if (reporterId != null) result.reporterId = reporterId;
    if (open != null) result.open = open;
    return result;
  }

  CaseReport._();

  factory CaseReport.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CaseReport()..mergeFromBuffer(data, registry);
  factory CaseReport.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CaseReport()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CaseReport',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: CaseReport.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'reportId')
    ..aE<ReportReason>(2, _omitFieldNames ? '' : 'reason',
        enumValues: ReportReason.values)
    ..aOS(3, _omitFieldNames ? '' : 'note')
    ..aOM<$0.Timestamp>(4, _omitFieldNames ? '' : 'createdAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..aE<ReporterAge>(5, _omitFieldNames ? '' : 'reporterAge',
        enumValues: ReporterAge.values)
    ..aOS(6, _omitFieldNames ? '' : 'reporterId')
    ..aOB(7, _omitFieldNames ? '' : 'open')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CaseReport clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CaseReport copyWith(void Function(CaseReport) updates) =>
      super.copyWith((message) => updates(message as CaseReport)) as CaseReport;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use CaseReport() / CaseReport.new instead')
  static CaseReport create() => CaseReport._();
  static $pb.GeneratedMessage $_createMessage() => CaseReport._();
  @$core.override
  CaseReport createEmptyInstance() => CaseReport._();
  @$core.pragma('dart2js:noInline')
  static CaseReport getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CaseReport>(CaseReport.$_createMessage);
  static CaseReport? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get reportId => $_getSZ(0);
  @$pb.TagNumber(1)
  set reportId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasReportId() => $_has(0);
  @$pb.TagNumber(1)
  void clearReportId() => $_clearField(1);

  @$pb.TagNumber(2)
  ReportReason get reason => $_getN(1);
  @$pb.TagNumber(2)
  set reason(ReportReason value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasReason() => $_has(1);
  @$pb.TagNumber(2)
  void clearReason() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get note => $_getSZ(2);
  @$pb.TagNumber(3)
  set note($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasNote() => $_has(2);
  @$pb.TagNumber(3)
  void clearNote() => $_clearField(3);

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

  @$pb.TagNumber(5)
  ReporterAge get reporterAge => $_getN(4);
  @$pb.TagNumber(5)
  set reporterAge(ReporterAge value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasReporterAge() => $_has(4);
  @$pb.TagNumber(5)
  void clearReporterAge() => $_clearField(5);

  /// ADMIN only; "" for a moderator and for a reporter who deleted the account.
  @$pb.TagNumber(6)
  $core.String get reporterId => $_getSZ(5);
  @$pb.TagNumber(6)
  set reporterId($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasReporterId() => $_has(5);
  @$pb.TagNumber(6)
  void clearReporterId() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.bool get open => $_getBF(6);
  @$pb.TagNumber(7)
  set open($core.bool value) => $_setBool(6, value);
  @$pb.TagNumber(7)
  $core.bool hasOpen() => $_has(6);
  @$pb.TagNumber(7)
  void clearOpen() => $_clearField(7);
}

/// The newest report's snapshot of the target, as the reporter saw it.
class CaseEvidence extends $pb.GeneratedMessage {
  factory CaseEvidence({
    $core.Iterable<EvidenceField>? fields,
    $core.Iterable<$core.String>? mediaIds,
    $core.bool? messageEncrypted,
    $core.bool? messageVerified,
    $core.bool? textExpired,
    $core.Iterable<CaseMessageEdit>? messageEdits,
  }) {
    final result = CaseEvidence._();
    if (fields != null) result.fields.addAll(fields);
    if (mediaIds != null) result.mediaIds.addAll(mediaIds);
    if (messageEncrypted != null) result.messageEncrypted = messageEncrypted;
    if (messageVerified != null) result.messageVerified = messageVerified;
    if (textExpired != null) result.textExpired = textExpired;
    if (messageEdits != null) result.messageEdits.addAll(messageEdits);
    return result;
  }

  CaseEvidence._();

  factory CaseEvidence.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CaseEvidence()..mergeFromBuffer(data, registry);
  factory CaseEvidence.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CaseEvidence()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CaseEvidence',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: CaseEvidence.$_createMessage)
    ..pPM<EvidenceField>(1, _omitFieldNames ? '' : 'fields',
        subBuilder: EvidenceField.$_createMessage)
    ..pPS(2, _omitFieldNames ? '' : 'mediaIds')
    ..aOB(3, _omitFieldNames ? '' : 'messageEncrypted')
    ..aOB(4, _omitFieldNames ? '' : 'messageVerified')
    ..aOB(5, _omitFieldNames ? '' : 'textExpired')
    ..pPM<CaseMessageEdit>(6, _omitFieldNames ? '' : 'messageEdits',
        subBuilder: CaseMessageEdit.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CaseEvidence clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CaseEvidence copyWith(void Function(CaseEvidence) updates) =>
      super.copyWith((message) => updates(message as CaseEvidence))
          as CaseEvidence;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use CaseEvidence() / CaseEvidence.new instead')
  static CaseEvidence create() => CaseEvidence._();
  static $pb.GeneratedMessage $_createMessage() => CaseEvidence._();
  @$core.override
  CaseEvidence createEmptyInstance() => CaseEvidence._();
  @$core.pragma('dart2js:noInline')
  static CaseEvidence getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<CaseEvidence>(
          CaseEvidence.$_createMessage);
  static CaseEvidence? _defaultInstance;

  /// Ordered label/value pairs ("text", "author_handle", "display_name", "title", ...); only non-empty ones.
  @$pb.TagNumber(1)
  $pb.PbList<EvidenceField> get fields => $_getList(0);

  @$pb.TagNumber(2)
  $pb.PbList<$core.String> get mediaIds => $_getList(1);

  /// MESSAGE reports of an end-to-end encrypted message: the text was disclosed by the reporter; verified says it matches
  /// the sender's commitment. An encrypted, unverified message must be shown as NOT verified.
  @$pb.TagNumber(3)
  $core.bool get messageEncrypted => $_getBF(2);
  @$pb.TagNumber(3)
  set messageEncrypted($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasMessageEncrypted() => $_has(2);
  @$pb.TagNumber(3)
  void clearMessageEncrypted() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.bool get messageVerified => $_getBF(3);
  @$pb.TagNumber(4)
  set messageVerified($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasMessageVerified() => $_has(3);
  @$pb.TagNumber(4)
  void clearMessageVerified() => $_clearField(4);

  /// The copied message text was deleted by its retention TTL.
  @$pb.TagNumber(5)
  $core.bool get textExpired => $_getBF(4);
  @$pb.TagNumber(5)
  set textExpired($core.bool value) => $_setBool(4, value);
  @$pb.TagNumber(5)
  $core.bool hasTextExpired() => $_has(4);
  @$pb.TagNumber(5)
  void clearTextExpired() => $_clearField(5);

  /// The disclosed edits of an encrypted message, oldest first; the "text" field is then the message as first sent.
  @$pb.TagNumber(6)
  $pb.PbList<CaseMessageEdit> get messageEdits => $_getList(5);
}

/// One disclosed edit, with its own verdict (verified as CaseEvidence.message_verified).
class CaseMessageEdit extends $pb.GeneratedMessage {
  factory CaseMessageEdit({
    $core.String? text,
    $core.bool? verified,
    $0.Timestamp? sentAt,
  }) {
    final result = CaseMessageEdit._();
    if (text != null) result.text = text;
    if (verified != null) result.verified = verified;
    if (sentAt != null) result.sentAt = sentAt;
    return result;
  }

  CaseMessageEdit._();

  factory CaseMessageEdit.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CaseMessageEdit()..mergeFromBuffer(data, registry);
  factory CaseMessageEdit.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CaseMessageEdit()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CaseMessageEdit',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: CaseMessageEdit.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'text')
    ..aOB(2, _omitFieldNames ? '' : 'verified')
    ..aOM<$0.Timestamp>(3, _omitFieldNames ? '' : 'sentAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CaseMessageEdit clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CaseMessageEdit copyWith(void Function(CaseMessageEdit) updates) =>
      super.copyWith((message) => updates(message as CaseMessageEdit))
          as CaseMessageEdit;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use CaseMessageEdit() / CaseMessageEdit.new instead')
  static CaseMessageEdit create() => CaseMessageEdit._();
  static $pb.GeneratedMessage $_createMessage() => CaseMessageEdit._();
  @$core.override
  CaseMessageEdit createEmptyInstance() => CaseMessageEdit._();
  @$core.pragma('dart2js:noInline')
  static CaseMessageEdit getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<CaseMessageEdit>(
          CaseMessageEdit.$_createMessage);
  static CaseMessageEdit? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get text => $_getSZ(0);
  @$pb.TagNumber(1)
  set text($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasText() => $_has(0);
  @$pb.TagNumber(1)
  void clearText() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.bool get verified => $_getBF(1);
  @$pb.TagNumber(2)
  set verified($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasVerified() => $_has(1);
  @$pb.TagNumber(2)
  void clearVerified() => $_clearField(2);

  /// Unset when the server no longer holds the control message that carried the edit.
  @$pb.TagNumber(3)
  $0.Timestamp get sentAt => $_getN(2);
  @$pb.TagNumber(3)
  set sentAt($0.Timestamp value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasSentAt() => $_has(2);
  @$pb.TagNumber(3)
  void clearSentAt() => $_clearField(3);
  @$pb.TagNumber(3)
  $0.Timestamp ensureSentAt() => $_ensure(2);
}

class EvidenceField extends $pb.GeneratedMessage {
  factory EvidenceField({
    $core.String? label,
    $core.String? value,
  }) {
    final result = EvidenceField._();
    if (label != null) result.label = label;
    if (value != null) result.value = value;
    return result;
  }

  EvidenceField._();

  factory EvidenceField.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      EvidenceField()..mergeFromBuffer(data, registry);
  factory EvidenceField.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      EvidenceField()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'EvidenceField',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: EvidenceField.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'label')
    ..aOS(2, _omitFieldNames ? '' : 'value')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  EvidenceField clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  EvidenceField copyWith(void Function(EvidenceField) updates) =>
      super.copyWith((message) => updates(message as EvidenceField))
          as EvidenceField;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use EvidenceField() / EvidenceField.new instead')
  static EvidenceField create() => EvidenceField._();
  static $pb.GeneratedMessage $_createMessage() => EvidenceField._();
  @$core.override
  EvidenceField createEmptyInstance() => EvidenceField._();
  @$core.pragma('dart2js:noInline')
  static EvidenceField getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<EvidenceField>(
          EvidenceField.$_createMessage);
  static EvidenceField? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get label => $_getSZ(0);
  @$pb.TagNumber(1)
  set label($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasLabel() => $_has(0);
  @$pb.TagNumber(1)
  void clearLabel() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get value => $_getSZ(1);
  @$pb.TagNumber(2)
  set value($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasValue() => $_has(1);
  @$pb.TagNumber(2)
  void clearValue() => $_clearField(2);
}

class AuditTrailEntry extends $pb.GeneratedMessage {
  factory AuditTrailEntry({
    $core.String? action,
    StaffRole? actorRole,
    $core.String? actorId,
    $core.String? priorState,
    $core.String? newState,
    $core.String? reasonCode,
    $core.String? note,
    $0.Timestamp? at,
  }) {
    final result = AuditTrailEntry._();
    if (action != null) result.action = action;
    if (actorRole != null) result.actorRole = actorRole;
    if (actorId != null) result.actorId = actorId;
    if (priorState != null) result.priorState = priorState;
    if (newState != null) result.newState = newState;
    if (reasonCode != null) result.reasonCode = reasonCode;
    if (note != null) result.note = note;
    if (at != null) result.at = at;
    return result;
  }

  AuditTrailEntry._();

  factory AuditTrailEntry.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AuditTrailEntry()..mergeFromBuffer(data, registry);
  factory AuditTrailEntry.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AuditTrailEntry()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AuditTrailEntry',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: AuditTrailEntry.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'action')
    ..aE<StaffRole>(2, _omitFieldNames ? '' : 'actorRole',
        enumValues: StaffRole.values)
    ..aOS(3, _omitFieldNames ? '' : 'actorId')
    ..aOS(4, _omitFieldNames ? '' : 'priorState')
    ..aOS(5, _omitFieldNames ? '' : 'newState')
    ..aOS(6, _omitFieldNames ? '' : 'reasonCode')
    ..aOS(7, _omitFieldNames ? '' : 'note')
    ..aOM<$0.Timestamp>(8, _omitFieldNames ? '' : 'at',
        subBuilder: $0.Timestamp.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AuditTrailEntry clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AuditTrailEntry copyWith(void Function(AuditTrailEntry) updates) =>
      super.copyWith((message) => updates(message as AuditTrailEntry))
          as AuditTrailEntry;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use AuditTrailEntry() / AuditTrailEntry.new instead')
  static AuditTrailEntry create() => AuditTrailEntry._();
  static $pb.GeneratedMessage $_createMessage() => AuditTrailEntry._();
  @$core.override
  AuditTrailEntry createEmptyInstance() => AuditTrailEntry._();
  @$core.pragma('dart2js:noInline')
  static AuditTrailEntry getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<AuditTrailEntry>(
          AuditTrailEntry.$_createMessage);
  static AuditTrailEntry? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get action => $_getSZ(0);
  @$pb.TagNumber(1)
  set action($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasAction() => $_has(0);
  @$pb.TagNumber(1)
  void clearAction() => $_clearField(1);

  @$pb.TagNumber(2)
  StaffRole get actorRole => $_getN(1);
  @$pb.TagNumber(2)
  set actorRole(StaffRole value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasActorRole() => $_has(1);
  @$pb.TagNumber(2)
  void clearActorRole() => $_clearField(2);

  /// "" for the system and for a reporter (never named).
  @$pb.TagNumber(3)
  $core.String get actorId => $_getSZ(2);
  @$pb.TagNumber(3)
  set actorId($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasActorId() => $_has(2);
  @$pb.TagNumber(3)
  void clearActorId() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get priorState => $_getSZ(3);
  @$pb.TagNumber(4)
  set priorState($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasPriorState() => $_has(3);
  @$pb.TagNumber(4)
  void clearPriorState() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get newState => $_getSZ(4);
  @$pb.TagNumber(5)
  set newState($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasNewState() => $_has(4);
  @$pb.TagNumber(5)
  void clearNewState() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.String get reasonCode => $_getSZ(5);
  @$pb.TagNumber(6)
  set reasonCode($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasReasonCode() => $_has(5);
  @$pb.TagNumber(6)
  void clearReasonCode() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.String get note => $_getSZ(6);
  @$pb.TagNumber(7)
  set note($core.String value) => $_setString(6, value);
  @$pb.TagNumber(7)
  $core.bool hasNote() => $_has(6);
  @$pb.TagNumber(7)
  void clearNote() => $_clearField(7);

  @$pb.TagNumber(8)
  $0.Timestamp get at => $_getN(7);
  @$pb.TagNumber(8)
  set at($0.Timestamp value) => $_setField(8, value);
  @$pb.TagNumber(8)
  $core.bool hasAt() => $_has(7);
  @$pb.TagNumber(8)
  void clearAt() => $_clearField(8);
  @$pb.TagNumber(8)
  $0.Timestamp ensureAt() => $_ensure(7);
}

class GetStaffRoleRequest extends $pb.GeneratedMessage {
  factory GetStaffRoleRequest() => GetStaffRoleRequest._();

  GetStaffRoleRequest._();

  factory GetStaffRoleRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetStaffRoleRequest()..mergeFromBuffer(data, registry);
  factory GetStaffRoleRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetStaffRoleRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetStaffRoleRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: GetStaffRoleRequest.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetStaffRoleRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetStaffRoleRequest copyWith(void Function(GetStaffRoleRequest) updates) =>
      super.copyWith((message) => updates(message as GetStaffRoleRequest))
          as GetStaffRoleRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use GetStaffRoleRequest() / GetStaffRoleRequest.new instead')
  static GetStaffRoleRequest create() => GetStaffRoleRequest._();
  static $pb.GeneratedMessage $_createMessage() => GetStaffRoleRequest._();
  @$core.override
  GetStaffRoleRequest createEmptyInstance() => GetStaffRoleRequest._();
  @$core.pragma('dart2js:noInline')
  static GetStaffRoleRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetStaffRoleRequest>(
          GetStaffRoleRequest.$_createMessage);
  static GetStaffRoleRequest? _defaultInstance;
}

class GetStaffRoleResponse extends $pb.GeneratedMessage {
  factory GetStaffRoleResponse({
    StaffRole? role,
  }) {
    final result = GetStaffRoleResponse._();
    if (role != null) result.role = role;
    return result;
  }

  GetStaffRoleResponse._();

  factory GetStaffRoleResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetStaffRoleResponse()..mergeFromBuffer(data, registry);
  factory GetStaffRoleResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetStaffRoleResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetStaffRoleResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: GetStaffRoleResponse.$_createMessage)
    ..aE<StaffRole>(1, _omitFieldNames ? '' : 'role',
        enumValues: StaffRole.values)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetStaffRoleResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetStaffRoleResponse copyWith(void Function(GetStaffRoleResponse) updates) =>
      super.copyWith((message) => updates(message as GetStaffRoleResponse))
          as GetStaffRoleResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GetStaffRoleResponse() / GetStaffRoleResponse.new instead')
  static GetStaffRoleResponse create() => GetStaffRoleResponse._();
  static $pb.GeneratedMessage $_createMessage() => GetStaffRoleResponse._();
  @$core.override
  GetStaffRoleResponse createEmptyInstance() => GetStaffRoleResponse._();
  @$core.pragma('dart2js:noInline')
  static GetStaffRoleResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetStaffRoleResponse>(
          GetStaffRoleResponse.$_createMessage);
  static GetStaffRoleResponse? _defaultInstance;

  @$pb.TagNumber(1)
  StaffRole get role => $_getN(0);
  @$pb.TagNumber(1)
  set role(StaffRole value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasRole() => $_has(0);
  @$pb.TagNumber(1)
  void clearRole() => $_clearField(1);
}

class ListCasesRequest extends $pb.GeneratedMessage {
  factory ListCasesRequest({
    CaseState? state,
    ReportTargetType? targetType,
    CaseSeverity? severity,
    $core.int? pageSize,
    $core.String? pageToken,
  }) {
    final result = ListCasesRequest._();
    if (state != null) result.state = state;
    if (targetType != null) result.targetType = targetType;
    if (severity != null) result.severity = severity;
    if (pageSize != null) result.pageSize = pageSize;
    if (pageToken != null) result.pageToken = pageToken;
    return result;
  }

  ListCasesRequest._();

  factory ListCasesRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListCasesRequest()..mergeFromBuffer(data, registry);
  factory ListCasesRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListCasesRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListCasesRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: ListCasesRequest.$_createMessage)
    ..aE<CaseState>(1, _omitFieldNames ? '' : 'state',
        enumValues: CaseState.values)
    ..aE<ReportTargetType>(2, _omitFieldNames ? '' : 'targetType',
        enumValues: ReportTargetType.values)
    ..aE<CaseSeverity>(3, _omitFieldNames ? '' : 'severity',
        enumValues: CaseSeverity.values)
    ..aI(4, _omitFieldNames ? '' : 'pageSize')
    ..aOS(5, _omitFieldNames ? '' : 'pageToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListCasesRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListCasesRequest copyWith(void Function(ListCasesRequest) updates) =>
      super.copyWith((message) => updates(message as ListCasesRequest))
          as ListCasesRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ListCasesRequest() / ListCasesRequest.new instead')
  static ListCasesRequest create() => ListCasesRequest._();
  static $pb.GeneratedMessage $_createMessage() => ListCasesRequest._();
  @$core.override
  ListCasesRequest createEmptyInstance() => ListCasesRequest._();
  @$core.pragma('dart2js:noInline')
  static ListCasesRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ListCasesRequest>(
          ListCasesRequest.$_createMessage);
  static ListCasesRequest? _defaultInstance;

  @$pb.TagNumber(1)
  CaseState get state => $_getN(0);
  @$pb.TagNumber(1)
  set state(CaseState value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasState() => $_has(0);
  @$pb.TagNumber(1)
  void clearState() => $_clearField(1);

  @$pb.TagNumber(2)
  ReportTargetType get targetType => $_getN(1);
  @$pb.TagNumber(2)
  set targetType(ReportTargetType value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasTargetType() => $_has(1);
  @$pb.TagNumber(2)
  void clearTargetType() => $_clearField(2);

  @$pb.TagNumber(3)
  CaseSeverity get severity => $_getN(2);
  @$pb.TagNumber(3)
  set severity(CaseSeverity value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasSeverity() => $_has(2);
  @$pb.TagNumber(3)
  void clearSeverity() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.int get pageSize => $_getIZ(3);
  @$pb.TagNumber(4)
  set pageSize($core.int value) => $_setSignedInt32(3, value);
  @$pb.TagNumber(4)
  $core.bool hasPageSize() => $_has(3);
  @$pb.TagNumber(4)
  void clearPageSize() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get pageToken => $_getSZ(4);
  @$pb.TagNumber(5)
  set pageToken($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasPageToken() => $_has(4);
  @$pb.TagNumber(5)
  void clearPageToken() => $_clearField(5);
}

class ListCasesResponse extends $pb.GeneratedMessage {
  factory ListCasesResponse({
    $core.Iterable<ModerationCase>? cases,
    $core.String? nextPageToken,
  }) {
    final result = ListCasesResponse._();
    if (cases != null) result.cases.addAll(cases);
    if (nextPageToken != null) result.nextPageToken = nextPageToken;
    return result;
  }

  ListCasesResponse._();

  factory ListCasesResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListCasesResponse()..mergeFromBuffer(data, registry);
  factory ListCasesResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListCasesResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListCasesResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: ListCasesResponse.$_createMessage)
    ..pPM<ModerationCase>(1, _omitFieldNames ? '' : 'cases',
        subBuilder: ModerationCase.$_createMessage)
    ..aOS(2, _omitFieldNames ? '' : 'nextPageToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListCasesResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListCasesResponse copyWith(void Function(ListCasesResponse) updates) =>
      super.copyWith((message) => updates(message as ListCasesResponse))
          as ListCasesResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ListCasesResponse() / ListCasesResponse.new instead')
  static ListCasesResponse create() => ListCasesResponse._();
  static $pb.GeneratedMessage $_createMessage() => ListCasesResponse._();
  @$core.override
  ListCasesResponse createEmptyInstance() => ListCasesResponse._();
  @$core.pragma('dart2js:noInline')
  static ListCasesResponse getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ListCasesResponse>(
          ListCasesResponse.$_createMessage);
  static ListCasesResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<ModerationCase> get cases => $_getList(0);

  @$pb.TagNumber(2)
  $core.String get nextPageToken => $_getSZ(1);
  @$pb.TagNumber(2)
  set nextPageToken($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasNextPageToken() => $_has(1);
  @$pb.TagNumber(2)
  void clearNextPageToken() => $_clearField(2);
}

class GetCaseRequest extends $pb.GeneratedMessage {
  factory GetCaseRequest({
    $core.String? caseId,
  }) {
    final result = GetCaseRequest._();
    if (caseId != null) result.caseId = caseId;
    return result;
  }

  GetCaseRequest._();

  factory GetCaseRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetCaseRequest()..mergeFromBuffer(data, registry);
  factory GetCaseRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetCaseRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetCaseRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: GetCaseRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'caseId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetCaseRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetCaseRequest copyWith(void Function(GetCaseRequest) updates) =>
      super.copyWith((message) => updates(message as GetCaseRequest))
          as GetCaseRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use GetCaseRequest() / GetCaseRequest.new instead')
  static GetCaseRequest create() => GetCaseRequest._();
  static $pb.GeneratedMessage $_createMessage() => GetCaseRequest._();
  @$core.override
  GetCaseRequest createEmptyInstance() => GetCaseRequest._();
  @$core.pragma('dart2js:noInline')
  static GetCaseRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<GetCaseRequest>(
          GetCaseRequest.$_createMessage);
  static GetCaseRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get caseId => $_getSZ(0);
  @$pb.TagNumber(1)
  set caseId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasCaseId() => $_has(0);
  @$pb.TagNumber(1)
  void clearCaseId() => $_clearField(1);
}

class GetCaseResponse extends $pb.GeneratedMessage {
  factory GetCaseResponse({
    ModerationCase? case_1,
    $core.Iterable<CaseReport>? reports,
    CaseEvidence? evidence,
    $core.Iterable<AuditTrailEntry>? audit,
    $core.Iterable<AccountHistoryEntry>? accountHistory,
  }) {
    final result = GetCaseResponse._();
    if (case_1 != null) result.case_1 = case_1;
    if (reports != null) result.reports.addAll(reports);
    if (evidence != null) result.evidence = evidence;
    if (audit != null) result.audit.addAll(audit);
    if (accountHistory != null) result.accountHistory.addAll(accountHistory);
    return result;
  }

  GetCaseResponse._();

  factory GetCaseResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetCaseResponse()..mergeFromBuffer(data, registry);
  factory GetCaseResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetCaseResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetCaseResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: GetCaseResponse.$_createMessage)
    ..aOM<ModerationCase>(1, _omitFieldNames ? '' : 'case',
        subBuilder: ModerationCase.$_createMessage)
    ..pPM<CaseReport>(2, _omitFieldNames ? '' : 'reports',
        subBuilder: CaseReport.$_createMessage)
    ..aOM<CaseEvidence>(3, _omitFieldNames ? '' : 'evidence',
        subBuilder: CaseEvidence.$_createMessage)
    ..pPM<AuditTrailEntry>(4, _omitFieldNames ? '' : 'audit',
        subBuilder: AuditTrailEntry.$_createMessage)
    ..pPM<AccountHistoryEntry>(5, _omitFieldNames ? '' : 'accountHistory',
        subBuilder: AccountHistoryEntry.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetCaseResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetCaseResponse copyWith(void Function(GetCaseResponse) updates) =>
      super.copyWith((message) => updates(message as GetCaseResponse))
          as GetCaseResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use GetCaseResponse() / GetCaseResponse.new instead')
  static GetCaseResponse create() => GetCaseResponse._();
  static $pb.GeneratedMessage $_createMessage() => GetCaseResponse._();
  @$core.override
  GetCaseResponse createEmptyInstance() => GetCaseResponse._();
  @$core.pragma('dart2js:noInline')
  static GetCaseResponse getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<GetCaseResponse>(
          GetCaseResponse.$_createMessage);
  static GetCaseResponse? _defaultInstance;

  @$pb.TagNumber(1)
  ModerationCase get case_1 => $_getN(0);
  @$pb.TagNumber(1)
  set case_1(ModerationCase value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasCase_1() => $_has(0);
  @$pb.TagNumber(1)
  void clearCase_1() => $_clearField(1);
  @$pb.TagNumber(1)
  ModerationCase ensureCase_1() => $_ensure(0);

  @$pb.TagNumber(2)
  $pb.PbList<CaseReport> get reports => $_getList(1);

  @$pb.TagNumber(3)
  CaseEvidence get evidence => $_getN(2);
  @$pb.TagNumber(3)
  set evidence(CaseEvidence value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasEvidence() => $_has(2);
  @$pb.TagNumber(3)
  void clearEvidence() => $_clearField(3);
  @$pb.TagNumber(3)
  CaseEvidence ensureEvidence() => $_ensure(2);

  @$pb.TagNumber(4)
  $pb.PbList<AuditTrailEntry> get audit => $_getList(3);

  /// What was decided about the account behind the case before, newest first (at most 20): the enforcements against it
  /// and its other cases that were dismissed. Empty when the case has no account, or it is gone.
  @$pb.TagNumber(5)
  $pb.PbList<AccountHistoryEntry> get accountHistory => $_getList(4);
}

/// One earlier decision about the account behind a case.
class AccountHistoryEntry extends $pb.GeneratedMessage {
  factory AccountHistoryEntry({
    EnforcementKind? enforcementKind,
    $core.String? ruleCode,
    $0.Timestamp? decidedAt,
    $core.bool? decidedByYou,
    AppealState? appealState,
    $0.Timestamp? expiresAt,
    $core.String? caseId,
  }) {
    final result = AccountHistoryEntry._();
    if (enforcementKind != null) result.enforcementKind = enforcementKind;
    if (ruleCode != null) result.ruleCode = ruleCode;
    if (decidedAt != null) result.decidedAt = decidedAt;
    if (decidedByYou != null) result.decidedByYou = decidedByYou;
    if (appealState != null) result.appealState = appealState;
    if (expiresAt != null) result.expiresAt = expiresAt;
    if (caseId != null) result.caseId = caseId;
    return result;
  }

  AccountHistoryEntry._();

  factory AccountHistoryEntry.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AccountHistoryEntry()..mergeFromBuffer(data, registry);
  factory AccountHistoryEntry.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AccountHistoryEntry()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AccountHistoryEntry',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: AccountHistoryEntry.$_createMessage)
    ..aE<EnforcementKind>(1, _omitFieldNames ? '' : 'enforcementKind',
        enumValues: EnforcementKind.values)
    ..aOS(2, _omitFieldNames ? '' : 'ruleCode')
    ..aOM<$0.Timestamp>(3, _omitFieldNames ? '' : 'decidedAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..aOB(4, _omitFieldNames ? '' : 'decidedByYou')
    ..aE<AppealState>(5, _omitFieldNames ? '' : 'appealState',
        enumValues: AppealState.values)
    ..aOM<$0.Timestamp>(6, _omitFieldNames ? '' : 'expiresAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..aOS(7, _omitFieldNames ? '' : 'caseId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AccountHistoryEntry clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AccountHistoryEntry copyWith(void Function(AccountHistoryEntry) updates) =>
      super.copyWith((message) => updates(message as AccountHistoryEntry))
          as AccountHistoryEntry;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use AccountHistoryEntry() / AccountHistoryEntry.new instead')
  static AccountHistoryEntry create() => AccountHistoryEntry._();
  static $pb.GeneratedMessage $_createMessage() => AccountHistoryEntry._();
  @$core.override
  AccountHistoryEntry createEmptyInstance() => AccountHistoryEntry._();
  @$core.pragma('dart2js:noInline')
  static AccountHistoryEntry getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<AccountHistoryEntry>(
          AccountHistoryEntry.$_createMessage);
  static AccountHistoryEntry? _defaultInstance;

  /// The enforcement issued; UNSPECIFIED: a report about the account or its content was dismissed.
  @$pb.TagNumber(1)
  EnforcementKind get enforcementKind => $_getN(0);
  @$pb.TagNumber(1)
  set enforcementKind(EnforcementKind value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasEnforcementKind() => $_has(0);
  @$pb.TagNumber(1)
  void clearEnforcementKind() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get ruleCode => $_getSZ(1);
  @$pb.TagNumber(2)
  set ruleCode($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasRuleCode() => $_has(1);
  @$pb.TagNumber(2)
  void clearRuleCode() => $_clearField(2);

  @$pb.TagNumber(3)
  $0.Timestamp get decidedAt => $_getN(2);
  @$pb.TagNumber(3)
  set decidedAt($0.Timestamp value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasDecidedAt() => $_has(2);
  @$pb.TagNumber(3)
  void clearDecidedAt() => $_clearField(3);
  @$pb.TagNumber(3)
  $0.Timestamp ensureDecidedAt() => $_ensure(2);

  /// Whether the caller decided it; another moderator is never named here.
  @$pb.TagNumber(4)
  $core.bool get decidedByYou => $_getBF(3);
  @$pb.TagNumber(4)
  set decidedByYou($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasDecidedByYou() => $_has(3);
  @$pb.TagNumber(4)
  void clearDecidedByYou() => $_clearField(4);

  /// Of an enforcement: whether it was appealed, and how that ended.
  @$pb.TagNumber(5)
  AppealState get appealState => $_getN(4);
  @$pb.TagNumber(5)
  set appealState(AppealState value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasAppealState() => $_has(4);
  @$pb.TagNumber(5)
  void clearAppealState() => $_clearField(5);

  /// Of an enforcement that ends: when.
  @$pb.TagNumber(6)
  $0.Timestamp get expiresAt => $_getN(5);
  @$pb.TagNumber(6)
  set expiresAt($0.Timestamp value) => $_setField(6, value);
  @$pb.TagNumber(6)
  $core.bool hasExpiresAt() => $_has(5);
  @$pb.TagNumber(6)
  void clearExpiresAt() => $_clearField(6);
  @$pb.TagNumber(6)
  $0.Timestamp ensureExpiresAt() => $_ensure(5);

  @$pb.TagNumber(7)
  $core.String get caseId => $_getSZ(6);
  @$pb.TagNumber(7)
  set caseId($core.String value) => $_setString(6, value);
  @$pb.TagNumber(7)
  $core.bool hasCaseId() => $_has(6);
  @$pb.TagNumber(7)
  void clearCaseId() => $_clearField(7);
}

class ClaimCaseRequest extends $pb.GeneratedMessage {
  factory ClaimCaseRequest({
    $core.String? caseId,
    $fixnum.Int64? expectedVersion,
  }) {
    final result = ClaimCaseRequest._();
    if (caseId != null) result.caseId = caseId;
    if (expectedVersion != null) result.expectedVersion = expectedVersion;
    return result;
  }

  ClaimCaseRequest._();

  factory ClaimCaseRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ClaimCaseRequest()..mergeFromBuffer(data, registry);
  factory ClaimCaseRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ClaimCaseRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ClaimCaseRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: ClaimCaseRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'caseId')
    ..aInt64(2, _omitFieldNames ? '' : 'expectedVersion')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ClaimCaseRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ClaimCaseRequest copyWith(void Function(ClaimCaseRequest) updates) =>
      super.copyWith((message) => updates(message as ClaimCaseRequest))
          as ClaimCaseRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ClaimCaseRequest() / ClaimCaseRequest.new instead')
  static ClaimCaseRequest create() => ClaimCaseRequest._();
  static $pb.GeneratedMessage $_createMessage() => ClaimCaseRequest._();
  @$core.override
  ClaimCaseRequest createEmptyInstance() => ClaimCaseRequest._();
  @$core.pragma('dart2js:noInline')
  static ClaimCaseRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ClaimCaseRequest>(
          ClaimCaseRequest.$_createMessage);
  static ClaimCaseRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get caseId => $_getSZ(0);
  @$pb.TagNumber(1)
  set caseId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasCaseId() => $_has(0);
  @$pb.TagNumber(1)
  void clearCaseId() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get expectedVersion => $_getI64(1);
  @$pb.TagNumber(2)
  set expectedVersion($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasExpectedVersion() => $_has(1);
  @$pb.TagNumber(2)
  void clearExpectedVersion() => $_clearField(2);
}

class ClaimCaseResponse extends $pb.GeneratedMessage {
  factory ClaimCaseResponse({
    ModerationCase? case_1,
  }) {
    final result = ClaimCaseResponse._();
    if (case_1 != null) result.case_1 = case_1;
    return result;
  }

  ClaimCaseResponse._();

  factory ClaimCaseResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ClaimCaseResponse()..mergeFromBuffer(data, registry);
  factory ClaimCaseResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ClaimCaseResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ClaimCaseResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: ClaimCaseResponse.$_createMessage)
    ..aOM<ModerationCase>(1, _omitFieldNames ? '' : 'case',
        subBuilder: ModerationCase.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ClaimCaseResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ClaimCaseResponse copyWith(void Function(ClaimCaseResponse) updates) =>
      super.copyWith((message) => updates(message as ClaimCaseResponse))
          as ClaimCaseResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ClaimCaseResponse() / ClaimCaseResponse.new instead')
  static ClaimCaseResponse create() => ClaimCaseResponse._();
  static $pb.GeneratedMessage $_createMessage() => ClaimCaseResponse._();
  @$core.override
  ClaimCaseResponse createEmptyInstance() => ClaimCaseResponse._();
  @$core.pragma('dart2js:noInline')
  static ClaimCaseResponse getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ClaimCaseResponse>(
          ClaimCaseResponse.$_createMessage);
  static ClaimCaseResponse? _defaultInstance;

  @$pb.TagNumber(1)
  ModerationCase get case_1 => $_getN(0);
  @$pb.TagNumber(1)
  set case_1(ModerationCase value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasCase_1() => $_has(0);
  @$pb.TagNumber(1)
  void clearCase_1() => $_clearField(1);
  @$pb.TagNumber(1)
  ModerationCase ensureCase_1() => $_ensure(0);
}

class ReleaseCaseRequest extends $pb.GeneratedMessage {
  factory ReleaseCaseRequest({
    $core.String? caseId,
    $fixnum.Int64? expectedVersion,
  }) {
    final result = ReleaseCaseRequest._();
    if (caseId != null) result.caseId = caseId;
    if (expectedVersion != null) result.expectedVersion = expectedVersion;
    return result;
  }

  ReleaseCaseRequest._();

  factory ReleaseCaseRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ReleaseCaseRequest()..mergeFromBuffer(data, registry);
  factory ReleaseCaseRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ReleaseCaseRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ReleaseCaseRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: ReleaseCaseRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'caseId')
    ..aInt64(2, _omitFieldNames ? '' : 'expectedVersion')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ReleaseCaseRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ReleaseCaseRequest copyWith(void Function(ReleaseCaseRequest) updates) =>
      super.copyWith((message) => updates(message as ReleaseCaseRequest))
          as ReleaseCaseRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ReleaseCaseRequest() / ReleaseCaseRequest.new instead')
  static ReleaseCaseRequest create() => ReleaseCaseRequest._();
  static $pb.GeneratedMessage $_createMessage() => ReleaseCaseRequest._();
  @$core.override
  ReleaseCaseRequest createEmptyInstance() => ReleaseCaseRequest._();
  @$core.pragma('dart2js:noInline')
  static ReleaseCaseRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ReleaseCaseRequest>(
          ReleaseCaseRequest.$_createMessage);
  static ReleaseCaseRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get caseId => $_getSZ(0);
  @$pb.TagNumber(1)
  set caseId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasCaseId() => $_has(0);
  @$pb.TagNumber(1)
  void clearCaseId() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get expectedVersion => $_getI64(1);
  @$pb.TagNumber(2)
  set expectedVersion($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasExpectedVersion() => $_has(1);
  @$pb.TagNumber(2)
  void clearExpectedVersion() => $_clearField(2);
}

class ReleaseCaseResponse extends $pb.GeneratedMessage {
  factory ReleaseCaseResponse({
    ModerationCase? case_1,
  }) {
    final result = ReleaseCaseResponse._();
    if (case_1 != null) result.case_1 = case_1;
    return result;
  }

  ReleaseCaseResponse._();

  factory ReleaseCaseResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ReleaseCaseResponse()..mergeFromBuffer(data, registry);
  factory ReleaseCaseResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ReleaseCaseResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ReleaseCaseResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: ReleaseCaseResponse.$_createMessage)
    ..aOM<ModerationCase>(1, _omitFieldNames ? '' : 'case',
        subBuilder: ModerationCase.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ReleaseCaseResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ReleaseCaseResponse copyWith(void Function(ReleaseCaseResponse) updates) =>
      super.copyWith((message) => updates(message as ReleaseCaseResponse))
          as ReleaseCaseResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use ReleaseCaseResponse() / ReleaseCaseResponse.new instead')
  static ReleaseCaseResponse create() => ReleaseCaseResponse._();
  static $pb.GeneratedMessage $_createMessage() => ReleaseCaseResponse._();
  @$core.override
  ReleaseCaseResponse createEmptyInstance() => ReleaseCaseResponse._();
  @$core.pragma('dart2js:noInline')
  static ReleaseCaseResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ReleaseCaseResponse>(
          ReleaseCaseResponse.$_createMessage);
  static ReleaseCaseResponse? _defaultInstance;

  @$pb.TagNumber(1)
  ModerationCase get case_1 => $_getN(0);
  @$pb.TagNumber(1)
  set case_1(ModerationCase value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasCase_1() => $_has(0);
  @$pb.TagNumber(1)
  void clearCase_1() => $_clearField(1);
  @$pb.TagNumber(1)
  ModerationCase ensureCase_1() => $_ensure(0);
}

class ResolveCaseRequest extends $pb.GeneratedMessage {
  factory ResolveCaseRequest({
    $core.String? caseId,
    $fixnum.Int64? expectedVersion,
    CaseAction? action,
    $core.String? ruleCode,
    $core.String? note,
    $core.String? idempotencyKey,
  }) {
    final result = ResolveCaseRequest._();
    if (caseId != null) result.caseId = caseId;
    if (expectedVersion != null) result.expectedVersion = expectedVersion;
    if (action != null) result.action = action;
    if (ruleCode != null) result.ruleCode = ruleCode;
    if (note != null) result.note = note;
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    return result;
  }

  ResolveCaseRequest._();

  factory ResolveCaseRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ResolveCaseRequest()..mergeFromBuffer(data, registry);
  factory ResolveCaseRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ResolveCaseRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ResolveCaseRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: ResolveCaseRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'caseId')
    ..aInt64(2, _omitFieldNames ? '' : 'expectedVersion')
    ..aE<CaseAction>(3, _omitFieldNames ? '' : 'action',
        enumValues: CaseAction.values)
    ..aOS(4, _omitFieldNames ? '' : 'ruleCode')
    ..aOS(5, _omitFieldNames ? '' : 'note')
    ..aOS(6, _omitFieldNames ? '' : 'idempotencyKey')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ResolveCaseRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ResolveCaseRequest copyWith(void Function(ResolveCaseRequest) updates) =>
      super.copyWith((message) => updates(message as ResolveCaseRequest))
          as ResolveCaseRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ResolveCaseRequest() / ResolveCaseRequest.new instead')
  static ResolveCaseRequest create() => ResolveCaseRequest._();
  static $pb.GeneratedMessage $_createMessage() => ResolveCaseRequest._();
  @$core.override
  ResolveCaseRequest createEmptyInstance() => ResolveCaseRequest._();
  @$core.pragma('dart2js:noInline')
  static ResolveCaseRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ResolveCaseRequest>(
          ResolveCaseRequest.$_createMessage);
  static ResolveCaseRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get caseId => $_getSZ(0);
  @$pb.TagNumber(1)
  set caseId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasCaseId() => $_has(0);
  @$pb.TagNumber(1)
  void clearCaseId() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get expectedVersion => $_getI64(1);
  @$pb.TagNumber(2)
  set expectedVersion($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasExpectedVersion() => $_has(1);
  @$pb.TagNumber(2)
  void clearExpectedVersion() => $_clearField(2);

  @$pb.TagNumber(3)
  CaseAction get action => $_getN(2);
  @$pb.TagNumber(3)
  set action(CaseAction value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasAction() => $_has(2);
  @$pb.TagNumber(3)
  void clearAction() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get ruleCode => $_getSZ(3);
  @$pb.TagNumber(4)
  set ruleCode($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasRuleCode() => $_has(3);
  @$pb.TagNumber(4)
  void clearRuleCode() => $_clearField(4);

  /// Optional, <= 500 code points; kept in the audit log.
  @$pb.TagNumber(5)
  $core.String get note => $_getSZ(4);
  @$pb.TagNumber(5)
  set note($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasNote() => $_has(4);
  @$pb.TagNumber(5)
  void clearNote() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.String get idempotencyKey => $_getSZ(5);
  @$pb.TagNumber(6)
  set idempotencyKey($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasIdempotencyKey() => $_has(5);
  @$pb.TagNumber(6)
  void clearIdempotencyKey() => $_clearField(6);
}

class ResolveCaseResponse extends $pb.GeneratedMessage {
  factory ResolveCaseResponse({
    ModerationCase? case_1,
    $core.int? reportsResolved,
  }) {
    final result = ResolveCaseResponse._();
    if (case_1 != null) result.case_1 = case_1;
    if (reportsResolved != null) result.reportsResolved = reportsResolved;
    return result;
  }

  ResolveCaseResponse._();

  factory ResolveCaseResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ResolveCaseResponse()..mergeFromBuffer(data, registry);
  factory ResolveCaseResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ResolveCaseResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ResolveCaseResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: ResolveCaseResponse.$_createMessage)
    ..aOM<ModerationCase>(1, _omitFieldNames ? '' : 'case',
        subBuilder: ModerationCase.$_createMessage)
    ..aI(2, _omitFieldNames ? '' : 'reportsResolved')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ResolveCaseResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ResolveCaseResponse copyWith(void Function(ResolveCaseResponse) updates) =>
      super.copyWith((message) => updates(message as ResolveCaseResponse))
          as ResolveCaseResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use ResolveCaseResponse() / ResolveCaseResponse.new instead')
  static ResolveCaseResponse create() => ResolveCaseResponse._();
  static $pb.GeneratedMessage $_createMessage() => ResolveCaseResponse._();
  @$core.override
  ResolveCaseResponse createEmptyInstance() => ResolveCaseResponse._();
  @$core.pragma('dart2js:noInline')
  static ResolveCaseResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ResolveCaseResponse>(
          ResolveCaseResponse.$_createMessage);
  static ResolveCaseResponse? _defaultInstance;

  @$pb.TagNumber(1)
  ModerationCase get case_1 => $_getN(0);
  @$pb.TagNumber(1)
  set case_1(ModerationCase value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasCase_1() => $_has(0);
  @$pb.TagNumber(1)
  void clearCase_1() => $_clearField(1);
  @$pb.TagNumber(1)
  ModerationCase ensureCase_1() => $_ensure(0);

  /// Reports of the case closed by this call (0 on a replay).
  @$pb.TagNumber(2)
  $core.int get reportsResolved => $_getIZ(1);
  @$pb.TagNumber(2)
  set reportsResolved($core.int value) => $_setSignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasReportsResolved() => $_has(1);
  @$pb.TagNumber(2)
  void clearReportsResolved() => $_clearField(2);
}

/// One enforcement as its subject sees it.
class Enforcement extends $pb.GeneratedMessage {
  factory Enforcement({
    $core.String? enforcementId,
    EnforcementKind? kind,
    $core.String? ruleCode,
    $0.Timestamp? createdAt,
    $0.Timestamp? expiresAt,
    $core.bool? active,
    AppealState? appealState,
    ReportTargetType? targetType,
    $core.String? contentId,
    $0.Timestamp? appealDecidedAt,
    $core.String? message,
  }) {
    final result = Enforcement._();
    if (enforcementId != null) result.enforcementId = enforcementId;
    if (kind != null) result.kind = kind;
    if (ruleCode != null) result.ruleCode = ruleCode;
    if (createdAt != null) result.createdAt = createdAt;
    if (expiresAt != null) result.expiresAt = expiresAt;
    if (active != null) result.active = active;
    if (appealState != null) result.appealState = appealState;
    if (targetType != null) result.targetType = targetType;
    if (contentId != null) result.contentId = contentId;
    if (appealDecidedAt != null) result.appealDecidedAt = appealDecidedAt;
    if (message != null) result.message = message;
    return result;
  }

  Enforcement._();

  factory Enforcement.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Enforcement()..mergeFromBuffer(data, registry);
  factory Enforcement.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Enforcement()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Enforcement',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: Enforcement.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'enforcementId')
    ..aE<EnforcementKind>(2, _omitFieldNames ? '' : 'kind',
        enumValues: EnforcementKind.values)
    ..aOS(3, _omitFieldNames ? '' : 'ruleCode')
    ..aOM<$0.Timestamp>(4, _omitFieldNames ? '' : 'createdAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..aOM<$0.Timestamp>(5, _omitFieldNames ? '' : 'expiresAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..aOB(6, _omitFieldNames ? '' : 'active')
    ..aE<AppealState>(7, _omitFieldNames ? '' : 'appealState',
        enumValues: AppealState.values)
    ..aE<ReportTargetType>(8, _omitFieldNames ? '' : 'targetType',
        enumValues: ReportTargetType.values)
    ..aOS(9, _omitFieldNames ? '' : 'contentId')
    ..aOM<$0.Timestamp>(10, _omitFieldNames ? '' : 'appealDecidedAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..aOS(11, _omitFieldNames ? '' : 'message')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Enforcement clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Enforcement copyWith(void Function(Enforcement) updates) =>
      super.copyWith((message) => updates(message as Enforcement))
          as Enforcement;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Enforcement() / Enforcement.new instead')
  static Enforcement create() => Enforcement._();
  static $pb.GeneratedMessage $_createMessage() => Enforcement._();
  @$core.override
  Enforcement createEmptyInstance() => Enforcement._();
  @$core.pragma('dart2js:noInline')
  static Enforcement getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<Enforcement>(
          Enforcement.$_createMessage);
  static Enforcement? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get enforcementId => $_getSZ(0);
  @$pb.TagNumber(1)
  set enforcementId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasEnforcementId() => $_has(0);
  @$pb.TagNumber(1)
  void clearEnforcementId() => $_clearField(1);

  @$pb.TagNumber(2)
  EnforcementKind get kind => $_getN(1);
  @$pb.TagNumber(2)
  set kind(EnforcementKind value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasKind() => $_has(1);
  @$pb.TagNumber(2)
  void clearKind() => $_clearField(2);

  /// The rule the decision cites (the moderator's rule code, e.g. SPAM_LINKS).
  @$pb.TagNumber(3)
  $core.String get ruleCode => $_getSZ(2);
  @$pb.TagNumber(3)
  set ruleCode($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasRuleCode() => $_has(2);
  @$pb.TagNumber(3)
  void clearRuleCode() => $_clearField(3);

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

  /// Unset for WARN and BAN.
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

  /// Whether it restricts the account now (not expired, not lifted). Always false for WARN.
  @$pb.TagNumber(6)
  $core.bool get active => $_getBF(5);
  @$pb.TagNumber(6)
  set active($core.bool value) => $_setBool(5, value);
  @$pb.TagNumber(6)
  $core.bool hasActive() => $_has(5);
  @$pb.TagNumber(6)
  void clearActive() => $_clearField(6);

  @$pb.TagNumber(7)
  AppealState get appealState => $_getN(6);
  @$pb.TagNumber(7)
  set appealState(AppealState value) => $_setField(7, value);
  @$pb.TagNumber(7)
  $core.bool hasAppealState() => $_has(6);
  @$pb.TagNumber(7)
  void clearAppealState() => $_clearField(7);

  /// The content the decision was about, when it was content (POST, MESSAGE, LIST, COMMUNITY, BEACON): its type and
  /// id. Both unset for an ACCOUNT case, so content_id is never a user id.
  @$pb.TagNumber(8)
  ReportTargetType get targetType => $_getN(7);
  @$pb.TagNumber(8)
  set targetType(ReportTargetType value) => $_setField(8, value);
  @$pb.TagNumber(8)
  $core.bool hasTargetType() => $_has(7);
  @$pb.TagNumber(8)
  void clearTargetType() => $_clearField(8);

  @$pb.TagNumber(9)
  $core.String get contentId => $_getSZ(8);
  @$pb.TagNumber(9)
  set contentId($core.String value) => $_setString(8, value);
  @$pb.TagNumber(9)
  $core.bool hasContentId() => $_has(8);
  @$pb.TagNumber(9)
  void clearContentId() => $_clearField(9);

  @$pb.TagNumber(10)
  $0.Timestamp get appealDecidedAt => $_getN(9);
  @$pb.TagNumber(10)
  set appealDecidedAt($0.Timestamp value) => $_setField(10, value);
  @$pb.TagNumber(10)
  $core.bool hasAppealDecidedAt() => $_has(9);
  @$pb.TagNumber(10)
  void clearAppealDecidedAt() => $_clearField(10);
  @$pb.TagNumber(10)
  $0.Timestamp ensureAppealDecidedAt() => $_ensure(9);

  /// What the moderator wrote to the person (EnforceAccountRequest.message_to_author). "" when nothing was written.
  @$pb.TagNumber(11)
  $core.String get message => $_getSZ(10);
  @$pb.TagNumber(11)
  set message($core.String value) => $_setString(10, value);
  @$pb.TagNumber(11)
  $core.bool hasMessage() => $_has(10);
  @$pb.TagNumber(11)
  void clearMessage() => $_clearField(11);
}

/// An enforcement as staff see it.
class StaffEnforcement extends $pb.GeneratedMessage {
  factory StaffEnforcement({
    Enforcement? enforcement,
    $core.String? userId,
    $core.String? issuedBy,
    $core.String? caseId,
    $core.String? note,
    $core.String? appealText,
    $0.Timestamp? appealedAt,
  }) {
    final result = StaffEnforcement._();
    if (enforcement != null) result.enforcement = enforcement;
    if (userId != null) result.userId = userId;
    if (issuedBy != null) result.issuedBy = issuedBy;
    if (caseId != null) result.caseId = caseId;
    if (note != null) result.note = note;
    if (appealText != null) result.appealText = appealText;
    if (appealedAt != null) result.appealedAt = appealedAt;
    return result;
  }

  StaffEnforcement._();

  factory StaffEnforcement.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      StaffEnforcement()..mergeFromBuffer(data, registry);
  factory StaffEnforcement.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      StaffEnforcement()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'StaffEnforcement',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: StaffEnforcement.$_createMessage)
    ..aOM<Enforcement>(1, _omitFieldNames ? '' : 'enforcement',
        subBuilder: Enforcement.$_createMessage)
    ..aOS(2, _omitFieldNames ? '' : 'userId')
    ..aOS(3, _omitFieldNames ? '' : 'issuedBy')
    ..aOS(4, _omitFieldNames ? '' : 'caseId')
    ..aOS(5, _omitFieldNames ? '' : 'note')
    ..aOS(6, _omitFieldNames ? '' : 'appealText')
    ..aOM<$0.Timestamp>(7, _omitFieldNames ? '' : 'appealedAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  StaffEnforcement clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  StaffEnforcement copyWith(void Function(StaffEnforcement) updates) =>
      super.copyWith((message) => updates(message as StaffEnforcement))
          as StaffEnforcement;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use StaffEnforcement() / StaffEnforcement.new instead')
  static StaffEnforcement create() => StaffEnforcement._();
  static $pb.GeneratedMessage $_createMessage() => StaffEnforcement._();
  @$core.override
  StaffEnforcement createEmptyInstance() => StaffEnforcement._();
  @$core.pragma('dart2js:noInline')
  static StaffEnforcement getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<StaffEnforcement>(
          StaffEnforcement.$_createMessage);
  static StaffEnforcement? _defaultInstance;

  @$pb.TagNumber(1)
  Enforcement get enforcement => $_getN(0);
  @$pb.TagNumber(1)
  set enforcement(Enforcement value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasEnforcement() => $_has(0);
  @$pb.TagNumber(1)
  void clearEnforcement() => $_clearField(1);
  @$pb.TagNumber(1)
  Enforcement ensureEnforcement() => $_ensure(0);

  @$pb.TagNumber(2)
  $core.String get userId => $_getSZ(1);
  @$pb.TagNumber(2)
  set userId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasUserId() => $_has(1);
  @$pb.TagNumber(2)
  void clearUserId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get issuedBy => $_getSZ(2);
  @$pb.TagNumber(3)
  set issuedBy($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasIssuedBy() => $_has(2);
  @$pb.TagNumber(3)
  void clearIssuedBy() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get caseId => $_getSZ(3);
  @$pb.TagNumber(4)
  set caseId($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasCaseId() => $_has(3);
  @$pb.TagNumber(4)
  void clearCaseId() => $_clearField(4);

  /// The moderator's internal note (never shown to the subject).
  @$pb.TagNumber(5)
  $core.String get note => $_getSZ(4);
  @$pb.TagNumber(5)
  set note($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasNote() => $_has(4);
  @$pb.TagNumber(5)
  void clearNote() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.String get appealText => $_getSZ(5);
  @$pb.TagNumber(6)
  set appealText($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasAppealText() => $_has(5);
  @$pb.TagNumber(6)
  void clearAppealText() => $_clearField(6);

  @$pb.TagNumber(7)
  $0.Timestamp get appealedAt => $_getN(6);
  @$pb.TagNumber(7)
  set appealedAt($0.Timestamp value) => $_setField(7, value);
  @$pb.TagNumber(7)
  $core.bool hasAppealedAt() => $_has(6);
  @$pb.TagNumber(7)
  void clearAppealedAt() => $_clearField(7);
  @$pb.TagNumber(7)
  $0.Timestamp ensureAppealedAt() => $_ensure(6);
}

class GetMyEnforcementsRequest extends $pb.GeneratedMessage {
  factory GetMyEnforcementsRequest() => GetMyEnforcementsRequest._();

  GetMyEnforcementsRequest._();

  factory GetMyEnforcementsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetMyEnforcementsRequest()..mergeFromBuffer(data, registry);
  factory GetMyEnforcementsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetMyEnforcementsRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetMyEnforcementsRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: GetMyEnforcementsRequest.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetMyEnforcementsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetMyEnforcementsRequest copyWith(
          void Function(GetMyEnforcementsRequest) updates) =>
      super.copyWith((message) => updates(message as GetMyEnforcementsRequest))
          as GetMyEnforcementsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GetMyEnforcementsRequest() / GetMyEnforcementsRequest.new instead')
  static GetMyEnforcementsRequest create() => GetMyEnforcementsRequest._();
  static $pb.GeneratedMessage $_createMessage() => GetMyEnforcementsRequest._();
  @$core.override
  GetMyEnforcementsRequest createEmptyInstance() =>
      GetMyEnforcementsRequest._();
  @$core.pragma('dart2js:noInline')
  static GetMyEnforcementsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetMyEnforcementsRequest>(
          GetMyEnforcementsRequest.$_createMessage);
  static GetMyEnforcementsRequest? _defaultInstance;
}

class GetMyEnforcementsResponse extends $pb.GeneratedMessage {
  factory GetMyEnforcementsResponse({
    $core.Iterable<Enforcement>? enforcements,
  }) {
    final result = GetMyEnforcementsResponse._();
    if (enforcements != null) result.enforcements.addAll(enforcements);
    return result;
  }

  GetMyEnforcementsResponse._();

  factory GetMyEnforcementsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetMyEnforcementsResponse()..mergeFromBuffer(data, registry);
  factory GetMyEnforcementsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetMyEnforcementsResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetMyEnforcementsResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: GetMyEnforcementsResponse.$_createMessage)
    ..pPM<Enforcement>(1, _omitFieldNames ? '' : 'enforcements',
        subBuilder: Enforcement.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetMyEnforcementsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetMyEnforcementsResponse copyWith(
          void Function(GetMyEnforcementsResponse) updates) =>
      super.copyWith((message) => updates(message as GetMyEnforcementsResponse))
          as GetMyEnforcementsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GetMyEnforcementsResponse() / GetMyEnforcementsResponse.new instead')
  static GetMyEnforcementsResponse create() => GetMyEnforcementsResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      GetMyEnforcementsResponse._();
  @$core.override
  GetMyEnforcementsResponse createEmptyInstance() =>
      GetMyEnforcementsResponse._();
  @$core.pragma('dart2js:noInline')
  static GetMyEnforcementsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetMyEnforcementsResponse>(
          GetMyEnforcementsResponse.$_createMessage);
  static GetMyEnforcementsResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<Enforcement> get enforcements => $_getList(0);
}

class SubmitAppealRequest extends $pb.GeneratedMessage {
  factory SubmitAppealRequest({
    $core.String? enforcementId,
    $core.String? text,
    $core.String? idempotencyKey,
  }) {
    final result = SubmitAppealRequest._();
    if (enforcementId != null) result.enforcementId = enforcementId;
    if (text != null) result.text = text;
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    return result;
  }

  SubmitAppealRequest._();

  factory SubmitAppealRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SubmitAppealRequest()..mergeFromBuffer(data, registry);
  factory SubmitAppealRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SubmitAppealRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SubmitAppealRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: SubmitAppealRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'enforcementId')
    ..aOS(2, _omitFieldNames ? '' : 'text')
    ..aOS(3, _omitFieldNames ? '' : 'idempotencyKey')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SubmitAppealRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SubmitAppealRequest copyWith(void Function(SubmitAppealRequest) updates) =>
      super.copyWith((message) => updates(message as SubmitAppealRequest))
          as SubmitAppealRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use SubmitAppealRequest() / SubmitAppealRequest.new instead')
  static SubmitAppealRequest create() => SubmitAppealRequest._();
  static $pb.GeneratedMessage $_createMessage() => SubmitAppealRequest._();
  @$core.override
  SubmitAppealRequest createEmptyInstance() => SubmitAppealRequest._();
  @$core.pragma('dart2js:noInline')
  static SubmitAppealRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SubmitAppealRequest>(
          SubmitAppealRequest.$_createMessage);
  static SubmitAppealRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get enforcementId => $_getSZ(0);
  @$pb.TagNumber(1)
  set enforcementId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasEnforcementId() => $_has(0);
  @$pb.TagNumber(1)
  void clearEnforcementId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get text => $_getSZ(1);
  @$pb.TagNumber(2)
  set text($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasText() => $_has(1);
  @$pb.TagNumber(2)
  void clearText() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get idempotencyKey => $_getSZ(2);
  @$pb.TagNumber(3)
  set idempotencyKey($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasIdempotencyKey() => $_has(2);
  @$pb.TagNumber(3)
  void clearIdempotencyKey() => $_clearField(3);
}

class SubmitAppealResponse extends $pb.GeneratedMessage {
  factory SubmitAppealResponse({
    Enforcement? enforcement,
  }) {
    final result = SubmitAppealResponse._();
    if (enforcement != null) result.enforcement = enforcement;
    return result;
  }

  SubmitAppealResponse._();

  factory SubmitAppealResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SubmitAppealResponse()..mergeFromBuffer(data, registry);
  factory SubmitAppealResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SubmitAppealResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SubmitAppealResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: SubmitAppealResponse.$_createMessage)
    ..aOM<Enforcement>(1, _omitFieldNames ? '' : 'enforcement',
        subBuilder: Enforcement.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SubmitAppealResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SubmitAppealResponse copyWith(void Function(SubmitAppealResponse) updates) =>
      super.copyWith((message) => updates(message as SubmitAppealResponse))
          as SubmitAppealResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use SubmitAppealResponse() / SubmitAppealResponse.new instead')
  static SubmitAppealResponse create() => SubmitAppealResponse._();
  static $pb.GeneratedMessage $_createMessage() => SubmitAppealResponse._();
  @$core.override
  SubmitAppealResponse createEmptyInstance() => SubmitAppealResponse._();
  @$core.pragma('dart2js:noInline')
  static SubmitAppealResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SubmitAppealResponse>(
          SubmitAppealResponse.$_createMessage);
  static SubmitAppealResponse? _defaultInstance;

  @$pb.TagNumber(1)
  Enforcement get enforcement => $_getN(0);
  @$pb.TagNumber(1)
  set enforcement(Enforcement value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasEnforcement() => $_has(0);
  @$pb.TagNumber(1)
  void clearEnforcement() => $_clearField(1);
  @$pb.TagNumber(1)
  Enforcement ensureEnforcement() => $_ensure(0);
}

class EnforceAccountRequest extends $pb.GeneratedMessage {
  factory EnforceAccountRequest({
    $core.String? caseId,
    EnforcementKind? kind,
    $core.int? durationDays,
    $core.String? ruleCode,
    $core.String? note,
    $core.String? idempotencyKey,
    $core.String? messageToAuthor,
  }) {
    final result = EnforceAccountRequest._();
    if (caseId != null) result.caseId = caseId;
    if (kind != null) result.kind = kind;
    if (durationDays != null) result.durationDays = durationDays;
    if (ruleCode != null) result.ruleCode = ruleCode;
    if (note != null) result.note = note;
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (messageToAuthor != null) result.messageToAuthor = messageToAuthor;
    return result;
  }

  EnforceAccountRequest._();

  factory EnforceAccountRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      EnforceAccountRequest()..mergeFromBuffer(data, registry);
  factory EnforceAccountRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      EnforceAccountRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'EnforceAccountRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: EnforceAccountRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'caseId')
    ..aE<EnforcementKind>(2, _omitFieldNames ? '' : 'kind',
        enumValues: EnforcementKind.values)
    ..aI(3, _omitFieldNames ? '' : 'durationDays')
    ..aOS(4, _omitFieldNames ? '' : 'ruleCode')
    ..aOS(5, _omitFieldNames ? '' : 'note')
    ..aOS(6, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(7, _omitFieldNames ? '' : 'messageToAuthor')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  EnforceAccountRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  EnforceAccountRequest copyWith(
          void Function(EnforceAccountRequest) updates) =>
      super.copyWith((message) => updates(message as EnforceAccountRequest))
          as EnforceAccountRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use EnforceAccountRequest() / EnforceAccountRequest.new instead')
  static EnforceAccountRequest create() => EnforceAccountRequest._();
  static $pb.GeneratedMessage $_createMessage() => EnforceAccountRequest._();
  @$core.override
  EnforceAccountRequest createEmptyInstance() => EnforceAccountRequest._();
  @$core.pragma('dart2js:noInline')
  static EnforceAccountRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<EnforceAccountRequest>(
          EnforceAccountRequest.$_createMessage);
  static EnforceAccountRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get caseId => $_getSZ(0);
  @$pb.TagNumber(1)
  set caseId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasCaseId() => $_has(0);
  @$pb.TagNumber(1)
  void clearCaseId() => $_clearField(1);

  @$pb.TagNumber(2)
  EnforcementKind get kind => $_getN(1);
  @$pb.TagNumber(2)
  set kind(EnforcementKind value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasKind() => $_has(1);
  @$pb.TagNumber(2)
  void clearKind() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.int get durationDays => $_getIZ(2);
  @$pb.TagNumber(3)
  set durationDays($core.int value) => $_setSignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasDurationDays() => $_has(2);
  @$pb.TagNumber(3)
  void clearDurationDays() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get ruleCode => $_getSZ(3);
  @$pb.TagNumber(4)
  set ruleCode($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasRuleCode() => $_has(3);
  @$pb.TagNumber(4)
  void clearRuleCode() => $_clearField(4);

  /// Optional, <= 500 code points; internal (audit log and staff view only).
  @$pb.TagNumber(5)
  $core.String get note => $_getSZ(4);
  @$pb.TagNumber(5)
  set note($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasNote() => $_has(4);
  @$pb.TagNumber(5)
  void clearNote() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.String get idempotencyKey => $_getSZ(5);
  @$pb.TagNumber(6)
  set idempotencyKey($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasIdempotencyKey() => $_has(5);
  @$pb.TagNumber(6)
  void clearIdempotencyKey() => $_clearField(6);

  /// Optional, <= 500 code points; the person the decision is about reads it (Enforcement.message). Kept apart from
  /// note: the server never copies one into the other.
  @$pb.TagNumber(7)
  $core.String get messageToAuthor => $_getSZ(6);
  @$pb.TagNumber(7)
  set messageToAuthor($core.String value) => $_setString(6, value);
  @$pb.TagNumber(7)
  $core.bool hasMessageToAuthor() => $_has(6);
  @$pb.TagNumber(7)
  void clearMessageToAuthor() => $_clearField(7);
}

class EnforceAccountResponse extends $pb.GeneratedMessage {
  factory EnforceAccountResponse({
    StaffEnforcement? enforcement,
  }) {
    final result = EnforceAccountResponse._();
    if (enforcement != null) result.enforcement = enforcement;
    return result;
  }

  EnforceAccountResponse._();

  factory EnforceAccountResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      EnforceAccountResponse()..mergeFromBuffer(data, registry);
  factory EnforceAccountResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      EnforceAccountResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'EnforceAccountResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: EnforceAccountResponse.$_createMessage)
    ..aOM<StaffEnforcement>(1, _omitFieldNames ? '' : 'enforcement',
        subBuilder: StaffEnforcement.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  EnforceAccountResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  EnforceAccountResponse copyWith(
          void Function(EnforceAccountResponse) updates) =>
      super.copyWith((message) => updates(message as EnforceAccountResponse))
          as EnforceAccountResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use EnforceAccountResponse() / EnforceAccountResponse.new instead')
  static EnforceAccountResponse create() => EnforceAccountResponse._();
  static $pb.GeneratedMessage $_createMessage() => EnforceAccountResponse._();
  @$core.override
  EnforceAccountResponse createEmptyInstance() => EnforceAccountResponse._();
  @$core.pragma('dart2js:noInline')
  static EnforceAccountResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<EnforceAccountResponse>(
          EnforceAccountResponse.$_createMessage);
  static EnforceAccountResponse? _defaultInstance;

  @$pb.TagNumber(1)
  StaffEnforcement get enforcement => $_getN(0);
  @$pb.TagNumber(1)
  set enforcement(StaffEnforcement value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasEnforcement() => $_has(0);
  @$pb.TagNumber(1)
  void clearEnforcement() => $_clearField(1);
  @$pb.TagNumber(1)
  StaffEnforcement ensureEnforcement() => $_ensure(0);
}

class ListAppealsRequest extends $pb.GeneratedMessage {
  factory ListAppealsRequest({
    $core.int? pageSize,
    $core.String? pageToken,
  }) {
    final result = ListAppealsRequest._();
    if (pageSize != null) result.pageSize = pageSize;
    if (pageToken != null) result.pageToken = pageToken;
    return result;
  }

  ListAppealsRequest._();

  factory ListAppealsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListAppealsRequest()..mergeFromBuffer(data, registry);
  factory ListAppealsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListAppealsRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListAppealsRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: ListAppealsRequest.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'pageSize')
    ..aOS(2, _omitFieldNames ? '' : 'pageToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListAppealsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListAppealsRequest copyWith(void Function(ListAppealsRequest) updates) =>
      super.copyWith((message) => updates(message as ListAppealsRequest))
          as ListAppealsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ListAppealsRequest() / ListAppealsRequest.new instead')
  static ListAppealsRequest create() => ListAppealsRequest._();
  static $pb.GeneratedMessage $_createMessage() => ListAppealsRequest._();
  @$core.override
  ListAppealsRequest createEmptyInstance() => ListAppealsRequest._();
  @$core.pragma('dart2js:noInline')
  static ListAppealsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListAppealsRequest>(
          ListAppealsRequest.$_createMessage);
  static ListAppealsRequest? _defaultInstance;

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

class ListAppealsResponse extends $pb.GeneratedMessage {
  factory ListAppealsResponse({
    $core.Iterable<StaffEnforcement>? appeals,
    $core.String? nextPageToken,
  }) {
    final result = ListAppealsResponse._();
    if (appeals != null) result.appeals.addAll(appeals);
    if (nextPageToken != null) result.nextPageToken = nextPageToken;
    return result;
  }

  ListAppealsResponse._();

  factory ListAppealsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListAppealsResponse()..mergeFromBuffer(data, registry);
  factory ListAppealsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListAppealsResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListAppealsResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: ListAppealsResponse.$_createMessage)
    ..pPM<StaffEnforcement>(1, _omitFieldNames ? '' : 'appeals',
        subBuilder: StaffEnforcement.$_createMessage)
    ..aOS(2, _omitFieldNames ? '' : 'nextPageToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListAppealsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListAppealsResponse copyWith(void Function(ListAppealsResponse) updates) =>
      super.copyWith((message) => updates(message as ListAppealsResponse))
          as ListAppealsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use ListAppealsResponse() / ListAppealsResponse.new instead')
  static ListAppealsResponse create() => ListAppealsResponse._();
  static $pb.GeneratedMessage $_createMessage() => ListAppealsResponse._();
  @$core.override
  ListAppealsResponse createEmptyInstance() => ListAppealsResponse._();
  @$core.pragma('dart2js:noInline')
  static ListAppealsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListAppealsResponse>(
          ListAppealsResponse.$_createMessage);
  static ListAppealsResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<StaffEnforcement> get appeals => $_getList(0);

  @$pb.TagNumber(2)
  $core.String get nextPageToken => $_getSZ(1);
  @$pb.TagNumber(2)
  set nextPageToken($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasNextPageToken() => $_has(1);
  @$pb.TagNumber(2)
  void clearNextPageToken() => $_clearField(2);
}

class ResolveAppealRequest extends $pb.GeneratedMessage {
  factory ResolveAppealRequest({
    $core.String? enforcementId,
    AppealDecision? decision,
    $core.String? note,
  }) {
    final result = ResolveAppealRequest._();
    if (enforcementId != null) result.enforcementId = enforcementId;
    if (decision != null) result.decision = decision;
    if (note != null) result.note = note;
    return result;
  }

  ResolveAppealRequest._();

  factory ResolveAppealRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ResolveAppealRequest()..mergeFromBuffer(data, registry);
  factory ResolveAppealRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ResolveAppealRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ResolveAppealRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: ResolveAppealRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'enforcementId')
    ..aE<AppealDecision>(2, _omitFieldNames ? '' : 'decision',
        enumValues: AppealDecision.values)
    ..aOS(3, _omitFieldNames ? '' : 'note')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ResolveAppealRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ResolveAppealRequest copyWith(void Function(ResolveAppealRequest) updates) =>
      super.copyWith((message) => updates(message as ResolveAppealRequest))
          as ResolveAppealRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ResolveAppealRequest() / ResolveAppealRequest.new instead')
  static ResolveAppealRequest create() => ResolveAppealRequest._();
  static $pb.GeneratedMessage $_createMessage() => ResolveAppealRequest._();
  @$core.override
  ResolveAppealRequest createEmptyInstance() => ResolveAppealRequest._();
  @$core.pragma('dart2js:noInline')
  static ResolveAppealRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ResolveAppealRequest>(
          ResolveAppealRequest.$_createMessage);
  static ResolveAppealRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get enforcementId => $_getSZ(0);
  @$pb.TagNumber(1)
  set enforcementId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasEnforcementId() => $_has(0);
  @$pb.TagNumber(1)
  void clearEnforcementId() => $_clearField(1);

  @$pb.TagNumber(2)
  AppealDecision get decision => $_getN(1);
  @$pb.TagNumber(2)
  set decision(AppealDecision value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasDecision() => $_has(1);
  @$pb.TagNumber(2)
  void clearDecision() => $_clearField(2);

  /// Optional, <= 500 code points; internal.
  @$pb.TagNumber(3)
  $core.String get note => $_getSZ(2);
  @$pb.TagNumber(3)
  set note($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasNote() => $_has(2);
  @$pb.TagNumber(3)
  void clearNote() => $_clearField(3);
}

class ResolveAppealResponse extends $pb.GeneratedMessage {
  factory ResolveAppealResponse({
    StaffEnforcement? enforcement,
  }) {
    final result = ResolveAppealResponse._();
    if (enforcement != null) result.enforcement = enforcement;
    return result;
  }

  ResolveAppealResponse._();

  factory ResolveAppealResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ResolveAppealResponse()..mergeFromBuffer(data, registry);
  factory ResolveAppealResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ResolveAppealResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ResolveAppealResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: ResolveAppealResponse.$_createMessage)
    ..aOM<StaffEnforcement>(1, _omitFieldNames ? '' : 'enforcement',
        subBuilder: StaffEnforcement.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ResolveAppealResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ResolveAppealResponse copyWith(
          void Function(ResolveAppealResponse) updates) =>
      super.copyWith((message) => updates(message as ResolveAppealResponse))
          as ResolveAppealResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ResolveAppealResponse() / ResolveAppealResponse.new instead')
  static ResolveAppealResponse create() => ResolveAppealResponse._();
  static $pb.GeneratedMessage $_createMessage() => ResolveAppealResponse._();
  @$core.override
  ResolveAppealResponse createEmptyInstance() => ResolveAppealResponse._();
  @$core.pragma('dart2js:noInline')
  static ResolveAppealResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ResolveAppealResponse>(
          ResolveAppealResponse.$_createMessage);
  static ResolveAppealResponse? _defaultInstance;

  @$pb.TagNumber(1)
  StaffEnforcement get enforcement => $_getN(0);
  @$pb.TagNumber(1)
  set enforcement(StaffEnforcement value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasEnforcement() => $_has(0);
  @$pb.TagNumber(1)
  void clearEnforcement() => $_clearField(1);
  @$pb.TagNumber(1)
  StaffEnforcement ensureEnforcement() => $_ensure(0);
}

class SetContentLockdownRequest extends $pb.GeneratedMessage {
  factory SetContentLockdownRequest({
    $core.String? idempotencyKey,
    $core.String? postId,
    $core.bool? locked,
    $core.String? reason,
    $core.int? durationHours,
  }) {
    final result = SetContentLockdownRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (postId != null) result.postId = postId;
    if (locked != null) result.locked = locked;
    if (reason != null) result.reason = reason;
    if (durationHours != null) result.durationHours = durationHours;
    return result;
  }

  SetContentLockdownRequest._();

  factory SetContentLockdownRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetContentLockdownRequest()..mergeFromBuffer(data, registry);
  factory SetContentLockdownRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetContentLockdownRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SetContentLockdownRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: SetContentLockdownRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'postId')
    ..aOB(3, _omitFieldNames ? '' : 'locked')
    ..aOS(4, _omitFieldNames ? '' : 'reason')
    ..aI(5, _omitFieldNames ? '' : 'durationHours')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetContentLockdownRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetContentLockdownRequest copyWith(
          void Function(SetContentLockdownRequest) updates) =>
      super.copyWith((message) => updates(message as SetContentLockdownRequest))
          as SetContentLockdownRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use SetContentLockdownRequest() / SetContentLockdownRequest.new instead')
  static SetContentLockdownRequest create() => SetContentLockdownRequest._();
  static $pb.GeneratedMessage $_createMessage() =>
      SetContentLockdownRequest._();
  @$core.override
  SetContentLockdownRequest createEmptyInstance() =>
      SetContentLockdownRequest._();
  @$core.pragma('dart2js:noInline')
  static SetContentLockdownRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SetContentLockdownRequest>(
          SetContentLockdownRequest.$_createMessage);
  static SetContentLockdownRequest? _defaultInstance;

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
  $core.bool get locked => $_getBF(2);
  @$pb.TagNumber(3)
  set locked($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasLocked() => $_has(2);
  @$pb.TagNumber(3)
  void clearLocked() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get reason => $_getSZ(3);
  @$pb.TagNumber(4)
  set reason($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasReason() => $_has(3);
  @$pb.TagNumber(4)
  void clearReason() => $_clearField(4);

  /// Optional duration in hours (default 24, max 72). Ignored when locked = false.
  @$pb.TagNumber(5)
  $core.int get durationHours => $_getIZ(4);
  @$pb.TagNumber(5)
  set durationHours($core.int value) => $_setSignedInt32(4, value);
  @$pb.TagNumber(5)
  $core.bool hasDurationHours() => $_has(4);
  @$pb.TagNumber(5)
  void clearDurationHours() => $_clearField(5);
}

class SetContentLockdownResponse extends $pb.GeneratedMessage {
  factory SetContentLockdownResponse({
    $core.bool? locked,
    $0.Timestamp? expiresAt,
  }) {
    final result = SetContentLockdownResponse._();
    if (locked != null) result.locked = locked;
    if (expiresAt != null) result.expiresAt = expiresAt;
    return result;
  }

  SetContentLockdownResponse._();

  factory SetContentLockdownResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetContentLockdownResponse()..mergeFromBuffer(data, registry);
  factory SetContentLockdownResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetContentLockdownResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SetContentLockdownResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.moderation.v1'),
      createEmptyInstance: SetContentLockdownResponse.$_createMessage)
    ..aOB(1, _omitFieldNames ? '' : 'locked')
    ..aOM<$0.Timestamp>(2, _omitFieldNames ? '' : 'expiresAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetContentLockdownResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetContentLockdownResponse copyWith(
          void Function(SetContentLockdownResponse) updates) =>
      super.copyWith(
              (message) => updates(message as SetContentLockdownResponse))
          as SetContentLockdownResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use SetContentLockdownResponse() / SetContentLockdownResponse.new instead')
  static SetContentLockdownResponse create() => SetContentLockdownResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      SetContentLockdownResponse._();
  @$core.override
  SetContentLockdownResponse createEmptyInstance() =>
      SetContentLockdownResponse._();
  @$core.pragma('dart2js:noInline')
  static SetContentLockdownResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SetContentLockdownResponse>(
          SetContentLockdownResponse.$_createMessage);
  static SetContentLockdownResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $core.bool get locked => $_getBF(0);
  @$pb.TagNumber(1)
  set locked($core.bool value) => $_setBool(0, value);
  @$pb.TagNumber(1)
  $core.bool hasLocked() => $_has(0);
  @$pb.TagNumber(1)
  void clearLocked() => $_clearField(1);

  @$pb.TagNumber(2)
  $0.Timestamp get expiresAt => $_getN(1);
  @$pb.TagNumber(2)
  set expiresAt($0.Timestamp value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasExpiresAt() => $_has(1);
  @$pb.TagNumber(2)
  void clearExpiresAt() => $_clearField(2);
  @$pb.TagNumber(2)
  $0.Timestamp ensureExpiresAt() => $_ensure(1);
}

class ModerationServiceApi {
  final $pb.RpcClient _client;

  ModerationServiceApi(this._client);

  /// Report a post or an account. Quota: 20 reports/day (quotas/{uid}, `reports` counter; 5/day for accounts younger
  /// than 24 h).
  /// target_type POST: target_id is a 19-digit post id; the post must be visible to the caller exactly as GetPost
  /// defines (missing, deleted, taken-down, blocked-author or non-ACTIVE-author => NOT_FOUND, one message for every
  /// cause). target_type ACCOUNT: target_id is a user id; visible exactly as GetProfile defines (missing, non-ACTIVE
  /// or blocked-the-caller => NOT_FOUND).
  /// Reporting your own post, account, message, list or community (one you own) => INVALID_ARGUMENT + VALIDATION field
  /// "target_id".
  /// note: optional, <= 500 code points after NFC and trim; control characters other than LF => VALIDATION "note".
  /// The report doc copies the reported post's text, author handle and media ids ("evidence"), so a later author
  /// delete does not destroy it. For target_type ACCOUNT the evidence is the profile as the reporter saw it: handle,
  /// display name, bio, location, website and avatar URL, copied from the profile
  /// the call already loads, so a link or image cannot be swapped before triage. While
  /// FEATURE_PROFILE_EXTRAS is globally off the reporter sees no website, so none is kept. Retention and access follow
  /// the post evidence: resolved + 90 days, never returned to any client.
  /// Idempotency: the report doc id is derived from (reporter, target_type, target_id), so the same reporter reporting
  /// the same target again is a success with already_reported=true, writing nothing and charging no quota, regardless of
  /// idempotency_key. idempotency_key (required, <= 64 chars) is still validated for contract uniformity.
  /// A new report creates the report doc and charges the quota; a replay does neither. No async work.
  $async.Future<ReportContentResponse> reportContent(
          $pb.ClientContext? ctx, ReportContentRequest request) =>
      _client.invoke<ReportContentResponse>(ctx, 'ModerationService',
          'ReportContent', request, ReportContentResponse());

  /// The caller's own enforcements (enforcements/{id} where uid is the caller), newest first, at most 50: what was
  /// decided, the rule, until when, and the appeal's state. Never names the reporter or the moderator. Not behind
  /// FEATURE_REPORTS, and reachable by a suspended account (it is how the app explains the restriction).
  $async.Future<GetMyEnforcementsResponse> getMyEnforcements(
          $pb.ClientContext? ctx, GetMyEnforcementsRequest request) =>
      _client.invoke<GetMyEnforcementsResponse>(ctx, 'ModerationService',
          'GetMyEnforcements', request, GetMyEnforcementsResponse());

  /// Appeal one of the caller's enforcements, once: text is required, 1-1000 code points after NFC and trim (control
  /// characters other than LF => VALIDATION "text"). Someone else's or a missing enforcement => NOT_FOUND. One that
  /// was already appealed => FAILED_PRECONDITION + ERROR_REASON_MODERATION_CONFLICT, except a retry with the same
  /// idempotency_key, which is a replay. A lifted enforcement cannot be appealed (same error). Reachable by a
  /// suspended account.
  $async.Future<SubmitAppealResponse> submitAppeal(
          $pb.ClientContext? ctx, SubmitAppealRequest request) =>
      _client.invoke<SubmitAppealResponse>(ctx, 'ModerationService',
          'SubmitAppeal', request, SubmitAppealResponse());
}

/// ModerationAdminService is the platform moderators' queue (the moderation console). Every RPC first reads the caller's
/// staff role server-side (staffRoles/{uid}, never anything in the request) and refuses a caller whose role lacks the
/// permission with PERMISSION_DENIED + ERROR_REASON_FORBIDDEN, before any other lookup. Regular users and community
/// moderators are never staff: community moderators keep acting through dzeroth.communities.v1 only. No flag gates this
/// service: until an ADMIN grants a role (`opsctl staff`), no caller passes the role check.
///
/// A case (moderationCases/{caseId}) groups every report about one target. Its state machine:
///   PENDING -> IN_REVIEW (ClaimCase) -> ACTIONED | DISMISSED (ResolveCase); IN_REVIEW -> PENDING (ReleaseCase or lease expiry);
///   DISMISSED -> PENDING when a new distinct reporter reports it again. APPEALED and APPEAL_RESOLVED are set by appeals.
/// Concurrency: every write carries the case's expected_version; a stale version is ABORTED + ERROR_REASON_MODERATION_CONFLICT and
/// writes nothing, so two moderators can never both act on one case. A claim is a 15-minute lease: another moderator's
/// live claim is FAILED_PRECONDITION + ERROR_REASON_MODERATION_CONFLICT. Every state change writes its moderationAudit entry in the
/// same transaction. Reports never trigger an automated takedown: counts and weights only order the queue.
/// Privacy: reporter ids are returned to ADMIN only; a moderator sees each reporter's account age bucket.
class ModerationAdminServiceApi {
  final $pb.RpcClient _client;

  ModerationAdminServiceApi(this._client);

  /// The caller's staff role (STAFF_ROLE_NONE for everyone else, never an error), so the client can show the console.
  /// A display hint only: every other RPC checks the role again.
  $async.Future<GetStaffRoleResponse> getStaffRole(
          $pb.ClientContext? ctx, GetStaffRoleRequest request) =>
      _client.invoke<GetStaffRoleResponse>(ctx, 'ModerationAdminService',
          'GetStaffRole', request, GetStaffRoleResponse());

  /// The queue, highest priority first, then oldest first. state is required (UNSPECIFIED => VALIDATION "state");
  /// target_type and severity optionally narrow it. page_size 0 => 25, max 50. page_token is opaque; a malformed one is
  /// VALIDATION "page_token".
  $async.Future<ListCasesResponse> listCases(
          $pb.ClientContext? ctx, ListCasesRequest request) =>
      _client.invoke<ListCasesResponse>(ctx, 'ModerationAdminService',
          'ListCases', request, ListCasesResponse());

  /// One case with its reports (newest first, at most 50), the newest report's evidence and the case's audit trail
  /// (newest first, at most 50). Missing => NOT_FOUND.
  $async.Future<GetCaseResponse> getCase(
          $pb.ClientContext? ctx, GetCaseRequest request) =>
      _client.invoke<GetCaseResponse>(
          ctx, 'ModerationAdminService', 'GetCase', request, GetCaseResponse());

  /// PENDING -> IN_REVIEW for the caller with a 15-minute lease. The caller's own live claim is renewed. A resolved case
  /// => FAILED_PRECONDITION + ERROR_REASON_MODERATION_CONFLICT.
  $async.Future<ClaimCaseResponse> claimCase(
          $pb.ClientContext? ctx, ClaimCaseRequest request) =>
      _client.invoke<ClaimCaseResponse>(ctx, 'ModerationAdminService',
          'ClaimCase', request, ClaimCaseResponse());

  /// IN_REVIEW -> PENDING. Only the claimant, or an ADMIN, may release a live claim.
  $async.Future<ReleaseCaseResponse> releaseCase(
          $pb.ClientContext? ctx, ReleaseCaseRequest request) =>
      _client.invoke<ReleaseCaseResponse>(ctx, 'ModerationAdminService',
          'ReleaseCase', request, ReleaseCaseResponse());

  /// Close the case with action and a mandatory rule code (1-64 of [A-Z0-9_], else VALIDATION "rule_code"). The case must
  /// be IN_REVIEW and claimed by the caller (else FAILED_PRECONDITION + ERROR_REASON_MODERATION_CONFLICT). Every OPEN report of the
  /// case is resolved with it. TAKEDOWN_CONTENT is supported for POST targets (else VALIDATION "action") and hides the
  /// post exactly like `opsctl takedown-post`. idempotency_key (16-64 of [A-Za-z0-9_-]) makes a retry a replay.
  $async.Future<ResolveCaseResponse> resolveCase(
          $pb.ClientContext? ctx, ResolveCaseRequest request) =>
      _client.invoke<ResolveCaseResponse>(ctx, 'ModerationAdminService',
          'ResolveCase', request, ResolveCaseResponse());

  /// Enforce against the account behind a case: the reported account (ACCOUNT case) or the owner of the reported
  /// content. kind is WARN, RESTRICT_POSTING, RESTRICT_MESSAGING, LEADERBOARD_DISQUALIFY or SUSPEND_TEMPORARY (BAN is
  /// `opsctl suspend-user`, else VALIDATION "kind"); duration_days is 0 for WARN and one of 1, 3, 7, 30 (90 for
  /// LEADERBOARD_DISQUALIFY too) otherwise, else VALIDATION "duration_days". Needs the enforce_account permission and
  /// the caller's own live claim on the case (FAILED_PRECONDITION + ERROR_REASON_MODERATION_CONFLICT otherwise). The
  /// enforcement, the account's restriction summary and the ENFORCEMENT audit entry commit together; an
  /// idempotency_key retry is a replay. A restriction takes effect within 60 s (the per-instance cache).
  $async.Future<EnforceAccountResponse> enforceAccount(
          $pb.ClientContext? ctx, EnforceAccountRequest request) =>
      _client.invoke<EnforceAccountResponse>(ctx, 'ModerationAdminService',
          'EnforceAccount', request, EnforceAccountResponse());

  /// Appeals waiting for a decision, oldest first. page_size 0 => 25, max 50.
  $async.Future<ListAppealsResponse> listAppeals(
          $pb.ClientContext? ctx, ListAppealsRequest request) =>
      _client.invoke<ListAppealsResponse>(ctx, 'ModerationAdminService',
          'ListAppeals', request, ListAppealsResponse());

  /// Decide a PENDING appeal: UPHOLD keeps the enforcement, OVERTURN lifts it (and its restriction) at once. The
  /// moderator who issued the enforcement cannot decide its appeal (FORBIDDEN), unless they are an ADMIN. Deciding an
  /// already decided appeal the same way is a replay; the other way is FAILED_PRECONDITION +
  /// ERROR_REASON_MODERATION_CONFLICT.
  $async.Future<ResolveAppealResponse> resolveAppeal(
          $pb.ClientContext? ctx, ResolveAppealRequest request) =>
      _client.invoke<ResolveAppealResponse>(ctx, 'ModerationAdminService',
          'ResolveAppeal', request, ResolveAppealResponse());

  /// Place or lift content lockdown on a high-risk post (FEATURE_REPORT_INTEGRITY). While locked,
  /// new replies enter PENDING_APPROVAL (capped at 50) and reports are held for operator review.
  $async.Future<SetContentLockdownResponse> setContentLockdown(
          $pb.ClientContext? ctx, SetContentLockdownRequest request) =>
      _client.invoke<SetContentLockdownResponse>(ctx, 'ModerationAdminService',
          'SetContentLockdown', request, SetContentLockdownResponse());
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
