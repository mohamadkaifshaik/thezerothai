// This is a generated file - do not edit.
//
// Generated from dzeroth/rankings/v1/rankings.proto.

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
import 'rankings.pbenum.dart';

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

export 'rankings.pbenum.dart';

class ScoreBreakdown extends $pb.GeneratedMessage {
  factory ScoreBreakdown({
    $fixnum.Int64? plansPoints,
    $fixnum.Int64? videosPoints,
    $fixnum.Int64? articlesPoints,
    $fixnum.Int64? postsPoints,
    $fixnum.Int64? totalPoints,
    $fixnum.Int64? plansCount,
    $fixnum.Int64? videosCount,
    $fixnum.Int64? articlesCount,
    $fixnum.Int64? postsCount,
  }) {
    final result = ScoreBreakdown._();
    if (plansPoints != null) result.plansPoints = plansPoints;
    if (videosPoints != null) result.videosPoints = videosPoints;
    if (articlesPoints != null) result.articlesPoints = articlesPoints;
    if (postsPoints != null) result.postsPoints = postsPoints;
    if (totalPoints != null) result.totalPoints = totalPoints;
    if (plansCount != null) result.plansCount = plansCount;
    if (videosCount != null) result.videosCount = videosCount;
    if (articlesCount != null) result.articlesCount = articlesCount;
    if (postsCount != null) result.postsCount = postsCount;
    return result;
  }

  ScoreBreakdown._();

