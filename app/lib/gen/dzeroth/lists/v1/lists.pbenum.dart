// This is a generated file - do not edit.
//
// Generated from dzeroth/lists/v1/lists.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:protobuf/protobuf.dart' as $pb;

/// What a list is about, chosen by its owner.
class ListTopic extends $pb.ProtobufEnum {
  /// None chosen.
  static const ListTopic LIST_TOPIC_UNSPECIFIED =
      ListTopic._(0, _omitEnumNames ? '' : 'LIST_TOPIC_UNSPECIFIED');
  static const ListTopic LIST_TOPIC_FOOD =
      ListTopic._(1, _omitEnumNames ? '' : 'LIST_TOPIC_FOOD');
  static const ListTopic LIST_TOPIC_OUTDOORS =
      ListTopic._(2, _omitEnumNames ? '' : 'LIST_TOPIC_OUTDOORS');
  static const ListTopic LIST_TOPIC_SPORTS =
      ListTopic._(3, _omitEnumNames ? '' : 'LIST_TOPIC_SPORTS');
  static const ListTopic LIST_TOPIC_ART =
      ListTopic._(4, _omitEnumNames ? '' : 'LIST_TOPIC_ART');
  static const ListTopic LIST_TOPIC_CITY =
      ListTopic._(5, _omitEnumNames ? '' : 'LIST_TOPIC_CITY');
  static const ListTopic LIST_TOPIC_READING =
      ListTopic._(6, _omitEnumNames ? '' : 'LIST_TOPIC_READING');

  static const $core.List<ListTopic> values = <ListTopic>[
    LIST_TOPIC_UNSPECIFIED,
    LIST_TOPIC_FOOD,
    LIST_TOPIC_OUTDOORS,
    LIST_TOPIC_SPORTS,
    LIST_TOPIC_ART,
    LIST_TOPIC_CITY,
    LIST_TOPIC_READING,
  ];

  static final $core.List<ListTopic?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 6);
  static ListTopic? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ListTopic._(super.value, super.name);
}

const $core.bool _omitEnumNames =
    $core.bool.fromEnvironment('protobuf.omit_enum_names');
