// This is a generated file - do not edit.
//
// Generated from dzeroth/stories/v1/stories.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:protobuf/protobuf.dart' as $pb;

/// Why someone added a note (the quick reason they tapped).
class StoryReason extends $pb.ProtobufEnum {
  static const StoryReason STORY_REASON_UNSPECIFIED =
      StoryReason._(0, _omitEnumNames ? '' : 'STORY_REASON_UNSPECIFIED');
  static const StoryReason STORY_REASON_MISSING_CONTEXT =
      StoryReason._(1, _omitEnumNames ? '' : 'STORY_REASON_MISSING_CONTEXT');
  static const StoryReason STORY_REASON_OLD_CLIP =
      StoryReason._(2, _omitEnumNames ? '' : 'STORY_REASON_OLD_CLIP');
  static const StoryReason STORY_REASON_MISLEADING =
      StoryReason._(3, _omitEnumNames ? '' : 'STORY_REASON_MISLEADING');
  static const StoryReason STORY_REASON_EDITED_OR_AI =
      StoryReason._(4, _omitEnumNames ? '' : 'STORY_REASON_EDITED_OR_AI');
  static const StoryReason STORY_REASON_SCAM_OR_FAKE =
      StoryReason._(5, _omitEnumNames ? '' : 'STORY_REASON_SCAM_OR_FAKE');

  /// What happened later. The only reason whose published AFTER note makes the story VERIFIED ("Outcome added").
  static const StoryReason STORY_REASON_LATER_UPDATE =
      StoryReason._(6, _omitEnumNames ? '' : 'STORY_REASON_LATER_UPDATE');

  static const $core.List<StoryReason> values = <StoryReason>[
    STORY_REASON_UNSPECIFIED,
    STORY_REASON_MISSING_CONTEXT,
    STORY_REASON_OLD_CLIP,
    STORY_REASON_MISLEADING,
    STORY_REASON_EDITED_OR_AI,
    STORY_REASON_SCAM_OR_FAKE,
    STORY_REASON_LATER_UPDATE,
  ];

  static final $core.List<StoryReason?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 6);
  static StoryReason? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const StoryReason._(super.value, super.name);
}

/// A contributor's standing: a number of helpful (published) notes and an accuracy, helpful / (helpful + not helpful).
/// Community-rated: clients never label a tier as a verification.
class ContributorTier extends $pb.ProtobufEnum {
  static const ContributorTier CONTRIBUTOR_TIER_UNSPECIFIED = ContributorTier._(
      0, _omitEnumNames ? '' : 'CONTRIBUTOR_TIER_UNSPECIFIED');

  /// 3 helpful notes, 70 %.
  static const ContributorTier CONTRIBUTOR_TIER_CONTRIBUTOR = ContributorTier._(
      1, _omitEnumNames ? '' : 'CONTRIBUTOR_TIER_CONTRIBUTOR');

  /// 15 helpful notes, 80 %.
  static const ContributorTier CONTRIBUTOR_TIER_CONTEXT_BUILDER =
      ContributorTier._(
          2, _omitEnumNames ? '' : 'CONTRIBUTOR_TIER_CONTEXT_BUILDER');

  /// 50 helpful notes, 88 %.
  static const ContributorTier CONTRIBUTOR_TIER_TRUSTED_CONTRIBUTOR =
      ContributorTier._(
          3, _omitEnumNames ? '' : 'CONTRIBUTOR_TIER_TRUSTED_CONTRIBUTOR');

  static const $core.List<ContributorTier> values = <ContributorTier>[
    CONTRIBUTOR_TIER_UNSPECIFIED,
    CONTRIBUTOR_TIER_CONTRIBUTOR,
    CONTRIBUTOR_TIER_CONTEXT_BUILDER,
    CONTRIBUTOR_TIER_TRUSTED_CONTRIBUTOR,
  ];

  static final $core.List<ContributorTier?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static ContributorTier? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ContributorTier._(super.value, super.name);
}

class StoryType extends $pb.ProtobufEnum {
  static const StoryType STORY_TYPE_UNSPECIFIED =
      StoryType._(0, _omitEnumNames ? '' : 'STORY_TYPE_UNSPECIFIED');

  /// An incident: BEFORE -> THIS CLIP (YOU ARE HERE) -> AFTER.
  static const StoryType STORY_TYPE_EVENT =
      StoryType._(1, _omitEnumNames ? '' : 'STORY_TYPE_EVENT');

  /// A claim: ORIGINAL SOURCE -> THIS POST -> VERIFIED CONTEXT.
  static const StoryType STORY_TYPE_CLAIM =
      StoryType._(2, _omitEnumNames ? '' : 'STORY_TYPE_CLAIM');

  static const $core.List<StoryType> values = <StoryType>[
    STORY_TYPE_UNSPECIFIED,
    STORY_TYPE_EVENT,
    STORY_TYPE_CLAIM,
  ];

  static final $core.List<StoryType?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static StoryType? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const StoryType._(super.value, super.name);
}

class StoryStatus extends $pb.ProtobufEnum {
  static const StoryStatus STORY_STATUS_UNSPECIFIED =
      StoryStatus._(0, _omitEnumNames ? '' : 'STORY_STATUS_UNSPECIFIED');

  /// Context exists but the outcome is not known yet (amber).
  static const StoryStatus STORY_STATUS_DEVELOPING =
      StoryStatus._(1, _omitEnumNames ? '' : 'STORY_STATUS_DEVELOPING');