  factory ScoreBreakdown.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ScoreBreakdown()..mergeFromBuffer(data, registry);
  factory ScoreBreakdown.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ScoreBreakdown()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ScoreBreakdown',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.rankings.v1'),
      createEmptyInstance: ScoreBreakdown.$_createMessage)
    ..aInt64(1, _omitFieldNames ? '' : 'plansPoints')
    ..aInt64(2, _omitFieldNames ? '' : 'videosPoints')
    ..aInt64(3, _omitFieldNames ? '' : 'articlesPoints')
    ..aInt64(4, _omitFieldNames ? '' : 'postsPoints')
    ..aInt64(5, _omitFieldNames ? '' : 'totalPoints')
    ..aInt64(6, _omitFieldNames ? '' : 'plansCount')
    ..aInt64(7, _omitFieldNames ? '' : 'videosCount')
    ..aInt64(8, _omitFieldNames ? '' : 'articlesCount')
    ..aInt64(9, _omitFieldNames ? '' : 'postsCount')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ScoreBreakdown clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ScoreBreakdown copyWith(void Function(ScoreBreakdown) updates) =>
      super.copyWith((message) => updates(message as ScoreBreakdown))
          as ScoreBreakdown;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ScoreBreakdown() / ScoreBreakdown.new instead')
  static ScoreBreakdown create() => ScoreBreakdown._();
  static $pb.GeneratedMessage $_createMessage() => ScoreBreakdown._();
  @$core.override
  ScoreBreakdown createEmptyInstance() => ScoreBreakdown._();
  @$core.pragma('dart2js:noInline')
  static ScoreBreakdown getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ScoreBreakdown>(
          ScoreBreakdown.$_createMessage);
  static ScoreBreakdown? _defaultInstance;

  @$pb.TagNumber(1)
  $fixnum.Int64 get plansPoints => $_getI64(0);
  @$pb.TagNumber(1)
  set plansPoints($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPlansPoints() => $_has(0);
  @$pb.TagNumber(1)
  void clearPlansPoints() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get videosPoints => $_getI64(1);
  @$pb.TagNumber(2)
  set videosPoints($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasVideosPoints() => $_has(1);
  @$pb.TagNumber(2)
  void clearVideosPoints() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get articlesPoints => $_getI64(2);
  @$pb.TagNumber(3)
  set articlesPoints($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasArticlesPoints() => $_has(2);
  @$pb.TagNumber(3)
  void clearArticlesPoints() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get postsPoints => $_getI64(3);
  @$pb.TagNumber(4)
  set postsPoints($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasPostsPoints() => $_has(3);
  @$pb.TagNumber(4)
  void clearPostsPoints() => $_clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get totalPoints => $_getI64(4);
  @$pb.TagNumber(5)
  set totalPoints($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasTotalPoints() => $_has(4);
  @$pb.TagNumber(5)
  void clearTotalPoints() => $_clearField(5);

  /// What earned the points: check-ins for plans, and for the rest the people's likes, comments, saves, shares, watches and
  /// reads that scored. 0 with points means it is not known: some were earned before this was counted.
  @$pb.TagNumber(6)
  $fixnum.Int64 get plansCount => $_getI64(5);
  @$pb.TagNumber(6)
  set plansCount($fixnum.Int64 value) => $_setInt64(5, value);
  @$pb.TagNumber(6)
  $core.bool hasPlansCount() => $_has(5);
  @$pb.TagNumber(6)
  void clearPlansCount() => $_clearField(6);

  @$pb.TagNumber(7)
  $fixnum.Int64 get videosCount => $_getI64(6);
  @$pb.TagNumber(7)
  set videosCount($fixnum.Int64 value) => $_setInt64(6, value);
  @$pb.TagNumber(7)
  $core.bool hasVideosCount() => $_has(6);
  @$pb.TagNumber(7)
  void clearVideosCount() => $_clearField(7);

  @$pb.TagNumber(8)
  $fixnum.Int64 get articlesCount => $_getI64(7);
  @$pb.TagNumber(8)
  set articlesCount($fixnum.Int64 value) => $_setInt64(7, value);
  @$pb.TagNumber(8)
  $core.bool hasArticlesCount() => $_has(7);
  @$pb.TagNumber(8)
  void clearArticlesCount() => $_clearField(8);

  @$pb.TagNumber(9)
  $fixnum.Int64 get postsCount => $_getI64(8);
  @$pb.TagNumber(9)
  set postsCount($fixnum.Int64 value) => $_setInt64(8, value);
  @$pb.TagNumber(9)
  $core.bool hasPostsCount() => $_has(8);
  @$pb.TagNumber(9)
  void clearPostsCount() => $_clearField(9);
}

class ActivePlanPreview extends $pb.GeneratedMessage {
  factory ActivePlanPreview({
    $core.String? beaconId,
    $core.String? title,
    $core.String? venue,
    $0.Timestamp? startAt,
  }) {
    final result = ActivePlanPreview._();
    if (beaconId != null) result.beaconId = beaconId;
    if (title != null) result.title = title;
    if (venue != null) result.venue = venue;
    if (startAt != null) result.startAt = startAt;
    return result;
  }

  ActivePlanPreview._();

  factory ActivePlanPreview.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ActivePlanPreview()..mergeFromBuffer(data, registry);
  factory ActivePlanPreview.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ActivePlanPreview()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ActivePlanPreview',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.rankings.v1'),
      createEmptyInstance: ActivePlanPreview.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'beaconId')
    ..aOS(2, _omitFieldNames ? '' : 'title')
    ..aOS(3, _omitFieldNames ? '' : 'venue')
    ..aOM<$0.Timestamp>(4, _omitFieldNames ? '' : 'startAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ActivePlanPreview clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ActivePlanPreview copyWith(void Function(ActivePlanPreview) updates) =>
      super.copyWith((message) => updates(message as ActivePlanPreview))
          as ActivePlanPreview;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ActivePlanPreview() / ActivePlanPreview.new instead')
  static ActivePlanPreview create() => ActivePlanPreview._();
  static $pb.GeneratedMessage $_createMessage() => ActivePlanPreview._();
  @$core.override
  ActivePlanPreview createEmptyInstance() => ActivePlanPreview._();
  @$core.pragma('dart2js:noInline')
  static ActivePlanPreview getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ActivePlanPreview>(
          ActivePlanPreview.$_createMessage);
  static ActivePlanPreview? _defaultInstance;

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
  $core.String get venue => $_getSZ(2);
  @$pb.TagNumber(3)
  set venue($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasVenue() => $_has(2);
  @$pb.TagNumber(3)
  void clearVenue() => $_clearField(3);

  @$pb.TagNumber(4)
  $0.Timestamp get startAt => $_getN(3);
  @$pb.TagNumber(4)
  set startAt($0.Timestamp value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasStartAt() => $_has(3);
  @$pb.TagNumber(4)
  void clearStartAt() => $_clearField(4);
  @$pb.TagNumber(4)
  $0.Timestamp ensureStartAt() => $_ensure(3);
}

class LeaderboardEntry extends $pb.GeneratedMessage {
  factory LeaderboardEntry({
    $core.int? rank,
    $core.int? previousRank,
    $1.AuthorSnapshot? user,
    $core.String? primaryStrength,
    $fixnum.Int64? totalPoints,
    ScoreBreakdown? breakdown,
    ActivePlanPreview? activePlan,
  }) {
    final result = LeaderboardEntry._();
    if (rank != null) result.rank = rank;
    if (previousRank != null) result.previousRank = previousRank;
    if (user != null) result.user = user;
    if (primaryStrength != null) result.primaryStrength = primaryStrength;
    if (totalPoints != null) result.totalPoints = totalPoints;
    if (breakdown != null) result.breakdown = breakdown;
    if (activePlan != null) result.activePlan = activePlan;
    return result;
  }

  LeaderboardEntry._();

  factory LeaderboardEntry.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      LeaderboardEntry()..mergeFromBuffer(data, registry);
  factory LeaderboardEntry.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      LeaderboardEntry()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'LeaderboardEntry',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.rankings.v1'),
      createEmptyInstance: LeaderboardEntry.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'rank')
    ..aI(2, _omitFieldNames ? '' : 'previousRank')
    ..aOM<$1.AuthorSnapshot>(3, _omitFieldNames ? '' : 'user',
        subBuilder: $1.AuthorSnapshot.$_createMessage)
    ..aOS(4, _omitFieldNames ? '' : 'primaryStrength')
    ..aInt64(5, _omitFieldNames ? '' : 'totalPoints')
    ..aOM<ScoreBreakdown>(6, _omitFieldNames ? '' : 'breakdown',
        subBuilder: ScoreBreakdown.$_createMessage)
    ..aOM<ActivePlanPreview>(7, _omitFieldNames ? '' : 'activePlan',
        subBuilder: ActivePlanPreview.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  LeaderboardEntry clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  LeaderboardEntry copyWith(void Function(LeaderboardEntry) updates) =>
      super.copyWith((message) => updates(message as LeaderboardEntry))
          as LeaderboardEntry;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use LeaderboardEntry() / LeaderboardEntry.new instead')
  static LeaderboardEntry create() => LeaderboardEntry._();
  static $pb.GeneratedMessage $_createMessage() => LeaderboardEntry._();
  @$core.override
  LeaderboardEntry createEmptyInstance() => LeaderboardEntry._();
  @$core.pragma('dart2js:noInline')
  static LeaderboardEntry getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<LeaderboardEntry>(
          LeaderboardEntry.$_createMessage);
  static LeaderboardEntry? _defaultInstance;

  /// 1..10, competition ranking: creators tied on points share a rank (1, 2, 2, 4), so a board can hold more than 10
  /// entries when several tie for 10th (at most 15).
  @$pb.TagNumber(1)
  $core.int get rank => $_getIZ(0);
  @$pb.TagNumber(1)
  set rank($core.int value) => $_setSignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRank() => $_has(0);
  @$pb.TagNumber(1)
  void clearRank() => $_clearField(1);

  /// Previous snapshot rank (0 when newly entered or unchanged baseline).
  @$pb.TagNumber(2)
  $core.int get previousRank => $_getIZ(1);
  @$pb.TagNumber(2)
  set previousRank($core.int value) => $_setSignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPreviousRank() => $_has(1);
  @$pb.TagNumber(2)
  void clearPreviousRank() => $_clearField(2);

  @$pb.TagNumber(3)
  $1.AuthorSnapshot get user => $_getN(2);
  @$pb.TagNumber(3)
  set user($1.AuthorSnapshot value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasUser() => $_has(2);
  @$pb.TagNumber(3)
  void clearUser() => $_clearField(3);
  @$pb.TagNumber(3)
  $1.AuthorSnapshot ensureUser() => $_ensure(2);

  /// Dominant scoring pillar label, e.g. "Plan Host", "Video Creator", "Microblogger", "Post Creator".
  @$pb.TagNumber(4)
  $core.String get primaryStrength => $_getSZ(3);
  @$pb.TagNumber(4)
  set primaryStrength($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasPrimaryStrength() => $_has(3);
  @$pb.TagNumber(4)
  void clearPrimaryStrength() => $_clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get totalPoints => $_getI64(4);
  @$pb.TagNumber(5)
  set totalPoints($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasTotalPoints() => $_has(4);
  @$pb.TagNumber(5)
  void clearTotalPoints() => $_clearField(5);

  @$pb.TagNumber(6)
  ScoreBreakdown get breakdown => $_getN(5);
  @$pb.TagNumber(6)
  set breakdown(ScoreBreakdown value) => $_setField(6, value);
  @$pb.TagNumber(6)
  $core.bool hasBreakdown() => $_has(5);
  @$pb.TagNumber(6)
  void clearBreakdown() => $_clearField(6);
  @$pb.TagNumber(6)
  ScoreBreakdown ensureBreakdown() => $_ensure(5);

  /// Present when the creator currently hosts an open public plan.
  @$pb.TagNumber(7)
  ActivePlanPreview get activePlan => $_getN(6);
  @$pb.TagNumber(7)
  set activePlan(ActivePlanPreview value) => $_setField(7, value);
  @$pb.TagNumber(7)
  $core.bool hasActivePlan() => $_has(6);
  @$pb.TagNumber(7)
  void clearActivePlan() => $_clearField(7);
  @$pb.TagNumber(7)
  ActivePlanPreview ensureActivePlan() => $_ensure(6);
}

class ViewerRank extends $pb.GeneratedMessage {
  factory ViewerRank({
    $core.bool? optedIn,
    $core.int? rank,
    $fixnum.Int64? totalPoints,
    $fixnum.Int64? pointsToTop10,
    $core.String? geoCode,
    $core.String? regionLabel,
    $core.String? suggestedCityId,
    $core.String? suggestedCityName,
    $0.Timestamp? geoCooldownUntil,
    ScoreBreakdown? breakdown,
    $0.Timestamp? graceUntil,
    $fixnum.Int64? pointsToNext,
    $core.int? nextRank,
  }) {
    final result = ViewerRank._();
    if (optedIn != null) result.optedIn = optedIn;
    if (rank != null) result.rank = rank;
    if (totalPoints != null) result.totalPoints = totalPoints;
    if (pointsToTop10 != null) result.pointsToTop10 = pointsToTop10;
    if (geoCode != null) result.geoCode = geoCode;
    if (regionLabel != null) result.regionLabel = regionLabel;
    if (suggestedCityId != null) result.suggestedCityId = suggestedCityId;
    if (suggestedCityName != null) result.suggestedCityName = suggestedCityName;
    if (geoCooldownUntil != null) result.geoCooldownUntil = geoCooldownUntil;
    if (breakdown != null) result.breakdown = breakdown;
    if (graceUntil != null) result.graceUntil = graceUntil;
    if (pointsToNext != null) result.pointsToNext = pointsToNext;
    if (nextRank != null) result.nextRank = nextRank;
    return result;
  }

  ViewerRank._();

  factory ViewerRank.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ViewerRank()..mergeFromBuffer(data, registry);
  factory ViewerRank.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ViewerRank()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ViewerRank',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.rankings.v1'),
      createEmptyInstance: ViewerRank.$_createMessage)
    ..aOB(1, _omitFieldNames ? '' : 'optedIn')
    ..aI(2, _omitFieldNames ? '' : 'rank')
    ..aInt64(3, _omitFieldNames ? '' : 'totalPoints')
    ..aInt64(4, _omitFieldNames ? '' : 'pointsToTop10',
        protoName: 'points_to_top_10')
    ..aOS(5, _omitFieldNames ? '' : 'geoCode')
    ..aOS(6, _omitFieldNames ? '' : 'regionLabel')
    ..aOS(7, _omitFieldNames ? '' : 'suggestedCityId')
    ..aOS(8, _omitFieldNames ? '' : 'suggestedCityName')
    ..aOM<$0.Timestamp>(9, _omitFieldNames ? '' : 'geoCooldownUntil',
        subBuilder: $0.Timestamp.$_createMessage)
    ..aOM<ScoreBreakdown>(10, _omitFieldNames ? '' : 'breakdown',
        subBuilder: ScoreBreakdown.$_createMessage)
    ..aOM<$0.Timestamp>(11, _omitFieldNames ? '' : 'graceUntil',
        subBuilder: $0.Timestamp.$_createMessage)
    ..aInt64(12, _omitFieldNames ? '' : 'pointsToNext')
    ..aI(13, _omitFieldNames ? '' : 'nextRank')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ViewerRank clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ViewerRank copyWith(void Function(ViewerRank) updates) =>
      super.copyWith((message) => updates(message as ViewerRank)) as ViewerRank;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ViewerRank() / ViewerRank.new instead')
  static ViewerRank create() => ViewerRank._();
  static $pb.GeneratedMessage $_createMessage() => ViewerRank._();
  @$core.override
  ViewerRank createEmptyInstance() => ViewerRank._();
  @$core.pragma('dart2js:noInline')
  static ViewerRank getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ViewerRank>(ViewerRank.$_createMessage);
  static ViewerRank? _defaultInstance;

  @$pb.TagNumber(1)
  $core.bool get optedIn => $_getBF(0);
  @$pb.TagNumber(1)
  set optedIn($core.bool value) => $_setBool(0, value);
  @$pb.TagNumber(1)
  $core.bool hasOptedIn() => $_has(0);
  @$pb.TagNumber(1)
  void clearOptedIn() => $_clearField(1);

  /// 0 when unranked or not opted in.
  @$pb.TagNumber(2)
  $core.int get rank => $_getIZ(1);
  @$pb.TagNumber(2)
  set rank($core.int value) => $_setSignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasRank() => $_has(1);
  @$pb.TagNumber(2)
  void clearRank() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get totalPoints => $_getI64(2);
  @$pb.TagNumber(3)
  set totalPoints($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasTotalPoints() => $_has(2);
  @$pb.TagNumber(3)
  void clearTotalPoints() => $_clearField(3);

  /// 0 when already in the Top 10 or not opted in.
  @$pb.TagNumber(4)
  $fixnum.Int64 get pointsToTop10 => $_getI64(3);
  @$pb.TagNumber(4)
  set pointsToTop10($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasPointsToTop10() => $_has(3);
  @$pb.TagNumber(4)
  void clearPointsToTop10() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get geoCode => $_getSZ(4);
  @$pb.TagNumber(5)
  set geoCode($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasGeoCode() => $_has(4);
  @$pb.TagNumber(5)
  void clearGeoCode() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.String get regionLabel => $_getSZ(5);
  @$pb.TagNumber(6)
  set regionLabel($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasRegionLabel() => $_has(5);
  @$pb.TagNumber(6)
  void clearRegionLabel() => $_clearField(6);

  /// Always empty: rankings does not suggest a city from the saved area. Kept for wire compatibility.
  @$pb.TagNumber(7)
  $core.String get suggestedCityId => $_getSZ(6);
  @$pb.TagNumber(7)
  set suggestedCityId($core.String value) => $_setString(6, value);
  @$pb.TagNumber(7)
  $core.bool hasSuggestedCityId() => $_has(6);
  @$pb.TagNumber(7)
  void clearSuggestedCityId() => $_clearField(7);

  @$pb.TagNumber(8)
  $core.String get suggestedCityName => $_getSZ(7);
  @$pb.TagNumber(8)
  set suggestedCityName($core.String value) => $_setString(7, value);
  @$pb.TagNumber(8)
  $core.bool hasSuggestedCityName() => $_has(7);
  @$pb.TagNumber(8)
  void clearSuggestedCityName() => $_clearField(8);

  /// Non-null when a region change cooldown is active.
  @$pb.TagNumber(9)
  $0.Timestamp get geoCooldownUntil => $_getN(8);
  @$pb.TagNumber(9)
  set geoCooldownUntil($0.Timestamp value) => $_setField(9, value);
  @$pb.TagNumber(9)
  $core.bool hasGeoCooldownUntil() => $_has(8);
  @$pb.TagNumber(9)
  void clearGeoCooldownUntil() => $_clearField(9);
  @$pb.TagNumber(9)
  $0.Timestamp ensureGeoCooldownUntil() => $_ensure(8);

  @$pb.TagNumber(10)
  ScoreBreakdown get breakdown => $_getN(9);
  @$pb.TagNumber(10)
  set breakdown(ScoreBreakdown value) => $_setField(10, value);
  @$pb.TagNumber(10)
  $core.bool hasBreakdown() => $_has(9);
  @$pb.TagNumber(10)
  void clearBreakdown() => $_clearField(10);
  @$pb.TagNumber(10)
  ScoreBreakdown ensureBreakdown() => $_ensure(9);

  /// Non-null while the one free city correction after a change is still available (24 hours).
  @$pb.TagNumber(11)
  $0.Timestamp get graceUntil => $_getN(10);
  @$pb.TagNumber(11)
  set graceUntil($0.Timestamp value) => $_setField(11, value);
  @$pb.TagNumber(11)
  $core.bool hasGraceUntil() => $_has(10);
  @$pb.TagNumber(11)
  void clearGraceUntil() => $_clearField(11);
  @$pb.TagNumber(11)
  $0.Timestamp ensureGraceUntil() => $_ensure(10);

  /// Points that reach next_rank, the place above on this board (shared when it is a tie). Both 0 at the top and without a rank.
  @$pb.TagNumber(12)
  $fixnum.Int64 get pointsToNext => $_getI64(11);
  @$pb.TagNumber(12)
  set pointsToNext($fixnum.Int64 value) => $_setInt64(11, value);
  @$pb.TagNumber(12)
  $core.bool hasPointsToNext() => $_has(11);
  @$pb.TagNumber(12)
  void clearPointsToNext() => $_clearField(12);

  @$pb.TagNumber(13)
  $core.int get nextRank => $_getIZ(12);
  @$pb.TagNumber(13)
  set nextRank($core.int value) => $_setSignedInt32(12, value);
  @$pb.TagNumber(13)
  $core.bool hasNextRank() => $_has(12);
  @$pb.TagNumber(13)
  void clearNextRank() => $_clearField(13);
}

class GetLeaderboardRequest extends $pb.GeneratedMessage {
  factory GetLeaderboardRequest({
    RankingScope? scope,
    $core.String? geoCode,
    RankingWindow? window,
    RankingCategory? category,
  }) {
    final result = GetLeaderboardRequest._();
    if (scope != null) result.scope = scope;
    if (geoCode != null) result.geoCode = geoCode;
    if (window != null) result.window = window;
    if (category != null) result.category = category;
    return result;
  }

  GetLeaderboardRequest._();

  factory GetLeaderboardRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetLeaderboardRequest()..mergeFromBuffer(data, registry);
  factory GetLeaderboardRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetLeaderboardRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetLeaderboardRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.rankings.v1'),
      createEmptyInstance: GetLeaderboardRequest.$_createMessage)
    ..aE<RankingScope>(1, _omitFieldNames ? '' : 'scope',
        enumValues: RankingScope.values)
    ..aOS(2, _omitFieldNames ? '' : 'geoCode')
    ..aE<RankingWindow>(3, _omitFieldNames ? '' : 'window',
        enumValues: RankingWindow.values)
    ..aE<RankingCategory>(4, _omitFieldNames ? '' : 'category',
        enumValues: RankingCategory.values)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetLeaderboardRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetLeaderboardRequest copyWith(
          void Function(GetLeaderboardRequest) updates) =>
      super.copyWith((message) => updates(message as GetLeaderboardRequest))
          as GetLeaderboardRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GetLeaderboardRequest() / GetLeaderboardRequest.new instead')
  static GetLeaderboardRequest create() => GetLeaderboardRequest._();
  static $pb.GeneratedMessage $_createMessage() => GetLeaderboardRequest._();
  @$core.override
  GetLeaderboardRequest createEmptyInstance() => GetLeaderboardRequest._();
  @$core.pragma('dart2js:noInline')
  static GetLeaderboardRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetLeaderboardRequest>(
          GetLeaderboardRequest.$_createMessage);
  static GetLeaderboardRequest? _defaultInstance;

  @$pb.TagNumber(1)
  RankingScope get scope => $_getN(0);
  @$pb.TagNumber(1)
  set scope(RankingScope value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasScope() => $_has(0);
  @$pb.TagNumber(1)
  void clearScope() => $_clearField(1);

  /// Optional standardized geo code (e.g. "in.hyd", "IN-TG", "IN"). Empty defaults to caller's region or "IN".
  @$pb.TagNumber(2)
  $core.String get geoCode => $_getSZ(1);
  @$pb.TagNumber(2)
  set geoCode($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasGeoCode() => $_has(1);
  @$pb.TagNumber(2)
  void clearGeoCode() => $_clearField(2);

  @$pb.TagNumber(3)
  RankingWindow get window => $_getN(2);
  @$pb.TagNumber(3)
  set window(RankingWindow value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasWindow() => $_has(2);
  @$pb.TagNumber(3)
  void clearWindow() => $_clearField(3);

  @$pb.TagNumber(4)
  RankingCategory get category => $_getN(3);
  @$pb.TagNumber(4)
  set category(RankingCategory value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasCategory() => $_has(3);
  @$pb.TagNumber(4)
  void clearCategory() => $_clearField(4);
}

class GetLeaderboardResponse extends $pb.GeneratedMessage {
  factory GetLeaderboardResponse({
    RankingScope? scope,
    $core.String? geoCode,
    $core.String? regionLabel,
    RankingWindow? window,
    RankingCategory? category,
    $core.Iterable<LeaderboardEntry>? entries,
    ViewerRank? viewerRank,
    $0.Timestamp? updatedAt,
    $0.Timestamp? nextRefreshAt,
    $core.int? scoredCreators,
    $core.int? minCreators,
    $core.String? snapshotId,
    $0.Timestamp? computedAt,
    $core.int? scorePolicyVersion,
    $core.bool? isStale,
  }) {
    final result = GetLeaderboardResponse._();
    if (scope != null) result.scope = scope;
    if (geoCode != null) result.geoCode = geoCode;
    if (regionLabel != null) result.regionLabel = regionLabel;
    if (window != null) result.window = window;
    if (category != null) result.category = category;
    if (entries != null) result.entries.addAll(entries);
    if (viewerRank != null) result.viewerRank = viewerRank;
    if (updatedAt != null) result.updatedAt = updatedAt;
    if (nextRefreshAt != null) result.nextRefreshAt = nextRefreshAt;
    if (scoredCreators != null) result.scoredCreators = scoredCreators;
    if (minCreators != null) result.minCreators = minCreators;
    if (snapshotId != null) result.snapshotId = snapshotId;
    if (computedAt != null) result.computedAt = computedAt;
    if (scorePolicyVersion != null)
      result.scorePolicyVersion = scorePolicyVersion;
    if (isStale != null) result.isStale = isStale;
    return result;
  }

  GetLeaderboardResponse._();

  factory GetLeaderboardResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetLeaderboardResponse()..mergeFromBuffer(data, registry);
  factory GetLeaderboardResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetLeaderboardResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetLeaderboardResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.rankings.v1'),
      createEmptyInstance: GetLeaderboardResponse.$_createMessage)
    ..aE<RankingScope>(1, _omitFieldNames ? '' : 'scope',
        enumValues: RankingScope.values)
    ..aOS(2, _omitFieldNames ? '' : 'geoCode')
    ..aOS(3, _omitFieldNames ? '' : 'regionLabel')
    ..aE<RankingWindow>(4, _omitFieldNames ? '' : 'window',
        enumValues: RankingWindow.values)
    ..aE<RankingCategory>(5, _omitFieldNames ? '' : 'category',
        enumValues: RankingCategory.values)
    ..pPM<LeaderboardEntry>(6, _omitFieldNames ? '' : 'entries',
        subBuilder: LeaderboardEntry.$_createMessage)
    ..aOM<ViewerRank>(7, _omitFieldNames ? '' : 'viewerRank',
        subBuilder: ViewerRank.$_createMessage)
    ..aOM<$0.Timestamp>(8, _omitFieldNames ? '' : 'updatedAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..aOM<$0.Timestamp>(9, _omitFieldNames ? '' : 'nextRefreshAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..aI(10, _omitFieldNames ? '' : 'scoredCreators')
    ..aI(11, _omitFieldNames ? '' : 'minCreators')
    ..aOS(12, _omitFieldNames ? '' : 'snapshotId')
    ..aOM<$0.Timestamp>(13, _omitFieldNames ? '' : 'computedAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..aI(14, _omitFieldNames ? '' : 'scorePolicyVersion')
    ..aOB(15, _omitFieldNames ? '' : 'isStale')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetLeaderboardResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetLeaderboardResponse copyWith(
          void Function(GetLeaderboardResponse) updates) =>
      super.copyWith((message) => updates(message as GetLeaderboardResponse))
          as GetLeaderboardResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GetLeaderboardResponse() / GetLeaderboardResponse.new instead')
  static GetLeaderboardResponse create() => GetLeaderboardResponse._();
  static $pb.GeneratedMessage $_createMessage() => GetLeaderboardResponse._();
  @$core.override
  GetLeaderboardResponse createEmptyInstance() => GetLeaderboardResponse._();
  @$core.pragma('dart2js:noInline')
  static GetLeaderboardResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetLeaderboardResponse>(
          GetLeaderboardResponse.$_createMessage);
  static GetLeaderboardResponse? _defaultInstance;

  @$pb.TagNumber(1)
  RankingScope get scope => $_getN(0);
  @$pb.TagNumber(1)
  set scope(RankingScope value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasScope() => $_has(0);
  @$pb.TagNumber(1)
  void clearScope() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get geoCode => $_getSZ(1);
  @$pb.TagNumber(2)
  set geoCode($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasGeoCode() => $_has(1);
  @$pb.TagNumber(2)
  void clearGeoCode() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get regionLabel => $_getSZ(2);
  @$pb.TagNumber(3)
  set regionLabel($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasRegionLabel() => $_has(2);
  @$pb.TagNumber(3)
  void clearRegionLabel() => $_clearField(3);

  @$pb.TagNumber(4)
  RankingWindow get window => $_getN(3);
  @$pb.TagNumber(4)
  set window(RankingWindow value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasWindow() => $_has(3);
  @$pb.TagNumber(4)
  void clearWindow() => $_clearField(4);

  @$pb.TagNumber(5)
  RankingCategory get category => $_getN(4);
  @$pb.TagNumber(5)
  set category(RankingCategory value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasCategory() => $_has(4);
  @$pb.TagNumber(5)
  void clearCategory() => $_clearField(5);

  @$pb.TagNumber(6)
  $pb.PbList<LeaderboardEntry> get entries => $_getList(5);

  @$pb.TagNumber(7)
  ViewerRank get viewerRank => $_getN(6);
  @$pb.TagNumber(7)
  set viewerRank(ViewerRank value) => $_setField(7, value);
  @$pb.TagNumber(7)
  $core.bool hasViewerRank() => $_has(6);
  @$pb.TagNumber(7)
  void clearViewerRank() => $_clearField(7);
  @$pb.TagNumber(7)
  ViewerRank ensureViewerRank() => $_ensure(6);

  @$pb.TagNumber(8)
  $0.Timestamp get updatedAt => $_getN(7);
  @$pb.TagNumber(8)
  set updatedAt($0.Timestamp value) => $_setField(8, value);
  @$pb.TagNumber(8)
  $core.bool hasUpdatedAt() => $_has(7);
  @$pb.TagNumber(8)
  void clearUpdatedAt() => $_clearField(8);
  @$pb.TagNumber(8)
  $0.Timestamp ensureUpdatedAt() => $_ensure(7);

  /// When the boards are next recomputed (daily, shortly after 02:30 IST). Clients may cache the board until then.
  @$pb.TagNumber(9)
  $0.Timestamp get nextRefreshAt => $_getN(8);
  @$pb.TagNumber(9)
  set nextRefreshAt($0.Timestamp value) => $_setField(9, value);
  @$pb.TagNumber(9)
  $core.bool hasNextRefreshAt() => $_has(8);
  @$pb.TagNumber(9)
  void clearNextRefreshAt() => $_clearField(9);
  @$pb.TagNumber(9)
  $0.Timestamp ensureNextRefreshAt() => $_ensure(8);

  /// How many opted-in creators of the region have points on this board from 10 or more people, and how many it needs before it is
  /// shown. entries is empty while scored_creators < min_creators.
  @$pb.TagNumber(10)
  $core.int get scoredCreators => $_getIZ(9);
  @$pb.TagNumber(10)
  set scoredCreators($core.int value) => $_setSignedInt32(9, value);
  @$pb.TagNumber(10)
  $core.bool hasScoredCreators() => $_has(9);
  @$pb.TagNumber(10)
  void clearScoredCreators() => $_clearField(10);

  @$pb.TagNumber(11)
  $core.int get minCreators => $_getIZ(10);
  @$pb.TagNumber(11)
  set minCreators($core.int value) => $_setSignedInt32(10, value);
  @$pb.TagNumber(11)
  $core.bool hasMinCreators() => $_has(10);
  @$pb.TagNumber(11)
  void clearMinCreators() => $_clearField(11);

  @$pb.TagNumber(12)
  $core.String get snapshotId => $_getSZ(11);
  @$pb.TagNumber(12)
  set snapshotId($core.String value) => $_setString(11, value);
  @$pb.TagNumber(12)
  $core.bool hasSnapshotId() => $_has(11);
  @$pb.TagNumber(12)
  void clearSnapshotId() => $_clearField(12);

  @$pb.TagNumber(13)
  $0.Timestamp get computedAt => $_getN(12);
  @$pb.TagNumber(13)
  set computedAt($0.Timestamp value) => $_setField(13, value);
  @$pb.TagNumber(13)
  $core.bool hasComputedAt() => $_has(12);
  @$pb.TagNumber(13)
  void clearComputedAt() => $_clearField(13);
  @$pb.TagNumber(13)
  $0.Timestamp ensureComputedAt() => $_ensure(12);

  @$pb.TagNumber(14)
  $core.int get scorePolicyVersion => $_getIZ(13);
  @$pb.TagNumber(14)
  set scorePolicyVersion($core.int value) => $_setSignedInt32(13, value);
  @$pb.TagNumber(14)
  $core.bool hasScorePolicyVersion() => $_has(13);
  @$pb.TagNumber(14)
  void clearScorePolicyVersion() => $_clearField(14);

  @$pb.TagNumber(15)
  $core.bool get isStale => $_getBF(14);
  @$pb.TagNumber(15)
  set isStale($core.bool value) => $_setBool(14, value);
  @$pb.TagNumber(15)
  $core.bool hasIsStale() => $_has(14);
  @$pb.TagNumber(15)
  void clearIsStale() => $_clearField(15);
}

class GetCreatorBreakdownRequest extends $pb.GeneratedMessage {
  factory GetCreatorBreakdownRequest({
    $core.String? creatorUserId,
    RankingWindow? window,
  }) {
    final result = GetCreatorBreakdownRequest._();
    if (creatorUserId != null) result.creatorUserId = creatorUserId;
    if (window != null) result.window = window;
    return result;
  }

  GetCreatorBreakdownRequest._();

  factory GetCreatorBreakdownRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetCreatorBreakdownRequest()..mergeFromBuffer(data, registry);
  factory GetCreatorBreakdownRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetCreatorBreakdownRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetCreatorBreakdownRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.rankings.v1'),
      createEmptyInstance: GetCreatorBreakdownRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'creatorUserId')
    ..aE<RankingWindow>(2, _omitFieldNames ? '' : 'window',
        enumValues: RankingWindow.values)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetCreatorBreakdownRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetCreatorBreakdownRequest copyWith(
          void Function(GetCreatorBreakdownRequest) updates) =>
      super.copyWith(
              (message) => updates(message as GetCreatorBreakdownRequest))
          as GetCreatorBreakdownRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GetCreatorBreakdownRequest() / GetCreatorBreakdownRequest.new instead')
  static GetCreatorBreakdownRequest create() => GetCreatorBreakdownRequest._();
  static $pb.GeneratedMessage $_createMessage() =>
      GetCreatorBreakdownRequest._();
  @$core.override
  GetCreatorBreakdownRequest createEmptyInstance() =>
      GetCreatorBreakdownRequest._();
  @$core.pragma('dart2js:noInline')
  static GetCreatorBreakdownRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetCreatorBreakdownRequest>(
          GetCreatorBreakdownRequest.$_createMessage);
  static GetCreatorBreakdownRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get creatorUserId => $_getSZ(0);
  @$pb.TagNumber(1)
  set creatorUserId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasCreatorUserId() => $_has(0);
  @$pb.TagNumber(1)
  void clearCreatorUserId() => $_clearField(1);

  @$pb.TagNumber(2)
  RankingWindow get window => $_getN(1);
  @$pb.TagNumber(2)
  set window(RankingWindow value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasWindow() => $_has(1);
  @$pb.TagNumber(2)
  void clearWindow() => $_clearField(2);
}

class GetCreatorBreakdownResponse extends $pb.GeneratedMessage {
  factory GetCreatorBreakdownResponse({
    $1.AuthorSnapshot? user,
    $core.String? primaryStrength,
    ScoreBreakdown? breakdown,
    ActivePlanPreview? activePlan,
    $core.String? regionLabel,
    $core.int? rank,
    $core.Iterable<WeekPlace>? weeks,
  }) {
    final result = GetCreatorBreakdownResponse._();
    if (user != null) result.user = user;
    if (primaryStrength != null) result.primaryStrength = primaryStrength;
    if (breakdown != null) result.breakdown = breakdown;
    if (activePlan != null) result.activePlan = activePlan;
    if (regionLabel != null) result.regionLabel = regionLabel;
    if (rank != null) result.rank = rank;
    if (weeks != null) result.weeks.addAll(weeks);
    return result;
  }

  GetCreatorBreakdownResponse._();

  factory GetCreatorBreakdownResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetCreatorBreakdownResponse()..mergeFromBuffer(data, registry);
  factory GetCreatorBreakdownResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetCreatorBreakdownResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetCreatorBreakdownResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.rankings.v1'),
      createEmptyInstance: GetCreatorBreakdownResponse.$_createMessage)
    ..aOM<$1.AuthorSnapshot>(1, _omitFieldNames ? '' : 'user',
        subBuilder: $1.AuthorSnapshot.$_createMessage)
    ..aOS(2, _omitFieldNames ? '' : 'primaryStrength')
    ..aOM<ScoreBreakdown>(3, _omitFieldNames ? '' : 'breakdown',
        subBuilder: ScoreBreakdown.$_createMessage)
    ..aOM<ActivePlanPreview>(4, _omitFieldNames ? '' : 'activePlan',
        subBuilder: ActivePlanPreview.$_createMessage)
    ..aOS(5, _omitFieldNames ? '' : 'regionLabel')
    ..aI(6, _omitFieldNames ? '' : 'rank')
    ..pPM<WeekPlace>(7, _omitFieldNames ? '' : 'weeks',
        subBuilder: WeekPlace.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetCreatorBreakdownResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetCreatorBreakdownResponse copyWith(
          void Function(GetCreatorBreakdownResponse) updates) =>
      super.copyWith(
              (message) => updates(message as GetCreatorBreakdownResponse))
          as GetCreatorBreakdownResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GetCreatorBreakdownResponse() / GetCreatorBreakdownResponse.new instead')
  static GetCreatorBreakdownResponse create() =>
      GetCreatorBreakdownResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      GetCreatorBreakdownResponse._();
  @$core.override
  GetCreatorBreakdownResponse createEmptyInstance() =>
      GetCreatorBreakdownResponse._();
  @$core.pragma('dart2js:noInline')
  static GetCreatorBreakdownResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetCreatorBreakdownResponse>(
          GetCreatorBreakdownResponse.$_createMessage);
  static GetCreatorBreakdownResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $1.AuthorSnapshot get user => $_getN(0);
  @$pb.TagNumber(1)
  set user($1.AuthorSnapshot value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasUser() => $_has(0);
  @$pb.TagNumber(1)
  void clearUser() => $_clearField(1);
  @$pb.TagNumber(1)
  $1.AuthorSnapshot ensureUser() => $_ensure(0);

  @$pb.TagNumber(2)
  $core.String get primaryStrength => $_getSZ(1);
  @$pb.TagNumber(2)
  set primaryStrength($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPrimaryStrength() => $_has(1);
  @$pb.TagNumber(2)
  void clearPrimaryStrength() => $_clearField(2);

  @$pb.TagNumber(3)
  ScoreBreakdown get breakdown => $_getN(2);
  @$pb.TagNumber(3)
  set breakdown(ScoreBreakdown value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasBreakdown() => $_has(2);
  @$pb.TagNumber(3)
  void clearBreakdown() => $_clearField(3);
  @$pb.TagNumber(3)
  ScoreBreakdown ensureBreakdown() => $_ensure(2);

  @$pb.TagNumber(4)
  ActivePlanPreview get activePlan => $_getN(3);
  @$pb.TagNumber(4)
  set activePlan(ActivePlanPreview value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasActivePlan() => $_has(3);
  @$pb.TagNumber(4)
  void clearActivePlan() => $_clearField(4);
  @$pb.TagNumber(4)
  ActivePlanPreview ensureActivePlan() => $_ensure(3);

  @$pb.TagNumber(5)
  $core.String get regionLabel => $_getSZ(4);
  @$pb.TagNumber(5)
  set regionLabel($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasRegionLabel() => $_has(4);
  @$pb.TagNumber(5)
  void clearRegionLabel() => $_clearField(5);

  /// The place in the creator's city on this window's board, 0 without one.
  @$pb.TagNumber(6)
  $core.int get rank => $_getIZ(5);
  @$pb.TagNumber(6)
  set rank($core.int value) => $_setSignedInt32(5, value);
  @$pb.TagNumber(6)
  $core.bool hasRank() => $_has(5);
  @$pb.TagNumber(6)
  void clearRank() => $_clearField(6);

  /// The place in that city in each of the last 6 weeks it had one, oldest first. Only for the month window; noted once a week
  /// since this field exists, and started again after a move.
  @$pb.TagNumber(7)
  $pb.PbList<WeekPlace> get weeks => $_getList(6);
}

class WeekPlace extends $pb.GeneratedMessage {
  factory WeekPlace({
    $core.String? week,
    $core.int? rank,
  }) {
    final result = WeekPlace._();
    if (week != null) result.week = week;
    if (rank != null) result.rank = rank;
    return result;
  }

  WeekPlace._();

  factory WeekPlace.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      WeekPlace()..mergeFromBuffer(data, registry);
  factory WeekPlace.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      WeekPlace()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'WeekPlace',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.rankings.v1'),
      createEmptyInstance: WeekPlace.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'week')
    ..aI(2, _omitFieldNames ? '' : 'rank')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  WeekPlace clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  WeekPlace copyWith(void Function(WeekPlace) updates) =>
      super.copyWith((message) => updates(message as WeekPlace)) as WeekPlace;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use WeekPlace() / WeekPlace.new instead')
  static WeekPlace create() => WeekPlace._();
  static $pb.GeneratedMessage $_createMessage() => WeekPlace._();
  @$core.override
  WeekPlace createEmptyInstance() => WeekPlace._();
  @$core.pragma('dart2js:noInline')
  static WeekPlace getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<WeekPlace>(WeekPlace.$_createMessage);
  static WeekPlace? _defaultInstance;

  /// The Monday the place was noted, yyyymmdd in India: the place of the 7 days before it.
  @$pb.TagNumber(1)
  $core.String get week => $_getSZ(0);
  @$pb.TagNumber(1)
  set week($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasWeek() => $_has(0);
  @$pb.TagNumber(1)
  void clearWeek() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.int get rank => $_getIZ(1);
  @$pb.TagNumber(2)
  set rank($core.int value) => $_setSignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasRank() => $_has(1);
  @$pb.TagNumber(2)
  void clearRank() => $_clearField(2);
}

class SetRankingRegionRequest extends $pb.GeneratedMessage {
  factory SetRankingRegionRequest({
    $core.String? areaId,
    $core.String? idempotencyKey,
  }) {
    final result = SetRankingRegionRequest._();
    if (areaId != null) result.areaId = areaId;
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    return result;
  }

  SetRankingRegionRequest._();

  factory SetRankingRegionRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetRankingRegionRequest()..mergeFromBuffer(data, registry);
  factory SetRankingRegionRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetRankingRegionRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SetRankingRegionRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.rankings.v1'),
      createEmptyInstance: SetRankingRegionRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'areaId')
    ..aOS(2, _omitFieldNames ? '' : 'idempotencyKey')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetRankingRegionRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetRankingRegionRequest copyWith(
          void Function(SetRankingRegionRequest) updates) =>
      super.copyWith((message) => updates(message as SetRankingRegionRequest))
          as SetRankingRegionRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use SetRankingRegionRequest() / SetRankingRegionRequest.new instead')
  static SetRankingRegionRequest create() => SetRankingRegionRequest._();
  static $pb.GeneratedMessage $_createMessage() => SetRankingRegionRequest._();
  @$core.override
  SetRankingRegionRequest createEmptyInstance() => SetRankingRegionRequest._();
  @$core.pragma('dart2js:noInline')
  static SetRankingRegionRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SetRankingRegionRequest>(
          SetRankingRegionRequest.$_createMessage);
  static SetRankingRegionRequest? _defaultInstance;

  /// Catalogue area_id or city_id (e.g. "in.hyd" or "in.blr.indiranagar"). Resolved to city/state/country.
  @$pb.TagNumber(1)
  $core.String get areaId => $_getSZ(0);
  @$pb.TagNumber(1)
  set areaId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasAreaId() => $_has(0);
  @$pb.TagNumber(1)
  void clearAreaId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get idempotencyKey => $_getSZ(1);
  @$pb.TagNumber(2)
  set idempotencyKey($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasIdempotencyKey() => $_has(1);
  @$pb.TagNumber(2)
  void clearIdempotencyKey() => $_clearField(2);
}

class SetRankingRegionResponse extends $pb.GeneratedMessage {
  factory SetRankingRegionResponse({
    ViewerRank? viewerRank,
  }) {
    final result = SetRankingRegionResponse._();
    if (viewerRank != null) result.viewerRank = viewerRank;
    return result;
  }

  SetRankingRegionResponse._();

  factory SetRankingRegionResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetRankingRegionResponse()..mergeFromBuffer(data, registry);
  factory SetRankingRegionResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetRankingRegionResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SetRankingRegionResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.rankings.v1'),
      createEmptyInstance: SetRankingRegionResponse.$_createMessage)
    ..aOM<ViewerRank>(1, _omitFieldNames ? '' : 'viewerRank',
        subBuilder: ViewerRank.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetRankingRegionResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetRankingRegionResponse copyWith(
          void Function(SetRankingRegionResponse) updates) =>
      super.copyWith((message) => updates(message as SetRankingRegionResponse))
          as SetRankingRegionResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use SetRankingRegionResponse() / SetRankingRegionResponse.new instead')
  static SetRankingRegionResponse create() => SetRankingRegionResponse._();
  static $pb.GeneratedMessage $_createMessage() => SetRankingRegionResponse._();
  @$core.override
  SetRankingRegionResponse createEmptyInstance() =>
      SetRankingRegionResponse._();
  @$core.pragma('dart2js:noInline')
  static SetRankingRegionResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SetRankingRegionResponse>(
          SetRankingRegionResponse.$_createMessage);
  static SetRankingRegionResponse? _defaultInstance;

  @$pb.TagNumber(1)
  ViewerRank get viewerRank => $_getN(0);
  @$pb.TagNumber(1)
  set viewerRank(ViewerRank value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasViewerRank() => $_has(0);
  @$pb.TagNumber(1)
  void clearViewerRank() => $_clearField(1);
  @$pb.TagNumber(1)
  ViewerRank ensureViewerRank() => $_ensure(0);
}

class ClearRankingRegionRequest extends $pb.GeneratedMessage {
  factory ClearRankingRegionRequest({
    $core.String? idempotencyKey,
  }) {
    final result = ClearRankingRegionRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    return result;
  }

  ClearRankingRegionRequest._();

  factory ClearRankingRegionRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ClearRankingRegionRequest()..mergeFromBuffer(data, registry);
  factory ClearRankingRegionRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ClearRankingRegionRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ClearRankingRegionRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.rankings.v1'),
      createEmptyInstance: ClearRankingRegionRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ClearRankingRegionRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ClearRankingRegionRequest copyWith(
          void Function(ClearRankingRegionRequest) updates) =>
      super.copyWith((message) => updates(message as ClearRankingRegionRequest))
          as ClearRankingRegionRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ClearRankingRegionRequest() / ClearRankingRegionRequest.new instead')
  static ClearRankingRegionRequest create() => ClearRankingRegionRequest._();
  static $pb.GeneratedMessage $_createMessage() =>
      ClearRankingRegionRequest._();
  @$core.override
  ClearRankingRegionRequest createEmptyInstance() =>
      ClearRankingRegionRequest._();
  @$core.pragma('dart2js:noInline')
  static ClearRankingRegionRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ClearRankingRegionRequest>(
          ClearRankingRegionRequest.$_createMessage);
  static ClearRankingRegionRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);
}

class ClearRankingRegionResponse extends $pb.GeneratedMessage {
  factory ClearRankingRegionResponse({
    ViewerRank? viewerRank,
  }) {
    final result = ClearRankingRegionResponse._();
    if (viewerRank != null) result.viewerRank = viewerRank;
    return result;
  }

  ClearRankingRegionResponse._();

  factory ClearRankingRegionResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ClearRankingRegionResponse()..mergeFromBuffer(data, registry);
  factory ClearRankingRegionResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ClearRankingRegionResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ClearRankingRegionResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.rankings.v1'),
      createEmptyInstance: ClearRankingRegionResponse.$_createMessage)
    ..aOM<ViewerRank>(1, _omitFieldNames ? '' : 'viewerRank',
        subBuilder: ViewerRank.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ClearRankingRegionResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ClearRankingRegionResponse copyWith(
          void Function(ClearRankingRegionResponse) updates) =>
      super.copyWith(
              (message) => updates(message as ClearRankingRegionResponse))
          as ClearRankingRegionResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ClearRankingRegionResponse() / ClearRankingRegionResponse.new instead')
  static ClearRankingRegionResponse create() => ClearRankingRegionResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      ClearRankingRegionResponse._();
  @$core.override
  ClearRankingRegionResponse createEmptyInstance() =>
      ClearRankingRegionResponse._();
  @$core.pragma('dart2js:noInline')
  static ClearRankingRegionResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ClearRankingRegionResponse>(
          ClearRankingRegionResponse.$_createMessage);
  static ClearRankingRegionResponse? _defaultInstance;

  @$pb.TagNumber(1)
  ViewerRank get viewerRank => $_getN(0);
  @$pb.TagNumber(1)
  set viewerRank(ViewerRank value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasViewerRank() => $_has(0);
  @$pb.TagNumber(1)
  void clearViewerRank() => $_clearField(1);
  @$pb.TagNumber(1)
  ViewerRank ensureViewerRank() => $_ensure(0);
}

class RecordContentSignalRequest extends $pb.GeneratedMessage {
  factory RecordContentSignalRequest({
    $core.String? postId,
    ContentSignalKind? kind,
    $core.String? idempotencyKey,
  }) {
    final result = RecordContentSignalRequest._();
    if (postId != null) result.postId = postId;
    if (kind != null) result.kind = kind;
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    return result;
  }

  RecordContentSignalRequest._();

  factory RecordContentSignalRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RecordContentSignalRequest()..mergeFromBuffer(data, registry);
  factory RecordContentSignalRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RecordContentSignalRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RecordContentSignalRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.rankings.v1'),
      createEmptyInstance: RecordContentSignalRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'postId')
    ..aE<ContentSignalKind>(2, _omitFieldNames ? '' : 'kind',
        enumValues: ContentSignalKind.values)
    ..aOS(3, _omitFieldNames ? '' : 'idempotencyKey')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RecordContentSignalRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RecordContentSignalRequest copyWith(
          void Function(RecordContentSignalRequest) updates) =>
      super.copyWith(
              (message) => updates(message as RecordContentSignalRequest))
          as RecordContentSignalRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use RecordContentSignalRequest() / RecordContentSignalRequest.new instead')
  static RecordContentSignalRequest create() => RecordContentSignalRequest._();
  static $pb.GeneratedMessage $_createMessage() =>
      RecordContentSignalRequest._();
  @$core.override
  RecordContentSignalRequest createEmptyInstance() =>
      RecordContentSignalRequest._();
  @$core.pragma('dart2js:noInline')
  static RecordContentSignalRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RecordContentSignalRequest>(
          RecordContentSignalRequest.$_createMessage);
  static RecordContentSignalRequest? _defaultInstance;

  /// Post ID (19-digit Snowflake) carrying the video or article.
  @$pb.TagNumber(1)
  $core.String get postId => $_getSZ(0);
  @$pb.TagNumber(1)
  set postId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPostId() => $_has(0);
  @$pb.TagNumber(1)
  void clearPostId() => $_clearField(1);

  @$pb.TagNumber(2)
  ContentSignalKind get kind => $_getN(1);
  @$pb.TagNumber(2)
  set kind(ContentSignalKind value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasKind() => $_has(1);
  @$pb.TagNumber(2)
  void clearKind() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get idempotencyKey => $_getSZ(2);
  @$pb.TagNumber(3)
  set idempotencyKey($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasIdempotencyKey() => $_has(2);
  @$pb.TagNumber(3)
  void clearIdempotencyKey() => $_clearField(3);
}

class RecordContentSignalResponse extends $pb.GeneratedMessage {
  factory RecordContentSignalResponse({
    $core.bool? recorded,
  }) {
    final result = RecordContentSignalResponse._();
    if (recorded != null) result.recorded = recorded;
    return result;
  }

  RecordContentSignalResponse._();

  factory RecordContentSignalResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RecordContentSignalResponse()..mergeFromBuffer(data, registry);
  factory RecordContentSignalResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RecordContentSignalResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RecordContentSignalResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.rankings.v1'),
      createEmptyInstance: RecordContentSignalResponse.$_createMessage)
    ..aOB(1, _omitFieldNames ? '' : 'recorded')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RecordContentSignalResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RecordContentSignalResponse copyWith(
          void Function(RecordContentSignalResponse) updates) =>
      super.copyWith(
              (message) => updates(message as RecordContentSignalResponse))
          as RecordContentSignalResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use RecordContentSignalResponse() / RecordContentSignalResponse.new instead')
  static RecordContentSignalResponse create() =>
      RecordContentSignalResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      RecordContentSignalResponse._();
  @$core.override
  RecordContentSignalResponse createEmptyInstance() =>
      RecordContentSignalResponse._();
  @$core.pragma('dart2js:noInline')
  static RecordContentSignalResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RecordContentSignalResponse>(
          RecordContentSignalResponse.$_createMessage);
  static RecordContentSignalResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $core.bool get recorded => $_getBF(0);
  @$pb.TagNumber(1)
  set recorded($core.bool value) => $_setBool(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRecorded() => $_has(0);
  @$pb.TagNumber(1)
  void clearRecorded() => $_clearField(1);
}

class RankingServiceApi {
  final $pb.RpcClient _client;

  RankingServiceApi(this._client);

  /// Top 10 regional leaderboard for a geographic scope, rolling time window, and content category,
  /// plus the caller's own rank summary and opt-in status.
  $async.Future<GetLeaderboardResponse> getLeaderboard(
          $pb.ClientContext? ctx, GetLeaderboardRequest request) =>
      _client.invoke<GetLeaderboardResponse>(ctx, 'RankingService',
          'GetLeaderboard', request, GetLeaderboardResponse());

  /// Detailed multi-modal score breakdown for a creator in a given rolling window, including an active
  /// public local plan preview if they are hosting one.
  $async.Future<GetCreatorBreakdownResponse> getCreatorBreakdown(
          $pb.ClientContext? ctx, GetCreatorBreakdownRequest request) =>
      _client.invoke<GetCreatorBreakdownResponse>(ctx, 'RankingService',
          'GetCreatorBreakdown', request, GetCreatorBreakdownResponse());

  /// Explicit opt-in to regional leaderboards (or region update subject to the 30-day cooldown).
  $async.Future<SetRankingRegionResponse> setRankingRegion(
          $pb.ClientContext? ctx, SetRankingRegionRequest request) =>
      _client.invoke<SetRankingRegionResponse>(ctx, 'RankingService',
          'SetRankingRegion', request, SetRankingRegionResponse());

  /// Withdraw from public regional leaderboards (DPDP withdrawal; always allowed).
  $async.Future<ClearRankingRegionResponse> clearRankingRegion(
          $pb.ClientContext? ctx, ClearRankingRegionRequest request) =>
      _client.invoke<ClearRankingRegionResponse>(ctx, 'RankingService',
          'ClearRankingRegion', request, ClearRankingRegionResponse());

  /// Record a deduplicated client-observed engagement signal (video watch completion or article read dwell).
  $async.Future<RecordContentSignalResponse> recordContentSignal(
          $pb.ClientContext? ctx, RecordContentSignalRequest request) =>
      _client.invoke<RecordContentSignalResponse>(ctx, 'RankingService',
          'RecordContentSignal', request, RecordContentSignalResponse());
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
