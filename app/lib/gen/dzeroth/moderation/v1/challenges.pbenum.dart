// This is a generated file - do not edit.
//
// Generated from dzeroth/moderation/v1/challenges.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:protobuf/protobuf.dart' as $pb;

class ChallengeStatus extends $pb.ProtobufEnum {
  static const ChallengeStatus CHALLENGE_STATUS_UNSPECIFIED = ChallengeStatus._(
      0, _omitEnumNames ? '' : 'CHALLENGE_STATUS_UNSPECIFIED');
  static const ChallengeStatus CHALLENGE_STATUS_OPEN =
      ChallengeStatus._(1, _omitEnumNames ? '' : 'CHALLENGE_STATUS_OPEN');
  static const ChallengeStatus CHALLENGE_STATUS_UPHELD =
      ChallengeStatus._(2, _omitEnumNames ? '' : 'CHALLENGE_STATUS_UPHELD');
  static const ChallengeStatus CHALLENGE_STATUS_REJECTED =
      ChallengeStatus._(3, _omitEnumNames ? '' : 'CHALLENGE_STATUS_REJECTED');
  static const ChallengeStatus CHALLENGE_STATUS_WITHDRAWN =
      ChallengeStatus._(4, _omitEnumNames ? '' : 'CHALLENGE_STATUS_WITHDRAWN');

  static const $core.List<ChallengeStatus> values = <ChallengeStatus>[
    CHALLENGE_STATUS_UNSPECIFIED,
    CHALLENGE_STATUS_OPEN,
    CHALLENGE_STATUS_UPHELD,
    CHALLENGE_STATUS_REJECTED,
    CHALLENGE_STATUS_WITHDRAWN,
  ];

  static final $core.List<ChallengeStatus?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 4);
  static ChallengeStatus? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ChallengeStatus._(super.value, super.name);
}

class ChallengeStage extends $pb.ProtobufEnum {
  static const ChallengeStage CHALLENGE_STAGE_UNSPECIFIED =
      ChallengeStage._(0, _omitEnumNames ? '' : 'CHALLENGE_STAGE_UNSPECIFIED');
  static const ChallengeStage CHALLENGE_STAGE_AUTHOR_RESPONSE =
      ChallengeStage._(
          1, _omitEnumNames ? '' : 'CHALLENGE_STAGE_AUTHOR_RESPONSE');
  static const ChallengeStage CHALLENGE_STAGE_PEER_VALIDATION =
      ChallengeStage._(
          2, _omitEnumNames ? '' : 'CHALLENGE_STAGE_PEER_VALIDATION');
  static const ChallengeStage CHALLENGE_STAGE_OPERATOR_REVIEW =
      ChallengeStage._(
          3, _omitEnumNames ? '' : 'CHALLENGE_STAGE_OPERATOR_REVIEW');
  static const ChallengeStage CHALLENGE_STAGE_CLOSED =
      ChallengeStage._(4, _omitEnumNames ? '' : 'CHALLENGE_STAGE_CLOSED');

  static const $core.List<ChallengeStage> values = <ChallengeStage>[
    CHALLENGE_STAGE_UNSPECIFIED,
    CHALLENGE_STAGE_AUTHOR_RESPONSE,
    CHALLENGE_STAGE_PEER_VALIDATION,
    CHALLENGE_STAGE_OPERATOR_REVIEW,
    CHALLENGE_STAGE_CLOSED,
  ];

  static final $core.List<ChallengeStage?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 4);
  static ChallengeStage? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ChallengeStage._(super.value, super.name);
}

class ChallengeVoteValue extends $pb.ProtobufEnum {
  static const ChallengeVoteValue CHALLENGE_VOTE_VALUE_UNSPECIFIED =
      ChallengeVoteValue._(
          0, _omitEnumNames ? '' : 'CHALLENGE_VOTE_VALUE_UNSPECIFIED');
  static const ChallengeVoteValue CHALLENGE_VOTE_VALUE_UPHOLD =
      ChallengeVoteValue._(
          1, _omitEnumNames ? '' : 'CHALLENGE_VOTE_VALUE_UPHOLD');
  static const ChallengeVoteValue CHALLENGE_VOTE_VALUE_REJECT =
      ChallengeVoteValue._(
          2, _omitEnumNames ? '' : 'CHALLENGE_VOTE_VALUE_REJECT');

