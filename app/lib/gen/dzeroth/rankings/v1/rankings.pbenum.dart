// This is a generated file - do not edit.
//
// Generated from dzeroth/rankings/v1/rankings.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:protobuf/protobuf.dart' as $pb;

class RankingScope extends $pb.ProtobufEnum {
  static const RankingScope RANKING_SCOPE_UNSPECIFIED =
      RankingScope._(0, _omitEnumNames ? '' : 'RANKING_SCOPE_UNSPECIFIED');
  static const RankingScope RANKING_SCOPE_CITY =
      RankingScope._(1, _omitEnumNames ? '' : 'RANKING_SCOPE_CITY');
  static const RankingScope RANKING_SCOPE_STATE =
      RankingScope._(2, _omitEnumNames ? '' : 'RANKING_SCOPE_STATE');
  static const RankingScope RANKING_SCOPE_COUNTRY =
      RankingScope._(3, _omitEnumNames ? '' : 'RANKING_SCOPE_COUNTRY');
  static const RankingScope RANKING_SCOPE_GLOBAL =
      RankingScope._(4, _omitEnumNames ? '' : 'RANKING_SCOPE_GLOBAL');

  static const RankingScope RANKING_SCOPE_DISTRICT = RANKING_SCOPE_CITY;

  static const $core.List<RankingScope> values = <RankingScope>[
    RANKING_SCOPE_UNSPECIFIED,
    RANKING_SCOPE_CITY,
    RANKING_SCOPE_STATE,
    RANKING_SCOPE_COUNTRY,
    RANKING_SCOPE_GLOBAL,
  ];

  static final $core.List<RankingScope?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 4);
  static RankingScope? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const RankingScope._(super.value, super.name);
}

class RankingWindow extends $pb.ProtobufEnum {
  static const RankingWindow RANKING_WINDOW_UNSPECIFIED =
      RankingWindow._(0, _omitEnumNames ? '' : 'RANKING_WINDOW_UNSPECIFIED');
  static const RankingWindow RANKING_WINDOW_WEEK =
      RankingWindow._(1, _omitEnumNames ? '' : 'RANKING_WINDOW_WEEK');
  static const RankingWindow RANKING_WINDOW_MONTH =
      RankingWindow._(2, _omitEnumNames ? '' : 'RANKING_WINDOW_MONTH');

  static const $core.List<RankingWindow> values = <RankingWindow>[
    RANKING_WINDOW_UNSPECIFIED,
    RANKING_WINDOW_WEEK,
    RANKING_WINDOW_MONTH,
  ];

  static final $core.List<RankingWindow?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static RankingWindow? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const RankingWindow._(super.value, super.name);
}

class RankingCategory extends $pb.ProtobufEnum {
  static const RankingCategory RANKING_CATEGORY_UNSPECIFIED = RankingCategory._(
      0, _omitEnumNames ? '' : 'RANKING_CATEGORY_UNSPECIFIED');
  static const RankingCategory RANKING_CATEGORY_ALL =
      RankingCategory._(1, _omitEnumNames ? '' : 'RANKING_CATEGORY_ALL');
  static const RankingCategory RANKING_CATEGORY_PLANS =
      RankingCategory._(2, _omitEnumNames ? '' : 'RANKING_CATEGORY_PLANS');
  static const RankingCategory RANKING_CATEGORY_VIDEOS =
      RankingCategory._(3, _omitEnumNames ? '' : 'RANKING_CATEGORY_VIDEOS');
  static const RankingCategory RANKING_CATEGORY_ARTICLES =
      RankingCategory._(4, _omitEnumNames ? '' : 'RANKING_CATEGORY_ARTICLES');
  static const RankingCategory RANKING_CATEGORY_POSTS =
      RankingCategory._(5, _omitEnumNames ? '' : 'RANKING_CATEGORY_POSTS');

  static const $core.List<RankingCategory> values = <RankingCategory>[
    RANKING_CATEGORY_UNSPECIFIED,
    RANKING_CATEGORY_ALL,
    RANKING_CATEGORY_PLANS,
    RANKING_CATEGORY_VIDEOS,
    RANKING_CATEGORY_ARTICLES,
    RANKING_CATEGORY_POSTS,
  ];

  static final $core.List<RankingCategory?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 5);
  static RankingCategory? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const RankingCategory._(super.value, super.name);
}

class ContentSignalKind extends $pb.ProtobufEnum {
  static const ContentSignalKind CONTENT_SIGNAL_KIND_UNSPECIFIED =
      ContentSignalKind._(
          0, _omitEnumNames ? '' : 'CONTENT_SIGNAL_KIND_UNSPECIFIED');

  /// Viewer watched >= 85% of a post's video clip (+8 pts, deduped per viewer/video).
  static const ContentSignalKind CONTENT_SIGNAL_KIND_VIDEO_WATCH_COMPLETE =
      ContentSignalKind._(
          1, _omitEnumNames ? '' : 'CONTENT_SIGNAL_KIND_VIDEO_WATCH_COMPLETE');

  /// Viewer dwelled >= 20s reading an article (+6 pts, deduped per viewer/article).
  static const ContentSignalKind CONTENT_SIGNAL_KIND_ARTICLE_READ_DWELL =
      ContentSignalKind._(
          2, _omitEnumNames ? '' : 'CONTENT_SIGNAL_KIND_ARTICLE_READ_DWELL');

  static const $core.List<ContentSignalKind> values = <ContentSignalKind>[
    CONTENT_SIGNAL_KIND_UNSPECIFIED,
    CONTENT_SIGNAL_KIND_VIDEO_WATCH_COMPLETE,
    CONTENT_SIGNAL_KIND_ARTICLE_READ_DWELL,
  ];

  static final $core.List<ContentSignalKind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static ContentSignalKind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ContentSignalKind._(super.value, super.name);
}

const $core.bool _omitEnumNames =
    $core.bool.fromEnvironment('protobuf.omit_enum_names');
