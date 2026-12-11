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

import 'stories.pb.dart' as $1;
import 'stories.pbjson.dart';

export 'stories.pb.dart';

abstract class StoryServiceBase extends $pb.GeneratedService {
  $async.Future<$1.GetStoryResponse> getStory(
      $pb.ServerContext ctx, $1.GetStoryRequest request);
  $async.Future<$1.AddStoryNodeResponse> addStoryNode(
      $pb.ServerContext ctx, $1.AddStoryNodeRequest request);
  $async.Future<$1.VoteStoryNodeResponse> voteStoryNode(
      $pb.ServerContext ctx, $1.VoteStoryNodeRequest request);
  $async.Future<$1.ReportStoryNodeResponse> reportStoryNode(
      $pb.ServerContext ctx, $1.ReportStoryNodeRequest request);

  $pb.GeneratedMessage createRequest($core.String methodName) {
    switch (methodName) {
      case 'GetStory':
        return $1.GetStoryRequest();
      case 'AddStoryNode':
        return $1.AddStoryNodeRequest();
      case 'VoteStoryNode':
        return $1.VoteStoryNodeRequest();
      case 'ReportStoryNode':
        return $1.ReportStoryNodeRequest();
      default:
        throw $core.ArgumentError('Unknown method: $methodName');
    }
  }

  $async.Future<$pb.GeneratedMessage> handleCall($pb.ServerContext ctx,
      $core.String methodName, $pb.GeneratedMessage request) {
    switch (methodName) {
      case 'GetStory':
        return getStory(ctx, request as $1.GetStoryRequest);
      case 'AddStoryNode':
        return addStoryNode(ctx, request as $1.AddStoryNodeRequest);
      case 'VoteStoryNode':
        return voteStoryNode(ctx, request as $1.VoteStoryNodeRequest);
      case 'ReportStoryNode':
        return reportStoryNode(ctx, request as $1.ReportStoryNodeRequest);
      default:
        throw $core.ArgumentError('Unknown method: $methodName');
    }
  }

  $core.Map<$core.String, $core.dynamic> get $json => StoryServiceBase$json;
  $core.Map<$core.String, $core.Map<$core.String, $core.dynamic>>
      get $messageJson => StoryServiceBase$messageJson;
}