  static const $core.List<ChallengeVoteValue> values = <ChallengeVoteValue>[
    CHALLENGE_VOTE_VALUE_UNSPECIFIED,
    CHALLENGE_VOTE_VALUE_UPHOLD,
    CHALLENGE_VOTE_VALUE_REJECT,
  ];

  static final $core.List<ChallengeVoteValue?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static ChallengeVoteValue? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ChallengeVoteValue._(super.value, super.name);
}

class ModLogKind extends $pb.ProtobufEnum {
  static const ModLogKind MOD_LOG_KIND_UNSPECIFIED =
      ModLogKind._(0, _omitEnumNames ? '' : 'MOD_LOG_KIND_UNSPECIFIED');
  static const ModLogKind MOD_LOG_KIND_LABEL_SET =
      ModLogKind._(1, _omitEnumNames ? '' : 'MOD_LOG_KIND_LABEL_SET');
  static const ModLogKind MOD_LOG_KIND_CHALLENGE_OPENED =
      ModLogKind._(2, _omitEnumNames ? '' : 'MOD_LOG_KIND_CHALLENGE_OPENED');
  static const ModLogKind MOD_LOG_KIND_CHALLENGE_RESOLVED =
      ModLogKind._(3, _omitEnumNames ? '' : 'MOD_LOG_KIND_CHALLENGE_RESOLVED');
  static const ModLogKind MOD_LOG_KIND_LOCKDOWN =
      ModLogKind._(4, _omitEnumNames ? '' : 'MOD_LOG_KIND_LOCKDOWN');
  static const ModLogKind MOD_LOG_KIND_TAKEDOWN =
      ModLogKind._(5, _omitEnumNames ? '' : 'MOD_LOG_KIND_TAKEDOWN');
  static const ModLogKind MOD_LOG_KIND_RESTORED =
      ModLogKind._(6, _omitEnumNames ? '' : 'MOD_LOG_KIND_RESTORED');

  /// The author answered a challenge without accepting it.
  static const ModLogKind MOD_LOG_KIND_AUTHOR_REPLIED =
      ModLogKind._(7, _omitEnumNames ? '' : 'MOD_LOG_KIND_AUTHOR_REPLIED');

  static const $core.List<ModLogKind> values = <ModLogKind>[
    MOD_LOG_KIND_UNSPECIFIED,
    MOD_LOG_KIND_LABEL_SET,
    MOD_LOG_KIND_CHALLENGE_OPENED,
    MOD_LOG_KIND_CHALLENGE_RESOLVED,
    MOD_LOG_KIND_LOCKDOWN,
    MOD_LOG_KIND_TAKEDOWN,
    MOD_LOG_KIND_RESTORED,
    MOD_LOG_KIND_AUTHOR_REPLIED,
  ];

  static final $core.List<ModLogKind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 7);
  static ModLogKind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ModLogKind._(super.value, super.name);
}

/// Who settled a challenge. A role, never a person.
class ModLogDecider extends $pb.ProtobufEnum {
  static const ModLogDecider MOD_LOG_DECIDER_UNSPECIFIED =
      ModLogDecider._(0, _omitEnumNames ? '' : 'MOD_LOG_DECIDER_UNSPECIFIED');
  static const ModLogDecider MOD_LOG_DECIDER_AUTHOR =
      ModLogDecider._(1, _omitEnumNames ? '' : 'MOD_LOG_DECIDER_AUTHOR');
  static const ModLogDecider MOD_LOG_DECIDER_READERS =
      ModLogDecider._(2, _omitEnumNames ? '' : 'MOD_LOG_DECIDER_READERS');
  static const ModLogDecider MOD_LOG_DECIDER_MODERATOR =
      ModLogDecider._(3, _omitEnumNames ? '' : 'MOD_LOG_DECIDER_MODERATOR');

  static const $core.List<ModLogDecider> values = <ModLogDecider>[
    MOD_LOG_DECIDER_UNSPECIFIED,
    MOD_LOG_DECIDER_AUTHOR,
    MOD_LOG_DECIDER_READERS,
    MOD_LOG_DECIDER_MODERATOR,
  ];

  static final $core.List<ModLogDecider?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static ModLogDecider? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ModLogDecider._(super.value, super.name);
}

const $core.bool _omitEnumNames =
    $core.bool.fromEnvironment('protobuf.omit_enum_names');
