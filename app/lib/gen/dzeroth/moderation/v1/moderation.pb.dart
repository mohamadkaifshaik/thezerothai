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
  }) {
    final result = ReportContentRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (targetType != null) result.targetType = targetType;
    if (targetId != null) result.targetId = targetId;
    if (reason != null) result.reason = reason;
    if (note != null) result.note = note;
    if (messagePayload != null) result.messagePayload = messagePayload;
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
  }) {
    final result = CaseEvidence._();
    if (fields != null) result.fields.addAll(fields);
    if (mediaIds != null) result.mediaIds.addAll(mediaIds);
    if (messageEncrypted != null) result.messageEncrypted = messageEncrypted;
    if (messageVerified != null) result.messageVerified = messageVerified;
    if (textExpired != null) result.textExpired = textExpired;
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
  }) {
    final result = GetCaseResponse._();
    if (case_1 != null) result.case_1 = case_1;
    if (reports != null) result.reports.addAll(reports);
    if (evidence != null) result.evidence = evidence;
    if (audit != null) result.audit.addAll(audit);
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
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