  /// A published AFTER node (reason LATER_UPDATE or unset) says how it ended (teal). Community-rated, not checked by the platform: clients label it
  /// "Outcome added", never as a verification.
  static const StoryStatus STORY_STATUS_VERIFIED =
      StoryStatus._(2, _omitEnumNames ? '' : 'STORY_STATUS_VERIFIED');

  /// A published node was frozen by reports.
  static const StoryStatus STORY_STATUS_DISPUTED =
      StoryStatus._(3, _omitEnumNames ? '' : 'STORY_STATUS_DISPUTED');

  /// Set by operators only: the story is about a scam, fake promotion or phishing link (red). Such a story is always
  /// misleading, carries the pill even before a node is published, and clients confirm before opening an outside link in
  /// a post that carries it. Votes and reports never move a story out of it.
  static const StoryStatus STORY_STATUS_SCAM_WARNING =
      StoryStatus._(4, _omitEnumNames ? '' : 'STORY_STATUS_SCAM_WARNING');

  static const $core.List<StoryStatus> values = <StoryStatus>[
    STORY_STATUS_UNSPECIFIED,
    STORY_STATUS_DEVELOPING,
    STORY_STATUS_VERIFIED,
    STORY_STATUS_DISPUTED,
    STORY_STATUS_SCAM_WARNING,
  ];

  static final $core.List<StoryStatus?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 4);
  static StoryStatus? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const StoryStatus._(super.value, super.name);
}

/// Where a node sits around the anchor post. The anchor itself ("THIS CLIP" / "THIS POST") is drawn by the client.
class StoryPhase extends $pb.ProtobufEnum {
  static const StoryPhase STORY_PHASE_UNSPECIFIED =
      StoryPhase._(0, _omitEnumNames ? '' : 'STORY_PHASE_UNSPECIFIED');
  static const StoryPhase STORY_PHASE_BEFORE =
      StoryPhase._(1, _omitEnumNames ? '' : 'STORY_PHASE_BEFORE');
  static const StoryPhase STORY_PHASE_AFTER =
      StoryPhase._(2, _omitEnumNames ? '' : 'STORY_PHASE_AFTER');

  static const $core.List<StoryPhase> values = <StoryPhase>[
    STORY_PHASE_UNSPECIFIED,
    STORY_PHASE_BEFORE,
    STORY_PHASE_AFTER,
  ];

  static final $core.List<StoryPhase?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static StoryPhase? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const StoryPhase._(super.value, super.name);
}

class StoryNodeStatus extends $pb.ProtobufEnum {
  static const StoryNodeStatus STORY_NODE_STATUS_UNSPECIFIED =
      StoryNodeStatus._(
          0, _omitEnumNames ? '' : 'STORY_NODE_STATUS_UNSPECIFIED');
  static const StoryNodeStatus STORY_NODE_STATUS_PENDING =
      StoryNodeStatus._(1, _omitEnumNames ? '' : 'STORY_NODE_STATUS_PENDING');
  static const StoryNodeStatus STORY_NODE_STATUS_PUBLISHED =
      StoryNodeStatus._(2, _omitEnumNames ? '' : 'STORY_NODE_STATUS_PUBLISHED');
  static const StoryNodeStatus STORY_NODE_STATUS_REJECTED =
      StoryNodeStatus._(3, _omitEnumNames ? '' : 'STORY_NODE_STATUS_REJECTED');

  /// FLAGGED_FOR_REVIEW: the velocity circuit breaker held the node (15 or more helpful votes, or its whole quorum, within
  /// 2 minutes while it was PENDING). Votes still count; after an hour the usual rules settle it. It is listed with the
  /// pending nodes.
  static const StoryNodeStatus STORY_NODE_STATUS_FLAGGED_FOR_REVIEW =
      StoryNodeStatus._(
          4, _omitEnumNames ? '' : 'STORY_NODE_STATUS_FLAGGED_FOR_REVIEW');

  static const $core.List<StoryNodeStatus> values = <StoryNodeStatus>[
    STORY_NODE_STATUS_UNSPECIFIED,
    STORY_NODE_STATUS_PENDING,
    STORY_NODE_STATUS_PUBLISHED,
    STORY_NODE_STATUS_REJECTED,
    STORY_NODE_STATUS_FLAGGED_FOR_REVIEW,
  ];

  static final $core.List<StoryNodeStatus?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 4);
  static StoryNodeStatus? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const StoryNodeStatus._(super.value, super.name);
}

class StoryVote extends $pb.ProtobufEnum {
  static const StoryVote STORY_VOTE_UNSPECIFIED =
      StoryVote._(0, _omitEnumNames ? '' : 'STORY_VOTE_UNSPECIFIED');
  static const StoryVote STORY_VOTE_HELPFUL =
      StoryVote._(1, _omitEnumNames ? '' : 'STORY_VOTE_HELPFUL');
  static const StoryVote STORY_VOTE_UNHELPFUL =
      StoryVote._(2, _omitEnumNames ? '' : 'STORY_VOTE_UNHELPFUL');
  static const StoryVote STORY_VOTE_NO_CONTEXT_NEEDED =
      StoryVote._(3, _omitEnumNames ? '' : 'STORY_VOTE_NO_CONTEXT_NEEDED');

  static const $core.List<StoryVote> values = <StoryVote>[
    STORY_VOTE_UNSPECIFIED,
    STORY_VOTE_HELPFUL,
    STORY_VOTE_UNHELPFUL,
    STORY_VOTE_NO_CONTEXT_NEEDED,
  ];

  static final $core.List<StoryVote?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static StoryVote? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const StoryVote._(super.value, super.name);
}

const $core.bool _omitEnumNames =
    $core.bool.fromEnvironment('protobuf.omit_enum_names');
